// esp32_servopark.ino
// Stops the sweep: parks the servo at 90 deg (center) and holds it there.
// Flash this over the sweep sketch to make the servo stop moving.

#include <ESP32Servo.h>

const int SERVO_PIN = 4;

Servo servo;

void setup() {
  Serial.begin(115200);
  delay(300);
  servo.setPeriodHertz(50);
  servo.attach(SERVO_PIN, 500, 2400);
  servo.write(90);                 // center and hold
  Serial.println(F("Servo parked at 90 deg (holding)."));
}

void loop() {
  // nothing — the servo just holds position
}
