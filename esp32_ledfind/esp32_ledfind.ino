// esp32_ledfind.ino
// Blinks each candidate LED pin in turn and prints which one is active,
// so you can watch the board and see which GPIO drives the onboard LED.
// Pins 6-11 are intentionally skipped (wired to the SPI flash).

const int pins[] = {2, 4, 5, 12, 13, 14, 15, 16, 17, 18, 19, 21, 22, 23, 25, 26, 27, 32, 33};
const int N = sizeof(pins) / sizeof(pins[0]);

void setup() {
  Serial.begin(115200);
  delay(300);
  for (int i = 0; i < N; i++) pinMode(pins[i], OUTPUT);
  Serial.println();
  Serial.println(F("=== LED finder: watch for which step makes the LED blink ==="));
}

void loop() {
  for (int i = 0; i < N; i++) {
    int p = pins[i];
    Serial.printf(">>> Now blinking GPIO%d  (3 blinks)\n", p);
    for (int b = 0; b < 3; b++) {           // 3 quick blinks per pin
      digitalWrite(p, HIGH); delay(200);
      digitalWrite(p, LOW);  delay(200);
    }
    delay(600);                             // pause between pins
  }
  Serial.println(F("--- sweep complete, repeating ---"));
}
