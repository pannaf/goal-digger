#!/usr/bin/env python3
"""Convert the REVIEWED frames (ball/player/cage) into a YOLO detection dataset.

Reads the labeling set produced by the labeler (annotations.json, manifest.json,
review_status.json) and writes a YOLO dataset (images/ + labels/ + data.yaml).
Only frames marked "reviewed" are included; reviewed-but-empty frames are kept as
negatives (empty label files).

Train/val split is a CONTIGUOUS per-video tail: within each source video the last
~1/val_every of frames (a solid time block) go to val. This avoids the temporal
leakage you'd get from an every-Nth-frame split, where near-duplicate adjacent
frames land in both train and val and inflate the metrics.

    python3 convert_yolo.py label_wp yolo_ds
"""
import argparse, json, os, re, shutil
from collections import defaultdict

CLASS = {"ball": 0, "player": 1, "cage": 2}

ap = argparse.ArgumentParser()
ap.add_argument("src", help="labeling dir (contains annotations.json etc.)")
ap.add_argument("out", help="output YOLO dataset dir")
ap.add_argument("--val-every", type=int, default=7, help="1/N of each video -> val")
args = ap.parse_args()

anns = {a["image"]: a for a in json.load(open(os.path.join(args.src, "annotations.json")))}
status = json.load(open(os.path.join(args.src, "review_status.json")))
dims = {m["image"]: m for m in json.load(open(os.path.join(args.src, "manifest.json")))}

reviewed = [n for n, v in status.items()
            if v == "reviewed" and n in dims and os.path.exists(os.path.join(args.src, n))]

# Group by source video (strip the trailing frame number) and split off a
# contiguous tail of each for validation.
def video_key(name): return re.sub(r"_f?\d+\.(jpg|png|jpeg)$", "", name, flags=re.I)
groups = defaultdict(list)
for n in reviewed:
    groups[video_key(n)].append(n)

val_set = set()
for frames in groups.values():
    frames.sort()
    n_val = len(frames) // args.val_every
    val_set.update(frames[len(frames) - n_val:])

for split in ["train", "val"]:
    os.makedirs(os.path.join(args.out, "images", split), exist_ok=True)
    os.makedirs(os.path.join(args.out, "labels", split), exist_ok=True)

n_train = n_val = neg = 0
for name in reviewed:
    split = "val" if name in val_set else "train"
    W, H = dims[name]["width"], dims[name]["height"]
    shutil.copy(os.path.join(args.src, name), os.path.join(args.out, "images", split, name))
    lines = []
    for a in anns.get(name, {}).get("annotations", []):
        cid = CLASS.get(a["label"])
        if cid is None:
            continue
        c = a["coordinates"]
        lines.append(f"{cid} {c['x']/W:.6f} {c['y']/H:.6f} {c['width']/W:.6f} {c['height']/H:.6f}")
    stem = os.path.splitext(name)[0]
    with open(os.path.join(args.out, "labels", split, stem + ".txt"), "w") as f:
        f.write("\n".join(lines))
    if not lines:
        neg += 1
    n_train += split == "train"
    n_val += split == "val"

with open(os.path.join(args.out, "data.yaml"), "w") as f:
    f.write(f"path: {os.path.abspath(args.out)}\n")
    f.write("train: images/train\nval: images/val\n")
    f.write("names:\n  0: ball\n  1: player\n  2: cage\n")

print(f"{args.out}: {n_train} train, {n_val} val ({neg} negatives)")
