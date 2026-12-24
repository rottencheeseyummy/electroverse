// Soil sensor on IO34, relay module (active LOW) on IO26 switches the pump.
#include <WiFi.h>
#include <PubSubClient.h>

const int soilPin = 34;
const int relayPin = 26;
const int dryLimit = 35;       // percent: start watering below
const int wetLimit = 55;       // percent: stop watering above
WiFiClient net;
PubSubClient mqtt(net);
bool pumping = false;
unsigned long lastSend = 0;

int soilPercent() {
  int mv = analogRead(soilPin) * 3300L / 4095;
  return constrain(map(mv, 2800, 1200, 0, 100), 0, 100);   // dry 2.8 V, wet 1.2 V
}

void setup() {
  Serial.begin(115200);
  digitalWrite(relayPin, HIGH);
  pinMode(relayPin, OUTPUT);
  WiFi.begin("ELECTRO-LAB", "electro2026");
  while (WiFi.status() != WL_CONNECTED) delay(250);
  mqtt.setServer("broker.local", 1883);
}

void loop() {
  if (!mqtt.connected() && !mqtt.connect("esp32-plant")) {
    delay(1000);
    return;
  }
  mqtt.loop();
  int soil = soilPercent();
  if (soil < dryLimit) pumping = true;
  if (soil > wetLimit) pumping = false;
  digitalWrite(relayPin, pumping ? LOW : HIGH);
  if (millis() - lastSend > 1000) {
    lastSend = millis();
    mqtt.publish("garden/soil", String(soil).c_str());
    mqtt.publish("garden/pump", pumping ? "ON" : "OFF");
    Serial.print("Soil ");
    Serial.println(soil);
  }
  delay(50);
}
