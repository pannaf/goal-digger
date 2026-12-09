#!/usr/bin/env python3
"""Phase 1 game analysis: track players (COCO person + ByteTrack) + detect the
ball (custom model), assign possession to the nearest player, and write an
annotated clip + a possession summary.

    /tmp/gdtrain/bin/python analyze_v1.py VIDEO --start 60 --dur 20 --out out.mp4
"""
import argparse, cv2, math
from collections import defaultdict
from ultralytics import YOLO

ap = argparse.ArgumentParser()
ap.add_argument("video")
ap.add_argument("--start", type=float, default=0)
ap.add_argument("--dur", type=float, default=20)
ap.add_argument("--out", default="analysis.mp4")
ap.add_argument("--person-conf", type=float, default=0.35)
ap.add_argument("--ball-conf", type=float, default=0.30)
args = ap.parse_args()

person_model = YOLO("yolo11s.pt")                       # COCO pretrained (person = class 0)
ball_model = YOLO("runs/ball/weights/best.pt")          # our custom ball detector

cap = cv2.VideoCapture(args.video)
fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
W = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH)); H = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
start_f = int(args.start * fps); end_f = int((args.start + args.dur) * fps)
cap.set(cv2.CAP_PROP_POS_FRAMES, start_f)
writer = cv2.VideoWriter(args.out, cv2.VideoWriter_fourcc(*"mp4v"), fps, (W, H))

possession = defaultdict(int)   # track_id -> frames holding the ball
total_ball_frames = 0
fidx = start_f
while fidx < end_f:
    ok, frame = cap.read()
    if not ok:
        break

    # --- players: detect + track (persistent IDs) ---
    pres = person_model.track(frame, classes=[0], conf=args.person_conf,
                              persist=True, tracker="bytetrack.yaml", verbose=False)[0]
    players = []   # (id, cx, cy, box)
    if pres.boxes.id is not None:
        for box, tid in zip(pres.boxes.xyxy.cpu().numpy(), pres.boxes.id.cpu().numpy()):
            x1, y1, x2, y2 = box
            players.append((int(tid), (x1 + x2) / 2, (y1 + y2) / 2, (x1, y1, x2, y2)))

    # --- ball: detect (highest-confidence) ---
    bres = ball_model(frame, conf=args.ball_conf, verbose=False)[0]
    ball = None
    if len(bres.boxes):
        b = max(bres.boxes, key=lambda b: float(b.conf[0]))
        x1, y1, x2, y2 = b.xyxy[0].cpu().numpy()
        ball = ((x1 + x2) / 2, (y1 + y2) / 2, (x1, y1, x2, y2), float(b.conf[0]))

    # --- possession: nearest player to the ball ---
    holder = None
    if ball and players:
        bx, by = ball[0], ball[1]
        holder = min(players, key=lambda p: math.hypot(p[1] - bx, p[2] - by))[0]
        possession[holder] += 1
        total_ball_frames += 1

    # --- draw ---
    for tid, cx, cy, (x1, y1, x2, y2) in players:
        color = (0, 215, 255) if tid == holder else (255, 180, 0)
        cv2.rectangle(frame, (int(x1), int(y1)), (int(x2), int(y2)), color, 2)
        cv2.putText(frame, f"P{tid}", (int(x1), int(y1) - 6),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.6, color, 2)
    if ball:
        x1, y1, x2, y2 = ball[2]
        cv2.rectangle(frame, (int(x1), int(y1)), (int(x2), int(y2)), (0, 255, 0), 3)
        cv2.putText(frame, f"ball {int(ball[3]*100)}%", (int(x1), int(y1) - 6),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.6, (0, 255, 0), 2)
    if holder is not None:
        cv2.putText(frame, f"possession: P{holder}", (20, 40),
                    cv2.FONT_HERSHEY_SIMPLEX, 1.0, (0, 215, 255), 2)
    writer.write(frame)
    fidx += 1

cap.release(); writer.release()

print(f"\nwrote {args.out}")
print(f"ball visible in {total_ball_frames} frames")
if total_ball_frames:
    print("possession (share of ball-visible frames):")
    for tid, n in sorted(possession.items(), key=lambda kv: -kv[1])[:8]:
        print(f"  P{tid}: {100*n/total_ball_frames:.0f}%  ({n} frames)")
