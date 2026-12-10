// esp32_smoketest.ino
// Quick "is it alive?" test for an ESP32-WROOM.
// Blinks the onboard LED and prints chip info + a heartbeat over serial.
//
// Flash:  arduino-cli compile --fqbn esp32:esp32:esp32 esp32_smoketest
//         arduino-cli upload  --fqbn esp32:esp32:esp32 -p /dev/cu.usbserial-XXXX esp32_smoketest
// Monitor: arduino-cli monitor -p /dev/cu.usbserial-XXXX -c baudrate=115200
//
// Note: the DevKitC WROOM onboard LED is on GPIO2. Some bare WROOM modules
// have no onboard LED — change LED_PIN if nothing blinks.

static const int LED_PIN   = 2;
static const unsigned long BLINK_MS = 500;

static unsigned long lastToggle = 0;
static bool ledOn = false;
static unsigned long beat = 0;

void setup() {
  Serial.begin(115200);
  delay(300);                 // let the USB-serial settle before first print
  pinMode(LED_PIN, OUTPUT);

  Serial.println();
  Serial.println(F("=== ESP32-WROOM smoke test ==="));
  Serial.printf("Chip model : %s (rev %d)\n", ESP.getChipModel(), ESP.getChipRevision());
  Serial.printf("CPU cores  : %d\n", ESP.getChipCores());
  Serial.printf("CPU freq   : %u MHz\n", ESP.getCpuFreqMHz());
  Serial.printf("Flash size : %u MB\n", ESP.getFlashChipSize() / (1024 * 1024));
  Serial.printf("Free heap  : %u bytes\n", ESP.getFreeHeap());
  Serial.printf("SDK version: %s\n", ESP.getSdkVersion());
  Serial.println(F("Blinking LED on GPIO2. Heartbeat follows:"));
}

void loop() {
  unsigned long now = millis();

  if (now - lastToggle >= BLINK_MS) {
    lastToggle = now;
    ledOn = !ledOn;
    digitalWrite(LED_PIN, ledOn ? HIGH : LOW);

    if (ledOn) {              // print once per full on/off cycle
      Serial.printf("[%lu] heartbeat #%lu  free heap: %u\n",
                    now / 1000, ++beat, ESP.getFreeHeap());
    }
  }
}
