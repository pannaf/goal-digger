import CoreGraphics

/// Lightweight multi-object tracker: associates detections frame-to-frame by
/// nearest center, EMA-smooths each track's box, coasts through brief misses,
/// and only emits tracks confirmed over `minHits` frames (filters flicker/FPs).
/// A small on-device stand-in for ByteTrack (which only runs in Python).
final class BoxTracker {
    private struct Track { let id: Int; var box: CGRect; var conf: Float; var miss: Int; var hits: Int }
    private var tracks: [Track] = []
    private var nextId = 0

    private let gate: CGFloat     // max center distance to associate (frac of frame)
    private let alpha: CGFloat    // EMA smoothing (higher = snappier, lower = smoother)
    private let maxMiss: Int      // drop a track after this many missed frames
    private let minHits: Int      // frames a track must be seen before it's shown
    private let coast: Int        // keep showing a track this many frames after a miss

    init(gate: CGFloat = 0.08, alpha: CGFloat = 0.5, maxMiss: Int = 6, minHits: Int = 1, coast: Int = 2) {
        self.gate = gate; self.alpha = alpha; self.maxMiss = maxMiss; self.minHits = minHits; self.coast = coast
    }

    func update(_ dets: [(box: CGRect, conf: Float)]) -> [(box: CGRect, conf: Float)] {
        var matchedTrack = [Bool](repeating: false, count: tracks.count)
        var usedDet = [Bool](repeating: false, count: dets.count)

        // All det↔track pairs within the gate, matched greedily nearest-first.
        var pairs: [(d: Int, t: Int, dist: CGFloat)] = []
        for (di, de) in dets.enumerated() {
            let dc = CGPoint(x: de.box.midX, y: de.box.midY)
            for (ti, tr) in tracks.enumerated() {
                let dd = hypot(dc.x - tr.box.midX, dc.y - tr.box.midY)
                if dd <= gate { pairs.append((di, ti, dd)) }
            }
        }
        pairs.sort { $0.dist < $1.dist }
        for p in pairs where !usedDet[p.d] && !matchedTrack[p.t] {
            usedDet[p.d] = true; matchedTrack[p.t] = true
            tracks[p.t].box = lerpRect(tracks[p.t].box, dets[p.d].box, alpha)
            tracks[p.t].conf = dets[p.d].conf
            tracks[p.t].miss = 0
            tracks[p.t].hits += 1
        }
        for ti in tracks.indices where !matchedTrack[ti] { tracks[ti].miss += 1 }
        tracks.removeAll { $0.miss > maxMiss }
        for di in dets.indices where !usedDet[di] {
            tracks.append(Track(id: nextId, box: dets[di].box, conf: dets[di].conf, miss: 0, hits: 1)); nextId += 1
        }
        return tracks.filter { $0.hits >= minHits && $0.miss <= coast }.map { ($0.box, $0.conf) }
    }
}

func lerpRect(_ a: CGRect, _ b: CGRect, _ t: CGFloat) -> CGRect {
    CGRect(x: a.minX + (b.minX - a.minX) * t,
           y: a.minY + (b.minY - a.minY) * t,
           width: a.width + (b.width - a.width) * t,
           height: a.height + (b.height - a.height) * t)
}
