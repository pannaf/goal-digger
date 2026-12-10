# Goal Digger 🤽

An iPhone watches a water-polo game, detects the **ball, players, and goals**
on-device in real time, **pans a servo-mounted camera to follow the ball**, and
**auto-clips the highlights** (shots & goals) with live stats — no cloud, no
internet.

It has two halves that talk over a local WiFi network:

```
   ┌─────────────────┐   aim angle (HTTP)   ┌──────────────────┐
   │   iPhone app     │ ───────────────────▶ │   ESP32 + servo   │
   │ (detect + clip)  │   over the ESP32's   │  (pans the phone) │
   └─────────────────┘      own WiFi AP      └──────────────────┘
```

1. **iPhone app** (`ios/`) — SwiftUI + Core ML/Vision. Runs a custom YOLO11
   detector, keeps the ball centered via a closed-loop controller, records the
   session, and extracts highlight clips around detected shots and goals.
2. **ESP32 aim rig** (`esp32_aimserver/`) — drives a servo that physically pans
   the phone. Hosts its own WiFi access point + HTTP server; the phone posts aim
   angles to it.

> Personal hobby project, shared as-is. The detector is tuned to specific
> pools/footage and isn't production-grade — the **ball** class especially is hard
> (small, fast, and easily confused with a white swim cap).

## What's in here

```
ios/                        iOS app (SwiftUI). Generated with XcodeGen.
  GoalDigger/               app source (detector, tracking, clip recorder, UI)
  model/BallNet.mlpackage   the trained 3-class Core ML model (ready to use)
esp32_aimserver/            the rig firmware: WiFi AP + HTTP aim server + servo
esp32_smoketest/ servotest/ wifiscan/ ...   tiny bring-up test sketches
HARDWARE.md                 ← wiring + step-by-step hardware bring-up
training/                   how the model was made (scripts + labeler + notes)
  TRAINING.md               ← start here for the model
  results/training_curves.svg
```

## Try it

### The model (no app needed)
`ios/model/BallNet.mlpackage` is a standard Core ML object detector
(`ball` / `player` / `cage`, Vision-compatible with NMS baked in). Drop it into any
Xcode project, or load it with `coremltools` in Python. It's **free to reuse** —
see [performance numbers and curves](training/TRAINING.md).

### The iOS app
Needs Xcode, a (free) Apple account, [XcodeGen](https://github.com/yonaskolb/XcodeGen),
and a **real device** (camera + WiFi don't work in the simulator).

```sh
cd ios
xcodegen generate            # build GoalDigger.xcodeproj from project.yml
open GoalDigger.xcodeproj     # set your DEVELOPMENT_TEAM in Signing, then run
```

The app joins the ESP32's `goal-digger` WiFi automatically (needs the Hotspot
Configuration entitlement, i.e. a paid Apple account). Without the rig, it still
detects, records, and shows stats — it just has nothing to steer.

### The ESP32 rig
An ESP32-WROOM pans the phone with a servo. **[HARDWARE.md](HARDWARE.md)** walks
through it layer by layer — the `esp32_*` folders are tiny test sketches that each
answer one question (is the board alive? does the servo move? does WiFi work?)
before you flash the full `esp32_aimserver` firmware. Servo signal on **GPIO4**;
on boot the firmware brings up a `goal-digger` WiFi AP + an HTTP server the app
aims at.

## How the detection → action loop works

Each camera frame (in `ios/GoalDigger/BallDetector.swift`):
1. **Detect** ball / players / goals with the Core ML model (Vision).
2. **Track** the ball robustly — confidence floor, spatial gating, and coasting
   through brief dropouts (the ball goes underwater a lot).
3. **Aim** — a proportional controller with a deadband nudges the servo to keep
   the ball centered (only while it's drifted out of a comfortable middle band).
4. **Clip & count** — flag a **shot** (ball moving fast toward a goal) or a
   **goal** (ball reaching the net), and cut a 3s-padded highlight around each.
   The **Stats** tab shows shots, goals, shooting %, and shot speed.

## Train your own

The full extract → auto-label → human-review → convert → train → export pipeline,
with commands and results, is in **[training/TRAINING.md](training/TRAINING.md)**.
(Checkpoints, datasets, and source footage are gitignored — large, and much of the
footage is broadcast and not mine to redistribute.)

## License

[MIT](LICENSE) © 2026 Panna Felsen — use the code and model freely, just keep the
notice.

Caveat on the model: `BallNet.mlpackage` was trained partly on third-party
broadcast footage (NCAA/high-school game video) that I don't own. The MIT license
covers *this project's* code and the trained weights as provided; it doesn't grant
any rights to that underlying footage. The model is provided **as-is**, for
research/hobby use — no warranty.
