#!/usr/bin/env python3
"""Convert the REVIEWED frames (ball, player, cage) to a 3-class YOLO dataset.
Reviewed-but-empty frames are kept as negatives (empty label files).

    /tmp/gdtrain/bin/python convert_yolo3.py SRC_DIR OUT_DIR
"""
import argparse, json, os, shutil

CLASS = {"ball": 0, "player": 1, "cage": 2}

ap = argparse.ArgumentParser()
ap.add_argument("src"); ap.add_argument("out")
ap.add_argument("--val-every", type=int, default=7)
args = ap.parse_args()

anns = {a["image"]: a for a in json.load(open(os.path.join(args.src, "annotations.json")))}
status = json.load(open(os.path.join(args.src, "review_status.json")))
dims = {m["image"]: m for m in json.load(open(os.path.join(args.src, "manifest.json")))}
reviewed = sorted(n for n, v in status.items() if v == "reviewed")

for split in ["train", "val"]:
    os.makedirs(os.path.join(args.out, "images", split), exist_ok=True)
    os.makedirs(os.path.join(args.out, "labels", split), exist_ok=True)

n_train = n_val = neg = 0
for idx, name in enumerate(reviewed):
    img_path = os.path.join(args.src, name)
    if name not in dims or not os.path.exists(img_path):
        continue
    W, H = dims[name]["width"], dims[name]["height"]
    split = "val" if idx % args.val_every == 0 else "train"
    shutil.copy(img_path, os.path.join(args.out, "images", split, name))
    lines = []
    for ann in anns.get(name, {}).get("annotations", []):
        cid = CLASS.get(ann["label"])
        if cid is None:
            continue
        c = ann["coordinates"]
        lines.append(f"{cid} {c['x']/W:.6f} {c['y']/H:.6f} {c['width']/W:.6f} {c['height']/H:.6f}")
    stem = os.path.splitext(name)[0]
    with open(os.path.join(args.out, "labels", split, stem + ".txt"), "w") as f:
        f.write("\n".join(lines))
    if not lines:
        neg += 1
    n_train += split == "train"; n_val += split == "val"

with open(os.path.join(args.out, "data.yaml"), "w") as f:
    f.write(f"path: {os.path.abspath(args.out)}\n")
    f.write("train: images/train\nval: images/val\n")
    f.write("names:\n  0: ball\n  1: player\n  2: cage\n")

print(f"3-class dataset: {n_train} train, {n_val} val ({neg} negatives) -> {args.out}")
