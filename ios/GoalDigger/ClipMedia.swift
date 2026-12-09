import SwiftUI
import AVKit

/// In-memory thumbnail cache so re-entering Clips/Home is instant.
final class ThumbCache {
    static let shared = ThumbCache()
    private let cache = NSCache<NSURL, UIImage>()
    func image(for url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }
    func set(_ img: UIImage, for url: URL) { cache.setObject(img, forKey: url as NSURL) }
}

func thumbnail(_ url: URL) async -> UIImage? {
    if let cached = ThumbCache.shared.image(for: url) { return cached }
    let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    gen.appliesPreferredTrackTransform = true
    gen.maximumSize = CGSize(width: 420, height: 260)
    let img: UIImage? = await withCheckedContinuation { cont in
        gen.generateCGImagesAsynchronously(
            forTimes: [NSValue(time: CMTime(seconds: 0.6, preferredTimescale: 600))]
        ) { _, cg, _, _, _ in cont.resume(returning: cg.map { UIImage(cgImage: $0) }) }
    }
    if let img { ThumbCache.shared.set(img, for: url) }
    return img
}

func clipDuration(_ url: URL) async -> String? {
    guard let d = try? await AVURLAsset(url: url).load(.duration), d.seconds.isFinite else { return nil }
    let s = Int(d.seconds.rounded())
    return String(format: "%d:%02d", s / 60, s % 60)
}

struct ClipPlayer: View {
    let url: URL
    var body: some View {
        VideoPlayer(player: AVPlayer(url: url))
            .ignoresSafeArea()
            .navigationTitle("Clip")
            .navigationBarTitleDisplayMode(.inline)
    }
}
