#!/usr/bin/env python3
"""Re-label only the UNREVIEWED frames with the new 3-class model (ball/player/
cage). Reviewed (human) frames are left untouched.

    /tmp/gdtrain/bin/python relabel_unreviewed.py [--conf 0.3]
"""
import argparse, json, os
import cv2
from ultralytics import YOLO

ap = argparse.ArgumentParser()
ap.add_argument("--conf", type=float, default=0.3)
ap.add_argument("--model", default="runs/ball_player_cage/weights/best.pt")
args = ap.parse_args()

DIR = "label_wp"
model = YOLO(args.model)
anns = {a["image"]: a for a in json.load(open(f"{DIR}/annotations.json"))}
status = json.load(open(f"{DIR}/review_status.json"))
manifest = json.load(open(f"{DIR}/manifest.json"))

updated = 0
from collections import Counter
cls = Counter()
for m in manifest:
    name = m["image"]
    if status.get(name) == "reviewed":
        continue   # keep human labels
    img = cv2.imread(os.path.join(DIR, name))
    if img is None:
        continue
    res = model.predict(img, conf=args.conf, verbose=False)[0]
    a = []
    for b in res.boxes:
        label = model.names[int(b.cls[0])]
        x1, y1, x2, y2 = b.xyxy[0].tolist()
        a.append({"label": label, "coordinates":
            {"x": (x1+x2)/2, "y": (y1+y2)/2, "width": x2-x1, "height": y2-y1}})
        cls[label] += 1
    if a:
        anns[name] = {"image": name, "annotations": a}
    else:
        anns.pop(name, None)
    updated += 1

json.dump(list(anns.values()), open(f"{DIR}/annotations.json", "w"), indent=2)
print(f"re-labeled {updated} unreviewed frames with new model. new boxes: {dict(cls)}")
