// esp32_servotest.ino
// Quick test for ONE standard positional servo (SG90 / MG996R) on the ESP32-WROOM.
// Sweeps 0 -> 180 -> 0 degrees continuously and prints the target angle.
//
// Wiring:
//   signal (orange/white) -> GPIO4
//   V+     (red)          -> EXTERNAL 5V supply
//   GND    (brown/black)  -> supply GND + ESP32 GND (common ground!)
//
// Needs the "ESP32Servo" library (installed via arduino-cli lib install "ESP32Servo").

#include <ESP32Servo.h>

const int SERVO_PIN = 4;

// Pulse width (microseconds) at the extremes. SG90s are usually ~500-2400us;
// MG996R ~500-2500us. Tweak if the servo doesn't reach full travel or buzzes
// at the ends (buzzing = you're pushing past its mechanical limit).
const int PULSE_MIN = 500;
const int PULSE_MAX = 2400;

Servo servo;

void setup() {
  Serial.begin(115200);
  delay(300);
  Serial.println();
  Serial.println(F("=== ESP32 servo sweep test (GPIO4) ==="));

  servo.setPeriodHertz(50);                        // standard 50 Hz servo frame
  servo.attach(SERVO_PIN, PULSE_MIN, PULSE_MAX);
  Serial.println(F("Attached. Sweeping 0 -> 180 -> 0..."));
}

// No Serial output inside this loop: printing here fills the serial buffer and
// stalls the sweep when no monitor is draining it. Keep the hot loop clean.
void sweep(int from, int to, int step) {
  for (int a = from; a != to + step; a += step) {
    servo.write(a);
    delay(7);                                      // lower = faster sweep (try 3-5 for very fast)
  }
}

void loop() {
  Serial.println(F("sweep: 0 -> 180"));
  sweep(0, 180, 1);     // up
  delay(500);
  Serial.println(F("sweep: 180 -> 0"));
  sweep(180, 0, -1);    // back down
  delay(500);
}
