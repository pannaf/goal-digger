#!/usr/bin/env python3
"""Extract frames from a video and auto-label the ball by color, producing a
Create ML object-detection dataset plus boxed preview images to spot-check.

Usage:
    /tmp/gdtrain/bin/python autolabel.py VIDEO.mov --out OUTDIR --fps 3

Output:
    OUTDIR/dataset/*.jpg + annotations.json   <- feed this folder to Create ML
    OUTDIR/previews/*.jpg                      <- review these; delete bad boxes,
                                                  then run finalize.py
"""
import argparse, json, os, sys
import cv2
import numpy as np

# HSV gates (OpenCV: H 0-179, S/V 0-255). Vivid yellow + red water-polo ball.
YELLOW_LO = (15, 120, 90)
YELLOW_HI = (38, 255, 255)
RED1_LO, RED1_HI = (0, 120, 90), (10, 255, 255)
RED2_LO, RED2_HI = (168, 120, 90), (179, 255, 255)

# Keep a frame's auto-label only if the blob looks ball-like.
AREA_FRAC_MIN = 0.003
AREA_FRAC_MAX = 0.85
ASPECT_MIN, ASPECT_MAX = 0.5, 2.0
FILL_MIN = 0.45          # blob area / bbox area (round, filled ball)


def ball_box(bgr):
    """Return (x, y, w, h) pixel bbox of the largest ball-colored blob, or None."""
    hsv = cv2.cvtColor(bgr, cv2.COLOR_BGR2HSV)
    mask = cv2.inRange(hsv, YELLOW_LO, YELLOW_HI)
    mask |= cv2.inRange(hsv, RED1_LO, RED1_HI)
    mask |= cv2.inRange(hsv, RED2_LO, RED2_HI)
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
    mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, k)
    mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, k)

    n, _, stats, _ = cv2.connectedComponentsWithStats(mask, connectivity=8)
    if n <= 1:
        return None
    # largest non-background component
    idx = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
    x, y, w, h, area = stats[idx]
    H, W = bgr.shape[:2]
    frac = area / float(W * H)
    aspect = w / float(h) if h else 0
    fill = area / float(w * h) if w and h else 0
    if not (AREA_FRAC_MIN <= frac <= AREA_FRAC_MAX): return None
    if not (ASPECT_MIN <= aspect <= ASPECT_MAX):     return None
    if fill < FILL_MIN:                              return None
    return int(x), int(y), int(w), int(h)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("videos", nargs="+", help="video file(s)")
    ap.add_argument("--out", required=True)
    ap.add_argument("--fps", type=float, default=3.0, help="frames/sec to sample")
    ap.add_argument("--label", default="ball")
    args = ap.parse_args()

    ds = os.path.join(args.out, "dataset")
    pv = os.path.join(args.out, "previews")
    os.makedirs(ds, exist_ok=True)
    os.makedirs(pv, exist_ok=True)

    annotations = []
    kept = skipped = 0
    for vid in args.videos:
        cap = cv2.VideoCapture(vid)
        if not cap.isOpened():
            print(f"!! could not open {vid}", file=sys.stderr); continue
        src_fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
        step = max(1, int(round(src_fps / args.fps)))
        base = os.path.splitext(os.path.basename(vid))[0]
        i = 0
        while True:
            ok, frame = cap.read()
            if not ok: break
            if i % step == 0:
                box = ball_box(frame)
                if box:
                    x, y, w, h = box
                    name = f"{base}_{i:05d}.jpg"
                    cv2.imwrite(os.path.join(ds, name), frame)
                    prev = frame.copy()
                    cv2.rectangle(prev, (x, y), (x + w, y + h), (0, 255, 0), 3)
                    cv2.imwrite(os.path.join(pv, name), prev)
                    annotations.append({
                        "image": name,
                        "annotations": [{
                            "label": args.label,
                            "coordinates": {    # Create ML wants box CENTER, pixels
                                "x": x + w / 2.0, "y": y + h / 2.0,
                                "width": float(w), "height": float(h),
                            }
                        }]
                    })
                    kept += 1
                else:
                    skipped += 1
            i += 1
        cap.release()

    with open(os.path.join(ds, "annotations.json"), "w") as f:
        json.dump(annotations, f, indent=2)
    print(f"kept {kept} labeled frames, skipped {skipped} (no confident ball).")
    print(f"Review boxes in: {pv}")
    print(f"Delete bad ones there, then run finalize.py --out {args.out}")


if __name__ == "__main__":
    main()
