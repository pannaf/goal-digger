# Training a custom ball detector

Goal: a Core ML object detector that finds your water-polo ball by shape+texture
(robust to lighting/background), replacing the brittle color detector.

## 1. Shoot the video (you)
1–2 min, landscape. Dataset quality = model quality, so **vary everything**:
- **Backgrounds**: not just the wooden table — floor, wall, grass, held in hand.
- **Distance/scale**: close-up to far away.
- **Angles**: different sides of the ball, high/low.
- **Lighting**: bright, dim, shadowed.
- **Motion**: roll and throw it (some motion blur is good — that's what a throw looks like).

AirDrop it to this Mac and note the path (e.g. `~/Downloads/ball.mov`).

## 2. Auto-label (me — one command)
```
/tmp/gdtrain/bin/python autolabel.py ~/Downloads/ball.mov --out run1 --fps 3
```
Produces `run1/dataset/` (images + annotations.json) and `run1/previews/`
(frames with the auto-detected box drawn).

## 3. Spot-check (you — fast)
Open `run1/previews/` in Finder, Quick Look through them, and **delete any where
the green box is wrong** (off the ball, too big, on the table). Keep the good ones.

## 4. Finalize (me)
```
/tmp/gdtrain/bin/python finalize.py --out run1
```
Rebuilds the dataset to only the frames you kept.

## 5. Train in Create ML (you — mostly hands-off)
1. **Xcode ▸ Open Developer Tool ▸ Create ML**.
2. **New Document ▸ Object Detection**.
3. Drag `run1/dataset/` onto **Training Data**.
4. Click **Train** (~20–40 min on your Mac). Watch the preview tab test images.
5. **Output tab ▸ export** the `.mlmodel` (drag it to Finder, e.g. `BallDetector.mlmodel`).

## 6. Swap into the app (me)
Hand me the exported `.mlmodel` and I'll wire it back into a Vision pipeline
(replacing the color detector) and rebuild. We've done this swap before.

## If the auto-labels are mostly bad
The color thresholds in `autolabel.py` (YELLOW/RED HSV ranges) may need tuning for
your lighting. Tell me "lots skipped" or "boxes off" and I'll adjust them and
re-run step 2 — the review step is exactly how we catch this.
