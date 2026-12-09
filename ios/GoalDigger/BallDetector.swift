import AVFoundation
import CoreMedia
import SwiftUI
import UIKit
import ImageIO
import Vision
import CoreML

/// One detected object. `box` is Vision-normalized (0...1, origin bottom-left).
struct Detection: Identifiable {
    let id = UUID()
    let label: String
    let confidence: Float
    let box: CGRect
}

/// A ball position for the trail, tagged with the servo/camera angle at capture
/// so older dots can be re-projected as the camera pans.
struct TrailPoint {
    let x: CGFloat        // Vision-normalized center (bottom-left origin)
    let y: CGFloat
    let angle: Double     // commanded servo angle when this frame was captured
}

/// Runs the camera, finds the ball by color, steers the servo to center it,
/// detects throws, and records/clips. The camera rides on the servo, so we use
/// closed-loop centering rather than mapping position to an absolute angle.
final class BallDetector: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {

    @Published var angle: Int = 90
    @Published var ballX: CGFloat? = nil
    @Published var confidence: Float = 0
    @Published var status: String = "starting…"
    @Published var debug: String = "—"
    @Published var detections: [Detection] = []   // the tracked ball
    @Published var players: [Detection] = []       // all detected players (heads)
    @Published var cages: [Detection] = []          // detected goals
    @Published var goals = 0                         // ball-in-cage events
    private var currentCageBoxes: [CGRect] = []
    private var wasInCage = false
    private var lastGoalAt: CFTimeInterval = 0
    private let goalCooldown: CFTimeInterval = 2.0
    // Smoothing/stabilizing trackers (mini-ByteTrack in Swift).
    private let playerTracker = BoxTracker(gate: 0.09, alpha: 0.5, maxMiss: 6, minHits: 2, coast: 2)
    private let cageTracker = BoxTracker(gate: 0.14, alpha: 0.4, maxMiss: 12, minHits: 4, coast: 3)
    private var smoothedBallBox: CGRect?
    @Published var trail: [TrailPoint] = []         // ball positions (+cam angle) over last ~2s
    private var trailHistory: [(t: CFTimeInterval, pt: TrailPoint)] = []
    private let trailSeconds: CFTimeInterval = 2.0

