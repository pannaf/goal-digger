import AVFoundation
import Photos
import CoreMedia
import UIKit

/// Records the camera frames to a temp file, remembers "throw" timestamps, and
/// on stop cuts a clip around each throw (merging overlaps) into Photos.
final class ClipRecorder {
    // Tunables
    private let preRoll = 3.0     // seconds of lead-in before each throw
    private let postRoll = 3.0    // seconds after each throw

    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var started = false
    private var outputURL: URL?
    private var eventTimes: [CMTime] = []

    private(set) var isRecording = false
    private var startPTS: CMTime = .zero   // first sample's PTS; movie timeline is relative to this

    // MARK: Recording
    func start(rotationDegrees: Double) {
        eventTimes.removeAll()
        started = false
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("gd_\(UUID().uuidString).mov")
        outputURL = url
        writer = try? AVAssetWriter(outputURL: url, fileType: .mov)
        self.rotationDegrees = rotationDegrees
        isRecording = (writer != nil)
    }

    private var rotationDegrees: Double = 0

    /// Proper display transform (rotation + translation) so the clip is upright,
    /// unlike a bare rotation which rotates content off-frame.
    private static func orientationTransform(degrees: Double, w: CGFloat, h: CGFloat) -> CGAffineTransform {
        switch ((Int(degrees.rounded()) % 360) + 360) % 360 {
        case 90:  return CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0)
        case 180: return CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
        case 270: return CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w)
        default:  return .identity
        }
    }

    /// Append a frame. Lazily configures the writer from the first frame's size.
    func append(_ sb: CMSampleBuffer) {
        guard isRecording, let w = writer else { return }

        if input == nil {
            guard let fmt = CMSampleBufferGetFormatDescription(sb) else { return }
            let dims = CMVideoFormatDescriptionGetDimensions(fmt)
            let settings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(dims.width),
                AVVideoHeightKey: Int(dims.height)
            ]
            let inp = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
            inp.expectsMediaDataInRealTime = true
            inp.transform = Self.orientationTransform(degrees: rotationDegrees,
                                                      w: CGFloat(dims.width), h: CGFloat(dims.height))
            if w.canAdd(inp) { w.add(inp) }
            input = inp
        }
        guard let inp = input else { return }

        let pts = CMSampleBufferGetPresentationTimeStamp(sb)
        if !started {
            w.startWriting()
            w.startSession(atSourceTime: pts)
            startPTS = pts            // movie time 0 corresponds to this capture time
            started = true
        }
        if w.status == .writing, inp.isReadyForMoreMediaData {
            inp.append(sb)
        }
    }

    func markEvent(at pts: CMTime) {
        guard isRecording else { return }
        eventTimes.append(pts)
    }

    /// Stop, finalize, then export one clip per throw. Reports clip count.
    func stop(completion: @escaping (Int) -> Void) {
        guard isRecording, let w = writer else { completion(0); return }
        isRecording = false
        input?.markAsFinished()
        w.finishWriting { [weak self] in
            guard let self, let url = self.outputURL, w.status == .completed else {
                DispatchQueue.main.async { completion(0) }; return
            }
            self.exportClips(from: url, completion: completion)
        }
    }

    // MARK: Clip extraction
    private func exportClips(from url: URL, completion: @escaping (Int) -> Void) {
        let asset = AVURLAsset(url: url)
        let throwTimes = eventTimes
        let start0 = startPTS
        let pre = preRoll, post = postRoll

        // Keep the app alive long enough to finish exporting if it's backgrounded.
        var bgTask = UIBackgroundTaskIdentifier.invalid
        bgTask = UIApplication.shared.beginBackgroundTask {
            if bgTask != .invalid { UIApplication.shared.endBackgroundTask(bgTask); bgTask = .invalid }
        }
        func finish(_ n: Int) {
            DispatchQueue.main.async {
                completion(n)
                if bgTask != .invalid { UIApplication.shared.endBackgroundTask(bgTask); bgTask = .invalid }
            }
        }

        Task { [weak self] in
            guard let self else { return }
            do {
                // Load properly (async) — a just-written asset isn't ready synchronously.
                let vtracks = try await asset.loadTracks(withMediaType: .video)
                guard let srcTrack = vtracks.first, !throwTimes.isEmpty else { finish(0); return }
                let transform = try await srcTrack.load(.preferredTransform)
                let trackRange = try await srcTrack.load(.timeRange)
                // Clamp to the actual track end (often a hair before asset.duration).
                let lo = trackRange.start
                let hi = CMTimeRangeGetEnd(trackRange)

                let ts: CMTimeScale = 600
                let windows: [CMTimeRange] = throwTimes.map { absT in
                    let t = CMTimeSubtract(absT, start0)   // movie-relative time
                    let s = CMTimeMaximum(lo, CMTimeSubtract(t, CMTime(seconds: pre, preferredTimescale: ts)))
                    let e = CMTimeMinimum(hi, CMTimeAdd(t, CMTime(seconds: post, preferredTimescale: ts)))
                    return CMTimeRange(start: s, duration: CMTimeSubtract(e, s))
                }.filter { $0.duration.seconds > 0.1 }

                let segments = self.mergeRanges(windows)
                guard !segments.isEmpty else { finish(0); return }

                // Splice every throw window into one highlights reel. One bad
                // segment is skipped rather than failing the whole export.
                let comp = AVMutableComposition()
                guard let compTrack = comp.addMutableTrack(withMediaType: .video,
                                                           preferredTrackID: kCMPersistentTrackID_Invalid) else {
                    finish(0); return
                }
                compTrack.preferredTransform = transform    // keep orientation
                var cursor = CMTime.zero
                var insertedAny = false
                for r in segments {
                    do {
                        try compTrack.insertTimeRange(r, of: srcTrack, at: cursor)
                        cursor = CMTimeAdd(cursor, r.duration)
                        insertedAny = true
                    } catch { continue }
                }
                guard insertedAny else { finish(0); return }

                guard let session = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality) else {
                    finish(0); return
                }
                let out = ClipStore.newClipURL()   // saved in-app (Documents)
                session.outputURL = out
                session.outputFileType = .mov
                await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                    session.exportAsynchronously { cont.resume() }
                }
                guard session.status == .completed else { finish(0); return }
                // Primary: in-app clip is now saved. Also copy to Photos best-effort.
                self.saveToPhotos(out) { _ in }
                finish(throwTimes.count)
            } catch {
                finish(0)
            }
        }
    }

    private func mergeRanges(_ ranges: [CMTimeRange]) -> [CMTimeRange] {
        let sorted = ranges.sorted { $0.start < $1.start }
        var out: [CMTimeRange] = []
        for r in sorted {
            if var last = out.last, r.start <= last.end {
                let newEnd = CMTimeMaximum(last.end, r.end)
                last = CMTimeRange(start: last.start, duration: CMTimeSubtract(newEnd, last.start))
                out[out.count - 1] = last
            } else {
                out.append(r)
            }
        }
        return out
    }

    private func saveToPhotos(_ url: URL, done: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { done(false); return }
            PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: nil)
            } completionHandler: { ok, _ in done(ok) }
        }
    }
}
