#!/usr/bin/env python3
"""Extract N evenly-spaced frames from each video into one folder + manifest.
Filenames are prefixed by the video name so multiple games don't collide.

    /tmp/gdtrain/bin/python extract_games.py OUTDIR --count 40 VIDEO1 VIDEO2 ...
"""
import argparse, json, os, re
import cv2

ap = argparse.ArgumentParser()
ap.add_argument("outdir")
ap.add_argument("videos", nargs="+")
ap.add_argument("--count", type=int, default=40, help="frames per video")
args = ap.parse_args()

os.makedirs(args.outdir, exist_ok=True)
manifest = []
for vid in args.videos:
    cap = cv2.VideoCapture(vid)
    if not cap.isOpened():
        print(f"!! skip (cannot open) {vid}"); continue
    fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
    nframes = cap.get(cv2.CAP_PROP_FRAME_COUNT) or 0
    total_ms = (nframes / fps) * 1000 if nframes else 0
    base = re.sub(r"[^a-zA-Z0-9]+", "-", os.path.splitext(os.path.basename(vid))[0]).strip("-")
    saved = 0
    for k in range(args.count):
        # seek to an evenly-spaced time (robust across webm/mkv/mp4)
        t = ((k + 0.5) / args.count) * total_ms if total_ms else 0
        cap.set(cv2.CAP_PROP_POS_MSEC, t)
        ok, frame = cap.read()
        if not ok:
            continue
        name = f"{base}_{k:03d}.jpg"
        cv2.imwrite(os.path.join(args.outdir, name), frame)
        h, w = frame.shape[:2]
        manifest.append({"image": name, "width": int(w), "height": int(h)})
        saved += 1
    cap.release()
    print(f"{base}: {saved} frames")

with open(os.path.join(args.outdir, "manifest.json"), "w") as f:
    json.dump(manifest, f)
print(f"total {len(manifest)} frames -> {args.outdir}")
