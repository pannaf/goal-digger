# goal-digger iOS app

Live camera → detects a "sports ball" (YOLOv3-Tiny, Core ML) → maps its
horizontal position to a servo angle → HTTP GET to the ESP32 WiFi hotspot.

**The Xcode project is already generated and verified to build.** You only need
to set your signing team and press Run.

## Run it
1. Open the project:
   ```
   open ios/GoalDigger.xcodeproj
   ```
2. Select the **GoalDigger** target ▸ **Signing & Capabilities** ▸ pick your
   **Team** (a free Apple ID works — gives a 7-day build). "Automatically manage
   signing" is already on.
3. Plug in your iPhone, choose it as the run destination, press **Run** (⌘R).
   - First run: on the phone, trust the developer cert under
     **Settings ▸ General ▸ VPN & Device Management**.
   - Must be a **real iPhone** — the camera doesn't run in the Simulator.

Everything else — the 4 Swift files, the Core ML model, the camera +
local-network permissions, and the HTTP (ATS) exception — is already wired in.

## Use it with the ESP32
1. Flash `esp32_aimserver/` to the ESP32 (it becomes a WiFi hotspot).
2. On the iPhone: **Settings ▸ WiFi ▸ join "goal-digger"** (password `goaldigger`).
   It has no internet — that's expected; tap "Keep Trying WiFi" if iOS nags.
3. Launch the app, allow **Camera** and **Local Network**, point it at a ball.
   The green line tracks the ball; the servo follows.

## Tuning (all tiny edits)
- **Servo moves the wrong way?** In `GoalDigger/BallDetector.swift`, change
  `Int((cx * 180).rounded())` → `Int(((1 - cx) * 180).rounded())`.
- **Too jumpy?** Raise the `< 2` threshold in `GoalDigger/ESP32Client.swift`.
- **Different ESP32 IP?** Set `ESP32Client.shared.baseURL` (softAP default is
  `http://192.168.4.1`, which the firmware prints on boot).

## Regenerating the project
If you change `project.yml`, re-run from `ios/`:
```
xcodegen generate
```
