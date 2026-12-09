#!/usr/bin/env python3
"""Convert a Create ML 2-class dataset (ball, player) to YOLO format.

    /tmp/gdtrain/bin/python convert_yolo2.py SRC_DIR OUT_DIR [--only-with-player]
"""
import argparse, json, os, shutil
import cv2

CLASS = {"ball": 0, "player": 1}

ap = argparse.ArgumentParser()
ap.add_argument("src")
ap.add_argument("out")
ap.add_argument("--val-every", type=int, default=7)
ap.add_argument("--only-with-player", action="store_true",
                help="keep only frames with >=1 player box (clean player training)")
args = ap.parse_args()

anns = json.load(open(os.path.join(args.src, "annotations.json")))
if args.only_with_player:
    anns = [a for a in anns if any(x["label"] == "player" for x in a["annotations"])]

for split in ["train", "val"]:
    os.makedirs(os.path.join(args.out, "images", split), exist_ok=True)
    os.makedirs(os.path.join(args.out, "labels", split), exist_ok=True)

n_train = n_val = 0
for idx, a in enumerate(sorted(anns, key=lambda x: x["image"])):
    img_path = os.path.join(args.src, a["image"])
    im = cv2.imread(img_path)
    if im is None:
        continue
    H, W = im.shape[:2]
    split = "val" if idx % args.val_every == 0 else "train"
    stem = os.path.splitext(a["image"])[0]
    shutil.copy(img_path, os.path.join(args.out, "images", split, a["image"]))
    lines = []
    for ann in a["annotations"]:
        cid = CLASS.get(ann["label"])
        if cid is None:
            continue
        c = ann["coordinates"]
        lines.append(f"{cid} {c['x']/W:.6f} {c['y']/H:.6f} {c['width']/W:.6f} {c['height']/H:.6f}")
    with open(os.path.join(args.out, "labels", split, stem + ".txt"), "w") as f:
        f.write("\n".join(lines))
    n_train += split == "train"
    n_val += split == "val"

with open(os.path.join(args.out, "data.yaml"), "w") as f:
    f.write(f"path: {os.path.abspath(args.out)}\n")
    f.write("train: images/train\nval: images/val\n")
    f.write("names:\n  0: ball\n  1: player\n")
print(f"YOLO 2-class dataset: {n_train} train, {n_val} val -> {args.out}")
