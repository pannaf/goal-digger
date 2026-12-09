import SwiftUI
import AVFoundation

struct ContentView: View {
    @StateObject private var detector = BallDetector()
    @StateObject private var wifi = WiFiJoiner()
    @Environment(\.dismiss) private var dismiss
    @State private var hudExpanded = true

    var body: some View {
        ZStack {
            CameraPreview(detector: detector)
                .ignoresSafeArea()

            // Crosshair marking where the ball is horizontally.
            GeometryReader { geo in
                if let x = detector.ballX {
                    Rectangle()
                        .fill(Color.green)
                        .frame(width: 2)
                        .position(x: x * geo.size.width, y: geo.size.height / 2)
                }
            }
            .ignoresSafeArea()

            VStack {
                HStack(alignment: .top) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .glassPanel(Circle())
                    }
                    if hudExpanded {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("goal-digger").font(.headline)
                                Spacer(minLength: 16)
                                Button { withAnimation(.easeInOut(duration: 0.2)) { hudExpanded = false } } label: {
                                    Image(systemName: "chevron.up").font(.system(size: 13, weight: .bold))
                                }
                            }
                            Text(detector.status)
                            Text("angle: \(detector.angle)°   goals: \(detector.goals)")
                            if detector.confidence > 0 {
                                Text("conf: \(Int(detector.confidence * 100))%")
                            }
                            Text(detector.debug)
                                .font(.caption).foregroundColor(.yellow)
                            Text(wifi.status)
                                .font(.caption).foregroundColor(.cyan)
                        }
                        .padding(12)
                        .foregroundColor(.white)
                        .glassPanel(RoundedRectangle(cornerRadius: 16))
                        .transition(.move(edge: .leading).combined(with: .opacity))
                    } else {
                        // Collapsed: a tiny pill with just goals + an expand chevron.
                        Button { withAnimation(.easeInOut(duration: 0.2)) { hudExpanded = true } } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold))
                                Text("goals \(detector.goals)").font(.system(size: 13, weight: .semibold))
                            }
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .foregroundColor(.white)
                            .glassPanel(Capsule())
                        }
                        .transition(.opacity)
                    }
                    Spacer()

                    // Throw counter + clip status — only shown when there's something.
                    if detector.isRecording || !detector.clipStatus.isEmpty {
                        VStack(alignment: .trailing, spacing: 4) {
                            if detector.isRecording {
                                Text("● REC").foregroundColor(.red).bold()
                                Text("shots: \(detector.throwCount)")
                            }
                            if !detector.clipStatus.isEmpty {
                                Text(detector.clipStatus).font(.caption)
                            }
                        }
                        .padding(12)
                        .foregroundColor(.white)
                        .glassPanel(RoundedRectangle(cornerRadius: 16))
                    }
                }
                .padding()
                Spacer()
            }
        }
        // Record button on the side opposite the camera, vertically centered.
        // If it lands on the camera side, change .trailing to .leading.
        .overlay(alignment: .trailing) {
            Button(action: { detector.toggleRecording() }) {
                ZStack {
                    Circle().stroke(.white, lineWidth: 4).frame(width: 72, height: 72)
                    RoundedRectangle(cornerRadius: detector.isRecording ? 6 : 32)
                        .fill(.red)
                        .frame(width: detector.isRecording ? 32 : 58,
                               height: detector.isRecording ? 32 : 58)
                }
            }
            .padding(.trailing, 24)
        }
        .onAppear {
            OrientationLock.set(.landscape)                   // recording is landscape
            UIApplication.shared.isIdleTimerDisabled = true   // keep the screen awake
            wifi.join()   // connect to the ESP32 hotspot on launch
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted { detector.start() }
            }
        }
        .onDisappear {
            OrientationLock.set(.portrait)                    // back to portrait elsewhere
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}

