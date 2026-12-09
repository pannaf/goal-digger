import CoreImage
import CoreVideo
import ImageIO

/// Finds the ball by color — saturated yellow + red — and returns its bounding
/// box in Vision convention (normalized, origin bottom-left). Fast: it downs
/// the frame to a small size and thresholds in HSV. Tune the gates for your
/// lighting if needed.
final class ColorBallDetector {
    private let ctx = CIContext(options: [.useSoftwareRenderer: false])
    private let targetW: CGFloat = 160     // analysis resolution (downscaled)
    private let minPixels = 30             // ignore blobs smaller than this

    // HSV gates (hue 0...1). High saturation rejects the dull wooden table/skin
    // (the ball's panels are vivid; raise satMin further if the table still leaks).
    private let satMin: Float = 0.55
    private let valMin: Float = 0.35
    private let yellowLo: Float = 0.07     // yellow/orange band
    private let yellowHi: Float = 0.19
    private let redLo: Float = 0.95        // red wraps around hue 0
    private let redHi: Float = 0.05

    func detect(_ pb: CVPixelBuffer, orientation: CGImagePropertyOrientation) -> CGRect? {
        var ci = CIImage(cvPixelBuffer: pb).oriented(orientation)
        let scale = targetW / ci.extent.width
        ci = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        ci = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.minX, y: -ci.extent.minY))
        let w = Int(ci.extent.width.rounded()), h = Int(ci.extent.height.rounded())
        guard w > 0, h > 0 else { return nil }

        var buf = [UInt8](repeating: 0, count: w * h * 4)
        ctx.render(ci, toBitmap: &buf, rowBytes: w * 4,
                   bounds: CGRect(x: 0, y: 0, width: w, height: h),
                   format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())

        // Build a binary mask of ball-colored pixels.
        let n = w * h
        var mask = [Bool](repeating: false, count: n)
        var total = 0
        for idx in 0..<n {
            let i = idx * 4
            let r = Float(buf[i]) / 255, g = Float(buf[i+1]) / 255, b = Float(buf[i+2]) / 255
            if isBallColor(r, g, b) { mask[idx] = true; total += 1 }
        }
        guard total >= minPixels else { return nil }

        // Largest connected blob (4-connectivity flood fill) = the ball. This
        // ignores disconnected regions like the table, so the box stays tight.
        var visited = [Bool](repeating: false, count: n)
        var stack = [Int]()
        var best = (size: 0, minX: w, maxX: 0, minY: h, maxY: 0)
        for s in 0..<n where mask[s] && !visited[s] {
            stack.removeAll(keepingCapacity: true)
            stack.append(s); visited[s] = true
            var size = 0, mnx = w, mxx = 0, mny = h, mxy = 0
            while let p = stack.popLast() {
                let px = p % w, py = p / w
                size += 1
                if px < mnx { mnx = px }; if px > mxx { mxx = px }
                if py < mny { mny = py }; if py > mxy { mxy = py }
                if px > 0,     mask[p-1], !visited[p-1] { visited[p-1] = true; stack.append(p-1) }
                if px < w-1,   mask[p+1], !visited[p+1] { visited[p+1] = true; stack.append(p+1) }
                if py > 0,     mask[p-w], !visited[p-w] { visited[p-w] = true; stack.append(p-w) }
                if py < h-1,   mask[p+w], !visited[p+w] { visited[p+w] = true; stack.append(p+w) }
            }
            if size > best.size { best = (size, mnx, mxx, mny, mxy) }
        }
        guard best.size >= minPixels else { return nil }

        // Bitmap is top-left origin; convert to Vision bottom-left normalized.
        let nx = CGFloat(best.minX) / CGFloat(w)
        let nxMax = CGFloat(best.maxX + 1) / CGFloat(w)
        let yMax = 1 - CGFloat(best.minY) / CGFloat(h)   // top of box (Vision y up)
        let yMin = 1 - CGFloat(best.maxY + 1) / CGFloat(h)
        return CGRect(x: nx, y: yMin, width: nxMax - nx, height: yMax - yMin)
    }

    private func isBallColor(_ r: Float, _ g: Float, _ b: Float) -> Bool {
        let (h, s, v) = rgbToHSV(r, g, b)
        guard s >= satMin, v >= valMin else { return false }
        let yellow = h >= yellowLo && h <= yellowHi
        let red = h >= redLo || h <= redHi
        return yellow || red
    }

    private func rgbToHSV(_ r: Float, _ g: Float, _ b: Float) -> (Float, Float, Float) {
        let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
        var h: Float = 0
        if d != 0 {
            if mx == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6) }
            else if mx == g { h = (b - r) / d + 2 }
            else { h = (r - g) / d + 4 }
            h /= 6
            if h < 0 { h += 1 }
        }
        return (h, mx == 0 ? 0 : d / mx, mx)
    }
}
