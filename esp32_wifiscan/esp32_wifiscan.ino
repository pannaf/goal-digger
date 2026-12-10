// esp32_wifiscan.ino
// Quick radio smoke test for the ESP32-WROOM: scans for nearby WiFi
// networks and prints them over serial. No extra hardware needed.

#include <WiFi.h>

void printChipInfo() {
  Serial.println();
  Serial.println(F("=== ESP32-WROOM WiFi scan ==="));
  Serial.printf("Chip model : %s (rev %d)\n", ESP.getChipModel(), ESP.getChipRevision());
  Serial.printf("SDK version: %s\n", ESP.getSdkVersion());
  // Note: call this only AFTER WiFi.mode(WIFI_STA), or the MAC reads as zeros.
  Serial.printf("WiFi MAC   : %s\n", WiFi.macAddress().c_str());
}

const char* encStr(wifi_auth_mode_t e) {
  switch (e) {
    case WIFI_AUTH_OPEN:            return "open";
    case WIFI_AUTH_WEP:             return "WEP";
    case WIFI_AUTH_WPA_PSK:         return "WPA";
    case WIFI_AUTH_WPA2_PSK:        return "WPA2";
    case WIFI_AUTH_WPA_WPA2_PSK:    return "WPA/2";
    case WIFI_AUTH_WPA2_ENTERPRISE: return "WPA2-ent";
    case WIFI_AUTH_WPA3_PSK:        return "WPA3";
    case WIFI_AUTH_WPA2_WPA3_PSK:   return "WPA2/3";
    default:                        return "?";
  }
}

void setup() {
  Serial.begin(115200);
  delay(300);

  WiFi.mode(WIFI_STA);     // station mode, not connecting to anything
  WiFi.disconnect();
  delay(100);

  printChipInfo();         // after WiFi init so the MAC reads correctly
}

void loop() {
  Serial.println(F("\nScanning..."));
  int n = WiFi.scanNetworks();   // blocking scan

  if (n <= 0) {
    Serial.println(F("No networks found (radio still works — just nothing in range)."));
  } else {
    Serial.printf("Found %d network(s):\n", n);
    Serial.println(F("  #  RSSI  Ch  Enc       SSID"));
    for (int i = 0; i < n; i++) {
      Serial.printf("  %2d  %4d  %2d  %-8s  %s\n",
                    i + 1,
                    WiFi.RSSI(i),
                    WiFi.channel(i),
                    encStr(WiFi.encryptionType(i)),
                    WiFi.SSID(i).c_str());
    }
  }
  WiFi.scanDelete();        // free scan results
  delay(8000);              // rescan every 8 s
}
