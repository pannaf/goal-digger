# Hardware setup — the ESP32 aim rig

The rig is one **ESP32-WROOM** driving one **servo** that pans the phone. Rather
than flash the full firmware and hope, bring it up one layer at a time — each tiny
sketch in `esp32_*/` answers one question, so when something's wrong you know
exactly which layer broke.

## What you need

- **ESP32-WROOM** dev board + USB cable
- **Servo — use an MG996R** (metal gears, strong). A micro servo like an SG90 or
  MG90S is likely **too weak to hold a phone's weight** steady, even though they
  also have metal gears. I used an MG996R.
- **External 5V supply** for the servo (a MG996R can spike past what USB gives —
  don't power it from the ESP32's 5V pin)
- **Jumper wires** to connect the servo to the ESP32.
- A **pan bracket** to hold the servo, and a phone holder on the horn — see below.

### Mounting the phone

You need something to (a) seat the servo and (b) attach a phone holder to the
servo horn. I used [this pan/tilt servo bracket](https://www.amazon.com/Servo-Mount-Bracket-MG996R-Steering/dp/B07PQ12TXS),
cannibalized from an old [HackerBox 0024 "Vision Quest" kit](https://www.instructables.com/HackerBox-0024-Vision-Quest/).
Honest caveat: I can't fully vouch for it as a *phone* mount — I haven't stress-tested
how well a phone holder attaches to it — but it fits the MG996R well and has lots
of holes for mounting options. Treat it as a starting point, not a recommendation.

## Board reference

[ESP32-WROOM-32 datasheet (PDF)](https://cdn-shop.adafruit.com/product-files/3320/3320_module_datasheet.pdf).
Pinout for a common ESP32-WROOM-32 devkit — find **GPIO4** on the lower-right for
the servo signal:

![ESP32-WROOM-32 devkit pinout](docs/esp32-wroom-pinout.jpeg)

*Community pinout reference. Exact pin positions/labels vary by board revision —
cross-check your board's silkscreen.*

## Wiring the servo

| Servo wire | Connect to |
|------------|------------|
| signal (orange / white) | **GPIO4** on the ESP32 (see pinout above) |
| power (red) | **+5V** of the external supply |
| ground (brown / black) | **common ground** — tie the supply ground *and* the ESP32 GND together |

The common ground is the part people miss: the ESP32 and the servo supply must
share ground or the signal has no reference and the servo twitches or ignores you.

My breadboard wiring — the servo leads come in on the right (jumpered to the
board), USB for power/flashing up top:

![breadboard wiring close-up](docs/wiring-closeup.jpg)

## Toolchain

Arduino IDE (or `arduino-cli`) with **ESP32 board support** and the **ESP32Servo**
library installed. Select your ESP32-WROOM board and port.

> **Serial tip:** `arduino-cli monitor` often shows garbage or nothing because it
> doesn't pulse the auto-reset lines. Use `esp32_smoketest/monitor.py <port>`
> instead — it resets the board into your sketch and streams clean serial.

## Bring it up, one layer at a time

Flash each sketch, confirm it works, then move to the next.

### 1. Is the board alive? → `esp32_smoketest`
Blinks the onboard LED and prints chip info + a heartbeat over serial. Upload it,
open serial — a steady heartbeat means the board, USB, and toolchain all work.

> If the LED never blinks, your WROOM may route its LED to a different pin (or not
> have a user LED at all). Flash `esp32_ledfind` — it blinks each candidate GPIO
> in turn so you can spot which one (if any) drives an LED. The serial heartbeat
> from the smoke test is the real "it's alive" signal regardless.

### 2. Does the servo move? → `esp32_servotest`
With the servo wired (step above), this sweeps it `0 → 180 → 0` continuously and
prints the target angle. If it sweeps smoothly, your wiring and power are good. If
it jitters or stalls, suspect the shared ground or an underpowered supply.

### 3. Center and hold it → `esp32_servopark`
Parks the servo at **90° (center)** and holds. Flash this to stop the sweep and
mount the phone level on the horn — this is your mechanical zero.

### 4. Does the radio work? → `esp32_wifiscan`
Scans for nearby WiFi networks and prints them. A list = the radio is healthy
(no extra hardware needed). Quick sanity check before the AP firmware.

### 5. The real firmware → `esp32_aimserver`
Brings up a WiFi access point and an HTTP server that aims the servo:

- **AP:** SSID `goal-digger`, password `goaldigger`
- **Endpoint:** `GET http://192.168.4.1/aim?angle=0..180`

Test it without the app: from any phone/laptop, join the `goal-digger` network,
then open `http://192.168.4.1/aim?angle=120` in a browser — the servo should jump
to 120°. Try a few angles. Once that works, the iPhone app (which joins this AP
automatically and posts angles as it tracks the ball) will drive it the same way.

## My bench setup

Here's the whole thing on the bench during the hackathon — ESP32 on the breadboard
(left), the phone running the app and recording (center), laptop for flashing/logs.
It's a scrappy test rig, not the final poolside mount, but it's enough to prove the
detect → aim → record loop end to end.

![hackathon bench setup](docs/rig-bench-setup.jpg)

## Troubleshooting

| Symptom | Likely cause |
|---------|--------------|
| Garbage / nothing on serial | use `monitor.py`, not `arduino-cli monitor` |
| Servo twitches or ignores commands | ESP32 and servo supply don't share ground |
| Servo stalls under the phone's weight | underpowered supply — use external 5V, try an MG996R |
| Can't see the `goal-digger` network | aimserver didn't boot — recheck step 5's serial output |
