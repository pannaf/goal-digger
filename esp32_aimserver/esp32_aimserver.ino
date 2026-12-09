// esp32_aimserver.ino
// goal-digger: ESP32 as a self-contained WiFi hotspot + HTTP server that
// aims one servo. The phone joins the AP and sends GET /aim?angle=0..180.
//
//   AP SSID : goal-digger
//   AP pass : goaldigger
//   URL     : http://192.168.4.1/aim?angle=90
//   Servo   : signal on GPIO4 (external 5V, common ground)

#include <WiFi.h>
#include <WebServer.h>
#include <DNSServer.h>
#include <ESP32Servo.h>

const char* AP_SSID = "goal-digger";
const char* AP_PASS = "goaldigger";     // must be >= 8 chars
const int   SERVO_PIN = 4;

WebServer server(80);
DNSServer dnsServer;                     // resolves every lookup to us (captive style)
Servo servo;
int currentAngle = 90;

void handleRoot() {
  server.send(200, "text/plain",
    "goal-digger esp32\nGET /aim?angle=0..180\ncurrent=" + String(currentAngle) + "\n");
}

void handleAim() {
  if (!server.hasArg("angle")) {
    server.send(400, "text/plain", "missing ?angle");
    return;
  }
  int a = constrain(server.arg("angle").toInt(), 0, 180);
  servo.write(a);
  currentAngle = a;
  server.send(200, "text/plain", "ok " + String(a));
}

// Answer OS connectivity checks with the "Success" page so the phone believes
// the network has internet and stops the "use cellular / no internet" nagging.
void handleCaptive() {
  server.send(200, "text/html",
    "<HTML><HEAD><TITLE>Success</TITLE></HEAD><BODY>Success</BODY></HTML>");
}

void setup() {
  Serial.begin(115200);
  delay(300);

  servo.setPeriodHertz(50);
  servo.attach(SERVO_PIN, 500, 2400);
  servo.write(currentAngle);

  WiFi.mode(WIFI_AP);
  WiFi.softAP(AP_SSID, AP_PASS);
  IPAddress ip = WiFi.softAPIP();
  Serial.println();
  Serial.printf("AP '%s' (pass '%s') is up.\n", AP_SSID, AP_PASS);
  Serial.printf("Join it on the phone, then: http://%s/aim?angle=90\n", ip.toString().c_str());

  dnsServer.start(53, "*", ip);          // point every DNS query at us

  server.on("/", handleRoot);
  server.on("/aim", handleAim);
  server.onNotFound(handleCaptive);      // connectivity probes land here -> "Success"
  server.begin();
  Serial.println("HTTP + DNS servers started.");
}

void loop() {
  dnsServer.processNextRequest();
  server.handleClient();
}
