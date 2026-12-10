# Training the detector

The app runs a **YOLO11m** object detector exported to Core ML. It finds three
classes in a water-polo pool: **ball**, **player** (cap/head), and **cage** (goal).

## Results

Trained with [Ultralytics](https://docs.ultralytics.com/) from COCO-pretrained
weights on Apple Silicon (MPS). Stopped at convergence (~epoch 62 of a 300-epoch
budget; validation mAP had plateaued for ~30 epochs).

**Dataset:** 1,678 hand-reviewed frames from **9 games** — 8 broadcast games
(NCAA / high-school footage) plus one game from my home pool — and 8 phone
screenshots of my pool. Split **per-video** (a contiguous time-tail of each game
held out for validation) so near-duplicate adjacent frames don't leak across
train/val.

**Validation performance** (238 held-out frames):

| class  | precision | recall | mAP@50 | mAP@50-95 |
|--------|:---------:|:------:|:------:|:---------:|
| all    |   0.963   | 0.932  | 0.971  |   0.822   |
| ball   |   0.941   | 0.905  | 0.958  |   0.747   |
| player |   0.966   | 0.931  | 0.970  |   0.822   |
| cage   | **0.982** |**0.961**|**0.985**| **0.896** |

Ball is the hardest class (small, fast, splashy, looks like a white cap). Cage and
player are strong.

![training curves](results/training_curves.svg)

*Left: training losses. Right: validation mAP climbing to the plateau (note the
early volatility before ~epoch 20 — normal while the LR warms up).*

## The pipeline

Set up a venv once:

```sh
python3 -m venv ~/gdtrain && source ~/gdtrain/bin/activate
pip install ultralytics   # pulls torch, opencv, etc.
```

### 1. Extract frames + auto-label
Sample frames from a video and pre-label them with the current model (so you're
*correcting* labels, not drawing from scratch). Appends to the labeling set as
NEEDS-REVIEW:

```sh
python extract_autolabel.py label_wp --count 150 --model path/to/best.pt game.mp4
```

### 2. Review in the browser
Serve the labeling tool and fix the auto-labels by hand — this human pass is what
makes the data good (never train on raw pseudo-labels):

```sh
python label_server.py label_wp      # open http://localhost:8000
```
Keys: `1/2/3` = ball/player/cage, drag to draw, `R` = mark reviewed, `Space` =
next unreviewed. (`relabel_unreviewed.py` re-labels only the unreviewed frames
with a newer model between rounds.)

### 3. Convert to a YOLO dataset
```sh
python convert_yolo.py label_wp yolo_ds
```

### 4. Train
```sh
yolo detect train data=yolo_ds/data.yaml model=yolo11m.pt \
     epochs=300 patience=50 imgsz=640 batch=16 device=mps
```

### 5. Export to Core ML (Vision-compatible, NMS baked in)
```sh
yolo export model=runs/detect/train/weights/best.pt format=coreml nms=True imgsz=640
```
Then drop `best.mlpackage` into the app as `ios/model/BallNet.mlpackage`.

> Note: Core ML NMS export needs torch 2.7 (torch 2.15 errors on the cast). The
> deployed model lives in the repo; checkpoints and datasets are gitignored.