/// Thin UIKit wrapper so SwiftUI can show the live AVCaptureSession.
struct CameraPreview: UIViewRepresentable {
    @ObservedObject var detector: BallDetector

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.videoPreviewLayer.session = detector.session
        v.videoPreviewLayer.videoGravity = .resizeAspectFill
        detector.attachPreview(v.videoPreviewLayer)   // enables landscape rotation
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.render(detector.detections + detector.players + detector.cages,
                      trail: detector.trail, currentAngle: Double(detector.angle))
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var videoPreviewLayer: AVCaptureVideoPreviewLayer {
            layer as! AVCaptureVideoPreviewLayer
        }

        private var boxLayers: [CALayer] = []
        // Pan compensation only makes sense when the phone is mounted on the
        // panning servo. Off for handheld/recorded testing (otherwise dots get
        // yanked by the *commanded* angle even though the camera didn't move).
        private let compensatePan = false
        private let hfov = 65.0        // approx horizontal field of view (deg)
        private let camPanSign = -1.0  // flip if the trail smears the wrong way (on the rig)

        private func layerPoint(xNorm: CGFloat, yNorm: CGFloat) -> CGPoint {
            let meta = CGRect(x: xNorm - 0.0005, y: (1 - yNorm) - 0.0005, width: 0.001, height: 0.001)
            let r = videoPreviewLayer.layerRectConverted(fromMetadataOutputRect: meta)
            return CGPoint(x: r.midX, y: r.midY)
        }

        /// Draw a labeled rectangle for each detection, converting Vision's
        /// normalized bottom-left rect into preview-layer coordinates (which
        /// accounts for the aspect-fill crop).
        func render(_ dets: [Detection], trail: [TrailPoint], currentAngle: Double) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)          // no flicker/animation
            boxLayers.forEach { $0.removeFromSuperlayer() }
            boxLayers.removeAll()

            // Ball trail — each dot re-projected by how far the camera has panned
            // since it was captured, so it stays put in the world as the cam moves.
            let n = trail.count
            for (i, tp) in trail.enumerated() {
                let shift = compensatePan ? CGFloat(camPanSign * (currentAngle - tp.angle) / hfov) : 0
                let dispX = tp.x + shift
                guard dispX >= 0, dispX <= 1 else { continue }   // off-screen now
                let c = layerPoint(xNorm: dispX, yNorm: tp.y)
                let frac = CGFloat(i + 1) / CGFloat(max(n, 1))   // newest = brightest/largest
                let radius = 2 + frac * 5
                let dot = CAShapeLayer()
                dot.path = UIBezierPath(ovalIn: CGRect(x: c.x - radius, y: c.y - radius,
                                                       width: radius * 2, height: radius * 2)).cgPath
                dot.fillColor = UIColor.systemGreen.withAlphaComponent(0.18 + frac * 0.6).cgColor
                layer.addSublayer(dot)
                boxLayers.append(dot)
            }

            for d in dets {
                // Vision origin is bottom-left; metadata rect is top-left.
                let meta = CGRect(x: d.box.minX, y: 1 - d.box.maxY,
                                  width: d.box.width, height: d.box.height)
                let rect = videoPreviewLayer.layerRectConverted(fromMetadataOutputRect: meta)
                let isBall = d.label == "ball" || d.label == "sports ball"
                let uiColor: UIColor
                switch d.label {
                case "ball", "sports ball": uiColor = .systemGreen
                case "player":              uiColor = .cyan
                case "cage":                uiColor = .systemOrange
                default:                    uiColor = .systemYellow
                }
                let color = uiColor.cgColor

                let box = CAShapeLayer()
                box.path = UIBezierPath(rect: rect).cgPath
                box.strokeColor = color
                box.lineWidth = isBall ? 3 : 2
                box.fillColor = UIColor.clear.cgColor
                layer.addSublayer(box)
                boxLayers.append(box)

                let label = CATextLayer()
                label.string = "\(d.label) \(Int(d.confidence * 100))%"
                label.fontSize = 14
                label.foregroundColor = color
                label.contentsScale = UIScreen.main.scale
                label.frame = CGRect(x: rect.minX, y: max(0, rect.minY - 18),
                                     width: 200, height: 16)
                layer.addSublayer(label)
                boxLayers.append(label)
            }
            CATransaction.commit()
        }
    }
}