    @Published var isRecording = false
    @Published var throwCount = 0
    @Published var clipStatus = ""

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "camera.frames")

    // Orientation (landscape) — keeps preview and analysis horizon-level.
    private var videoDevice: AVCaptureDevice?
    private var dataConnection: AVCaptureConnection?
    private weak var previewLayer: AVCaptureVideoPreviewLayer?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?

    private var request: VNCoreMLRequest?   // trained Core ML ball detector

    // Recording + throw detection
    private let recorder = ClipRecorder()
    private var currentPTS: CMTime = .zero
    private var lastThrowAt: CFTimeInterval = 0
    private var inThrow = false                          // rising-edge latch
    private var posHistory: [(t: CFTimeInterval, p: CGPoint)] = []
    private let throwWindow: CFTimeInterval = 0.2        // look-back window
    private let throwSpeed: CGFloat = 1.8               // ball speed (frac/sec) over window = a throw
    private let throwCooldown: CFTimeInterval = 1.0
    // Possession-change signal (a pass/shot): the nearest player to the ball jumps.
    private var currentPlayerCenters: [CGPoint] = []
    private var lastNearestPlayer: CGPoint?
    private let possessionJump: CGFloat = 0.2           // nearest-player jump = possession change

    // Shot detection (goal-centric, debounced, adaptive) + per-session stats.
    private var speedHistory: [(t: CFTimeInterval, s: CGFloat)] = []
    private var shotStreak = 0
    private let shotConfirm = 1                  // frames the condition must hold (debounce)
    private let shotSpeedFloor: CGFloat = 1.2    // absolute min ball speed (frac/sec) to count
    private let shotSpikeFactor: CGFloat = 2.2   // must exceed this × recent median speed
    private let shotTowardCos: CGFloat = 0.5     // velocity within ~60° of a cage to be a "shot"
    private var sessionStart: CFTimeInterval = 0
    private var maxThrowMph: Double = 0

    // PID centering
    private var servoAngle: Double = 90
    // Driven by the Settings "Invert servo" toggle; defaults to inverted (matches the rig).
    private var servoSign: Double {
        (UserDefaults.standard.object(forKey: "invertServo") as? Bool) == false ? 1 : -1
    }
    private let centerGain = 14.0               // proportional gain (deg/update per unit error)
    private let maxStep = 5.0                    // clamp deg moved per update
    private let deadzone = 0.15                  // hold when ball center is within this band
    private let hysteresis = 0.07               // must drift past deadzone+this to start moving
    private let emaAlpha = 0.35
    private var smoothedError = 0.0
    private var holding = true                   // true = parked, ball comfortably in view

    // Robust tracking: reject weak/teleporting false positives, coast through
    // brief dropouts (ball underwater/occluded), confirm before locking on.
    private var tracking = false
    private var lastBall: CGPoint?
    private var missCount = 0
    private var acquireCount = 0
    private var acquireCandidate: CGPoint?
    private let minConf: Float = 0.6        // confidence floor (raise to reject more false positives)
    private let gateRadius: CGFloat = 0.3   // max per-frame jump while locked (frac of frame)
    private let maxMiss = 60                // frames to coast (~2s) — ball can be underwater a while
    private let acquireFrames = 5           // consistent frames needed to lock on (harder to false-lock)

    override init() {
        super.init()
        configureSession()
        // Load the Core ML model OFF the main thread so presenting the camera is
        // instant; detection kicks in a beat later once `request` is set.
        queue.async { [weak self] in self?.setupModel() }
    }

    private func setupModel() {
        do {
            let cfg = MLModelConfiguration()
            let model = try VNCoreMLModel(for: BallNet(configuration: cfg).model)
            let req = VNCoreMLRequest(model: model) { [weak self] req, _ in
                self?.handleVision(req.results)
            }
            req.imageCropAndScaleOption = .scaleFill   // matches Create ML training resize
            self.request = req
        } catch {
            DispatchQueue.main.async { self.status = "model load failed: \(error.localizedDescription)" }
        }
    }

    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .high
        guard let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: cam),
              session.canAddInput(input) else {
            status = "no camera"; session.commitConfiguration(); return
        }
        session.addInput(input)
        videoDevice = cam

        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(output) { session.addOutput(output) }
        dataConnection = output.connection(with: .video)
        session.commitConfiguration()
    }

    func attachPreview(_ layer: AVCaptureVideoPreviewLayer) {
        previewLayer = layer
        if let dev = videoDevice {
            rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: dev, previewLayer: layer)
        }
        updateRotations()
    }

    /// Rotate only the PREVIEW to horizon-level. The capture buffer is left
    /// untouched — Vision gets an orientation hint, and recording stays raw.
    private func updateRotations() {
        guard let rc = rotationCoordinator, let conn = previewLayer?.connection else { return }
        let a = rc.videoRotationAngleForHorizonLevelPreview
        if conn.isVideoRotationAngleSupported(a), conn.videoRotationAngle != a { conn.videoRotationAngle = a }
    }

    /// Orientation to feed the analyzer so "up" matches the preview.
    private func visionOrientation() -> CGImagePropertyOrientation {
        let angle = rotationCoordinator?.videoRotationAngleForHorizonLevelCapture ?? 90
        switch Int(angle.rounded()) {
        case 0:   return .up
        case 90:  return .right
        case 180: return .down
        case 270: return .left
        default:  return .right
        }
    }

    func start() {
        queue.async { [weak self] in
            guard let self, !self.session.isRunning else { return }
            self.session.startRunning()
            DispatchQueue.main.async { self.status = "scanning for ball…" }
        }
    }

    // MARK: Recording control
    func toggleRecording() { isRecording ? stopRecording() : startRecording() }

    private func startRecording() {
        queue.async { [weak self] in
            guard let self else { return }
            self.recorder.start(rotationDegrees: 0)   // buffer already upright from the connection
            self.sessionStart = CACurrentMediaTime()
            self.maxThrowMph = 0
            DispatchQueue.main.async {
                self.throwCount = 0; self.goals = 0; self.clipStatus = ""; self.isRecording = true
            }
        }
    }

    private func stopRecording() {
        DispatchQueue.main.async { self.clipStatus = "saving clips…" }
        queue.async { [weak self] in
            guard let self else { return }
            self.recorder.stop { count in
                // Persist a session summary for the Stats tab.
                let shots = self.throwCount, goals = self.goals
                if shots > 0 || goals > 0 {
                    SessionStore.add(SessionStat(
                        date: Date(),
                        duration: CACurrentMediaTime() - self.sessionStart,
                        shots: shots, goals: goals, maxThrowMph: self.maxThrowMph))
                }
                DispatchQueue.main.async {
                    self.isRecording = false
                    self.clipStatus = count > 0 ? "saved highlights — \(count) moment(s)" : "no highlights to clip"
                }
            }
        }
    }

    // MARK: Frame pipeline
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        currentPTS = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        recorder.append(sampleBuffer)   // no-op unless recording

        guard let request, let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        DispatchQueue.main.async { self.updateRotations() }

        let handler = VNImageRequestHandler(cvPixelBuffer: pb, orientation: visionOrientation())
        try? handler.perform([request])
    }

    /// Pick the most confident "ball" detection and drive the rest of the pipeline.
    private func handleVision(_ results: [Any]?) {
        // Players: raw detections -> smoothed, confirmed tracks (less jitter/flicker).
        let playerRaw: [(box: CGRect, conf: Float)] = (results as? [VNRecognizedObjectObservation])?.compactMap {
            guard $0.labels.first?.identifier == "player",
                  let c = $0.labels.first?.confidence, c >= 0.4 else { return nil }
            return (box: $0.boundingBox, conf: c)
        } ?? []
        let playerDets = playerTracker.update(playerRaw).map { Detection(label: "player", confidence: $0.conf, box: $0.box) }
        currentPlayerCenters = playerDets.map { CGPoint(x: $0.box.midX, y: $0.box.midY) }
        DispatchQueue.main.async { self.players = playerDets }

        // Cages: higher conf floor + must persist several frames — kills mid-pool FPs.
        let cageRaw: [(box: CGRect, conf: Float)] = (results as? [VNRecognizedObjectObservation])?.compactMap {
            guard $0.labels.first?.identifier == "cage",
                  let c = $0.labels.first?.confidence, c >= 0.6 else { return nil }
            return (box: $0.boundingBox, conf: c)
        } ?? []
        let cageDets = cageTracker.update(cageRaw).map { Detection(label: "cage", confidence: $0.conf, box: $0.box) }
        currentCageBoxes = cageDets.map { $0.box }
        DispatchQueue.main.async { self.cages = cageDets }

        // Candidate balls: confident + plausibly sized (no full-frame hallucinations).
        let dets: [(center: CGPoint, conf: Float, box: CGRect)] =
            (results as? [VNRecognizedObjectObservation])?.compactMap { obs in
                guard obs.labels.first?.identifier == "ball",
                      let conf = obs.labels.first?.confidence, conf >= minConf else { return nil }
                let b = obs.boundingBox
                guard b.width < 0.85, b.height < 0.85, b.width * b.height < 0.5 else { return nil }
                return (CGPoint(x: b.midX, y: b.midY), conf, b)
            } ?? []

        func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

        var box: CGRect?
        var conf: Float = 0
        var state = "searching…"

        if tracking, let last = lastBall {
            // Associate with the nearest detection inside the gate; reject teleports.
            if let best = dets.filter({ dist($0.center, last) <= gateRadius })
                               .min(by: { dist($0.center, last) < dist($1.center, last) }) {
                lastBall = best.center; missCount = 0
                box = best.box; conf = best.conf
                state = "LOCKED · \(Int(best.conf * 100))%"
            } else {
                missCount += 1
                if missCount > maxMiss {
                    tracking = false; lastBall = nil; missCount = 0   // give up the lock
                } else {
                    state = "COASTING \(missCount)/\(maxMiss)"        // hold servo, ball gone
                }
            }
        } else {
            // Not locked: need a few consistent frames before committing the servo.
            if let best = dets.max(by: { $0.conf < $1.conf }) {
                if let cand = acquireCandidate, dist(best.center, cand) <= gateRadius {
                    acquireCount += 1
                } else { acquireCount = 1 }
                acquireCandidate = best.center
                if acquireCount >= acquireFrames {
                    tracking = true; lastBall = best.center; missCount = 0; acquireCount = 0
                    box = best.box; conf = best.conf
                    state = "LOCKED · \(Int(best.conf * 100))%"
                } else {
                    state = "ACQUIRING \(acquireCount)/\(acquireFrames)"
                }
            } else {
                acquireCount = 0; acquireCandidate = nil
            }
        }

        let s = state
        DispatchQueue.main.async { self.debug = s }
        process(box, conf)
    }

    private func process(_ box: CGRect?, _ conf: Float) {
        guard let box else {
            holding = true; inThrow = false; posHistory.removeAll(); lastNearestPlayer = nil; wasInCage = false; smoothedBallBox = nil
            let tnow = CACurrentMediaTime()
            trailHistory.removeAll { tnow - $0.t > trailSeconds }   // trail ages out
            let trailPts = trailHistory.map { $0.pt }
            DispatchQueue.main.async {
                self.ballX = nil; self.confidence = 0; self.detections = []
                self.status = "scanning for ball…"   // debug set by the tracker
                self.trail = trailPts
            }
            return
        }

        let cx = box.midX, cy = box.midY
        let frameAngle = servoAngle   // camera heading when THIS frame was captured

        // Shot detection — a *fast ball heading at a cage*, using the cage model.
        // Debounced over a few frames (kills single-frame tracker jumps) and
        // thresholded relative to recent ball speed (works at any zoom). Falls
        // back to plain fast-ball when no cage is in view so nothing is missed.
        let now = CACurrentMediaTime()
        posHistory.append((now, CGPoint(x: cx, y: cy)))
        posHistory.removeAll { now - $0.t > 0.5 }

        // Ball velocity vector over the look-back window (frac of frame / sec).
        var vx: CGFloat = 0, vy: CGFloat = 0, speed: CGFloat = 0
        if let past = posHistory.first(where: { now - $0.t >= throwWindow }), now - past.t > 0 {
            vx = cx - past.p.x; vy = cy - past.p.y
            speed = hypot(vx, vy) / CGFloat(now - past.t)
        }
        speedHistory.append((now, speed))
        speedHistory.removeAll { now - $0.t > 2.0 }

        // Adaptive threshold: a shot is a spike well above the recent median speed.
        let speeds = speedHistory.map(\.s).sorted()
        let median = speeds.isEmpty ? 0 : speeds[speeds.count / 2]
        let fast = speed > max(shotSpeedFloor, median * shotSpikeFactor)

        // Is the ball heading at a cage? (velocity·direction-to-cage, as a cosine)
        var towardCage = false, shotMph = 0.0
        let vmag = hypot(vx, vy)
        if fast, vmag > 0 {
            for box in currentCageBoxes {
                let dx = box.midX - cx, dy = box.midY - cy
                let dmag = hypot(dx, dy)
                guard dmag > 0 else { continue }
                if (vx * dx + vy * dy) / (vmag * dmag) > shotTowardCos {
                    towardCage = true
                    if box.width > 0 {                    // a goal is ~3 m wide → rough mph
                        let mps = Double(speed) * (3.0 / Double(box.width))
                        shotMph = max(shotMph, mps * 2.23694)
                    }
                }
            }
        }

        let shotLike = fast && (towardCage || currentCageBoxes.isEmpty)
        shotStreak = shotLike ? shotStreak + 1 : 0
        let confirmed = shotStreak >= shotConfirm
        if confirmed, !inThrow, now - lastThrowAt > throwCooldown {
            lastThrowAt = now
            recorder.markEvent(at: currentPTS)
            if shotMph > maxThrowMph { maxThrowMph = shotMph }
            DispatchQueue.main.async { self.throwCount += 1 }
        }
        inThrow = confirmed   // latch so one event per shot

        // Goal: tracked ball enters a cage box (rising edge + cooldown) — the
        // reliable signal, independent of the shot detector so legit goals are
        // never missed. A goal is a made shot, so it ALSO counts as a shot (unless
        // one was just counted for this play), keeping goals <= shots.
        let inCage = currentCageBoxes.contains { $0.contains(CGPoint(x: cx, y: cy)) }
        if inCage, !wasInCage, now - lastGoalAt > goalCooldown {
            lastGoalAt = now
            recorder.markEvent(at: currentPTS)
            let alsoCountShot = now - lastThrowAt > throwCooldown
            if alsoCountShot { lastThrowAt = now }
            DispatchQueue.main.async {
                self.goals += 1
                if alsoCountShot { self.throwCount += 1 }
            }
        }
        wasInCage = inCage

        // Proportional centering with a hysteresis deadband: once parked, the ball
        // must drift past deadzone+hysteresis before the camera moves again, so it
        // holds dead still when the ball is comfortably in view (no jitter).
        let raw = Double(cx) - 0.5
        smoothedError = emaAlpha * raw + (1 - emaAlpha) * smoothedError
        let error = smoothedError
        let mag = abs(error)
        if holding {
            if mag > deadzone + hysteresis { holding = false }   // drifted out — start tracking
        } else {
            if mag < deadzone { holding = true }                 // re-centered — park
        }
        if !holding {
            var step = centerGain * error
            step = max(-maxStep, min(maxStep, step))
            servoAngle = max(0, min(180, servoAngle + servoSign * step))
        }

        let cmd = Int(servoAngle.rounded())
        ESP32Client.shared.aim(cmd)

        // Append to the camera-motion-aware trail.
        trailHistory.append((now, TrailPoint(x: cx, y: cy, angle: frameAngle)))
        trailHistory.removeAll { now - $0.t > trailSeconds }
        let trailPts = trailHistory.map { $0.pt }

        let parked = holding
        let displayBox = smoothedBallBox.map { lerpRect($0, box, 0.5) } ?? box   // smooth jitter
        smoothedBallBox = displayBox
        let det = Detection(label: "ball", confidence: conf, box: displayBox)
        DispatchQueue.main.async {
            self.ballX = cx
            self.confidence = conf
            self.angle = cmd
            self.detections = [det]
            self.status = parked ? "centered" : "tracking"   // debug set by the tracker
            self.trail = trailPts
        }
    }
}
