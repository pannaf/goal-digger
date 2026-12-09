# Goal Digger

A water-polo ball-tracking system: a phone watches the pool, detects the ball, players and goals on-device, pans a servo-mounted camera to follow the action, and auto-clips highlights (shots & goals) with live stats.

Two halves:

1. **ESP32 aim rig** — an ESP32-WROOM drives a servo that pans a phone in its cradle. It hosts a WiFi access point + HTTP server; the phone sends aim commands over the local network.
2. **iOS app** — a native SwiftUI app runs a custom-trained YOLO11 model (Core ML + Vision) to detect the **ball**, **players**, and **goals (cages)** in real time, closed-loop steers the servo to keep the ball centered, records the session, and auto-extracts highlight clips around detected shots and goals.

> ⚠️ This is a personal hobby project shared as-is. The trained model and detection are tuned to specific pools/footage and are **not** production-grade — the ball class in particular is hard (small, fast, splashy).

## Repo layout

```
ios/                     SwiftUI app (generated with XcodeGen from project.yml)
  GoalDigger/            app source
  model/BallNet.mlpackage  deployed 3-class Core ML model (ball/player/cage)
esp32_aimserver/         ESP32 sketch: WiFi AP + HTTP aim server + servo
esp32_*/                 smaller ESP32 test sketches (servo, wifi scan, smoke test)
training/                YOLO training + auto-label + labeling pipeline
  *.py                   extract frames, auto-label, convert to YOLO, serve labeler
  label_wp/index.html    in-browser 3-class labeling tool (ball/player/cage)
  TRAINING.md            training notes
```

## iOS app

Requires Xcode, an Apple developer account, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
cd ios
xcodegen generate          # creates GoalDigger.xcodeproj from project.yml
open GoalDigger.xcodeproj   # set your own DEVELOPMENT_TEAM, then build to a device
```

The camera and WiFi features need a real device (not the simulator). The app joins the ESP32's `goal-digger` access point automatically (requires the Hotspot Configuration entitlement / a paid account).

## ESP32 rig

Flash `esp32_aimserver/esp32_aimserver.ino` (Arduino / arduino-cli, `ESP32Servo` library). Servo data on GPIO4. It brings up a WiFi AP (`goal-digger`) and an HTTP server the app posts aim angles to.

## Training

The model is a YOLO11m detector (3 classes: ball, player, cage) trained with Ultralytics on Apple Silicon (MPS) and exported to Core ML with NMS baked in (Vision-compatible). See [`training/TRAINING.md`](training/TRAINING.md). Checkpoints, datasets, and source footage are gitignored (large; broadcast footage is not redistributable).

## License

No license yet — all rights reserved until one is added.
