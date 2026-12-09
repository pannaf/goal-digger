#!/usr/bin/env python3
"""Use the round-1 model to pre-label PLAYERS on the frames you haven't labeled
yet, keeping your existing ball + player labels untouched. Writes back to
label_wp/annotations.json so the labeler shows the model's guesses to correct.

    /tmp/gdtrain/bin/python prelabel_round2.py [--conf 0.3]
"""
import argparse, json, os, cv2
from ultralytics import YOLO

ap = argparse.ArgumentParser()
ap.add_argument("--conf", type=float, default=0.30)
args = ap.parse_args()

DIR = "label_wp"
model = YOLO("runs/ball_player/weights/best.pt")
anns = json.load(open(f"{DIR}/annotations.json"))
by_img = {a["image"]: a for a in anns}
manifest = json.load(open(f"{DIR}/manifest.json"))

added = labeled_frames = 0
for m in manifest:
    name = m["image"]
    entry = by_img.get(name, {"image": name, "annotations": []})
    if any(x["label"] == "player" for x in entry["annotations"]):
        continue   # you already labeled players here — leave it
    img = cv2.imread(os.path.join(DIR, name))
    if img is None:
        continue
    res = model.predict(img, conf=args.conf, verbose=False)[0]
    n = 0
    for b in res.boxes:
        if int(b.cls[0]) != 1:   # class 1 = player
            continue
        x1, y1, x2, y2 = b.xyxy[0].tolist()
        entry["annotations"].append({"label": "player", "coordinates":
            {"x": (x1+x2)/2, "y": (y1+y2)/2, "width": x2-x1, "height": y2-y1}})
        n += 1
    if n:
        by_img[name] = entry
        added += n
        labeled_frames += 1

json.dump(list(by_img.values()), open(f"{DIR}/annotations.json", "w"), indent=2)
print(f"added {added} player pre-labels across {labeled_frames} new frames (conf>={args.conf})")
