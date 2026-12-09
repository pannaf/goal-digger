#!/usr/bin/env python3
"""Extract every Nth frame from a video into a folder + a manifest.json.

    /tmp/gdtrain/bin/python extract_nth.py VIDEO OUTDIR --every 10
"""
import argparse, json, os, cv2

ap = argparse.ArgumentParser()
ap.add_argument("video")
ap.add_argument("outdir")
ap.add_argument("--every", type=int, default=10, help="every Nth frame")
ap.add_argument("--seconds", type=float, default=None, help="sample every S seconds (overrides --every)")
args = ap.parse_args()

os.makedirs(args.outdir, exist_ok=True)
cap = cv2.VideoCapture(args.video)
if args.seconds is not None:
    fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
    args.every = max(1, int(round(fps * args.seconds)))
    print(f"sampling every {args.seconds}s = every {args.every} frames (fps {fps:.1f})")
i, manifest = 0, []
while True:
    ok, frame = cap.read()
    if not ok:
        break
    if i % args.every == 0:
        name = f"frame_{i:05d}.jpg"
        cv2.imwrite(os.path.join(args.outdir, name), frame)
        h, w = frame.shape[:2]
        manifest.append({"image": name, "width": int(w), "height": int(h)})
    i += 1
cap.release()

with open(os.path.join(args.outdir, "manifest.json"), "w") as f:
    json.dump(manifest, f)
print(f"wrote {len(manifest)} frames (every {args.every}) to {args.outdir}")
