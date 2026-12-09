#!/usr/bin/env python3
"""After you've deleted bad boxes from OUTDIR/previews, rebuild the dataset so
annotations.json (and images) only include the previews you kept.

Usage:
    /tmp/gdtrain/bin/python finalize.py --out OUTDIR
"""
import argparse, json, os

ap = argparse.ArgumentParser()
ap.add_argument("--out", required=True)
args = ap.parse_args()

ds = os.path.join(args.out, "dataset")
pv = os.path.join(args.out, "previews")
ann_path = os.path.join(ds, "annotations.json")

with open(ann_path) as f:
    anns = json.load(f)

kept_names = set(os.listdir(pv))
keep = [a for a in anns if a["image"] in kept_names]
dropped = len(anns) - len(keep)

# Remove dataset images whose preview was deleted.
for a in anns:
    if a["image"] not in kept_names:
        p = os.path.join(ds, a["image"])
        if os.path.exists(p):
            os.remove(p)

with open(ann_path, "w") as f:
    json.dump(keep, f, indent=2)

print(f"Final dataset: {len(keep)} images (dropped {dropped}).")
print(f"Open this folder in Create ML (Object Detection):\n    {ds}")
