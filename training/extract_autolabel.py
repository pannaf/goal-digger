#!/usr/bin/env python3
"""Extract ~N frames/video, auto-label ball+player with the trained model, and
append them to the labeling set as NEEDS-REVIEW. Existing hand-labeled frames
are preserved and marked REVIEWED.

    /tmp/gdtrain/bin/python extract_autolabel.py OUTDIR --count 150 --model M.pt VIDEO...
"""
import argparse, json, os, re
import cv2
from ultralytics import YOLO

ap = argparse.ArgumentParser()
ap.add_argument("outdir")
ap.add_argument("videos", nargs="+")
ap.add_argument("--count", type=int, default=150)
ap.add_argument("--model", required=True)
ap.add_argument("--conf", type=float, default=0.35)
args = ap.parse_args()

model = YOLO(args.model)
ann_path = os.path.join(args.outdir, "annotations.json")
man_path = os.path.join(args.outdir, "manifest.json")

existing = json.load(open(ann_path)) if os.path.exists(ann_path) else []
existing_names = {a["image"] for a in existing}
old_manifest = json.load(open(man_path)) if os.path.exists(man_path) else []
man_by_name = {m["image"]: m for m in old_manifest}

new_anns, new_manifest = [], []
for vid in args.videos:
    cap = cv2.VideoCapture(vid)
    if not cap.isOpened():
        print("skip", vid); continue
    fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
    nframes = cap.get(cv2.CAP_PROP_FRAME_COUNT) or 0
    total_ms = (nframes / fps) * 1000 if nframes else 0
    base = re.sub(r"[^a-zA-Z0-9]+", "-", os.path.splitext(os.path.basename(vid))[0]).strip("-")
    added = 0
    for k in range(args.count):
        cap.set(cv2.CAP_PROP_POS_MSEC, ((k + 0.5) / args.count) * total_ms)
        ok, frame = cap.read()
        if not ok:
            continue
        fn = int(cap.get(cv2.CAP_PROP_POS_FRAMES))
        name = f"{base}_f{fn:06d}.jpg"
        path = os.path.join(args.outdir, name)
        if name in existing_names or name in man_by_name or os.path.exists(path):
            continue   # already have this frame
        cv2.imwrite(path, frame)
        H, W = frame.shape[:2]
        res = model.predict(frame, conf=args.conf, verbose=False)[0]
        anns = []
        for b in res.boxes:
            label = model.names[int(b.cls[0])]        # "ball" or "player"
            x1, y1, x2, y2 = b.xyxy[0].tolist()
            anns.append({"label": label, "coordinates":
                {"x": (x1+x2)/2, "y": (y1+y2)/2, "width": x2-x1, "height": y2-y1}})
        new_anns.append({"image": name, "annotations": anns})
        new_manifest.append({"image": name, "width": int(W), "height": int(H)})
        added += 1
    cap.release()
    print(f"{base}: +{added}")

all_anns = existing + new_anns
json.dump(all_anns, open(ann_path, "w"), indent=2)

manifest = old_manifest + new_manifest
json.dump(manifest, open(man_path, "w"))

# Preserve the human review flags: load the existing status verbatim and only
# add the newly-extracted frames as "auto". NEVER rebuild from "has annotations"
# — auto-labeled frames have annotations too, so that wrongly marks them reviewed
# and destroys the real reviewed/auto distinction.
status_path = os.path.join(args.outdir, "review_status.json")
status = json.load(open(status_path)) if os.path.exists(status_path) else {}
for m in new_manifest:
    status.setdefault(m["image"], "auto")   # new frames need review; don't touch existing flags
json.dump(status, open(status_path, "w"))

n_reviewed = sum(1 for v in status.values() if v == "reviewed")
print(f"\nreviewed(preserved): {n_reviewed} | new auto-labeled: {len(new_anns)} | total frames: {len(manifest)}")
