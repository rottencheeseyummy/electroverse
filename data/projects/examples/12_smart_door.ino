// ESP32 door lock. RC522: SDA IO5, SCK IO18, MOSI IO23, MISO IO19, RST IO27,
// supply 3V3 (never 5 V). Servo signal IO13, servo supply VIN (5 V).
#include <WiFi.h>
#include <PubSubClient.h>
#include <SPI.h>
#include <MFRC522.h>
#include <ESP32Servo.h>

MFRC522 reader(5, 27);
Servo latch;
WiFiClient net;
PubSubClient mqtt(net);
byte allowed[] = {0xDE, 0xAD, 0xBE, 0xEF};
unsigned long openedAt = 0;
bool isOpen = false;

void logEvent(const char* text) {
  Serial.println(text);
  mqtt.publish("home/door/log", text);
}

void setDoor(bool open) {
  isOpen = open;
  latch.write(open ? 90 : 0);
  mqtt.publish("home/door/state", open ? "OPEN" : "CLOSED", true);
}

bool authorised() {
  for (int i = 0; i < 4; i++) {
    if (reader.uid.uidByte[i] != allowed[i]) return false;
  }
  return true;
}

void setup() {
  Serial.begin(115200);
  SPI.begin();
  reader.PCD_Init();
  latch.attach(13);
  latch.write(0);
  WiFi.begin("ELECTRO-LAB", "electro2026");
  while (WiFi.status() != WL_CONNECTED) delay(250);
  mqtt.setServer("broker.local", 1883);
}

void loop() {
  if (!mqtt.connected()) {
    if (mqtt.connect("esp32-door")) setDoor(false);
    else { delay(1000); return; }
  }
  mqtt.loop();
  if (reader.PICC_IsNewCardPresent() && reader.PICC_ReadCardSerial()) {
    if (authorised()) {
      if (!isOpen) { logEvent("Access granted"); setDoor(true); }
      openedAt = millis();
    } else {
      logEvent("Access denied");
      delay(500);
    }
  }
  if (isOpen && millis() - openedAt > 3000) {
    setDoor(false);
    logEvent("Door closed");
  }
  delay(50);
}
