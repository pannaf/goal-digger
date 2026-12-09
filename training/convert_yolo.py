#!/usr/bin/env python3
"""Convert a Create ML object-detection dataset (annotations.json with pixel,
center-anchored boxes) into YOLO format (normalized cx cy w h label files) with
a train/val split and a data.yaml.

    /tmp/gdtrain/bin/python convert_yolo.py SRC_DIR OUT_DIR
"""
import argparse, json, os, shutil
import cv2

ap = argparse.ArgumentParser()
ap.add_argument("src")          # dir with annotations.json + images
ap.add_argument("out")          # yolo dataset dir to create
ap.add_argument("--val-every", type=int, default=7, help="put every Nth image in val")
args = ap.parse_args()

anns = json.load(open(os.path.join(args.src, "annotations.json")))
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
        c = ann["coordinates"]            # x,y = center px; width,height px
        cx, cy = c["x"] / W, c["y"] / H
        bw, bh = c["width"] / W, c["height"] / H
        lines.append(f"0 {cx:.6f} {cy:.6f} {bw:.6f} {bh:.6f}")
    with open(os.path.join(args.out, "labels", split, stem + ".txt"), "w") as f:
        f.write("\n".join(lines))
    if split == "train":
        n_train += 1
    else:
        n_val += 1

with open(os.path.join(args.out, "data.yaml"), "w") as f:
    f.write(f"path: {os.path.abspath(args.out)}\n")
    f.write("train: images/train\n")
    f.write("val: images/val\n")
    f.write("names:\n  0: ball\n")

print(f"YOLO dataset: {n_train} train, {n_val} val -> {args.out}")
