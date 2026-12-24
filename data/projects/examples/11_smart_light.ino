// ESP32 switches a relay module (active LOW) on IO26 by MQTT commands.
// Send ON or OFF to home/lamp/set from the IoT Dashboard.
#include <WiFi.h>
#include <PubSubClient.h>

const int relayPin = 26;
WiFiClient net;
PubSubClient mqtt(net);
bool lampOn = false;

void setLamp(bool on) {
  lampOn = on;
  digitalWrite(relayPin, on ? LOW : HIGH);
  mqtt.publish("home/lamp/state", on ? "ON" : "OFF", true);
}

void onMessage(char* topic, byte* payload, unsigned int length) {
  String text = "";
  for (int i = 0; i < length; i++) text += (char)payload[i];
  Serial.print("Command: ");
  Serial.println(text);
  if (text == "ON") setLamp(true);
  if (text == "OFF") setLamp(false);
}

void setup() {
  Serial.begin(115200);
  digitalWrite(relayPin, HIGH);       // relay off before the pin becomes an output
  pinMode(relayPin, OUTPUT);
  WiFi.begin("ELECTRO-LAB", "electro2026");
  while (WiFi.status() != WL_CONNECTED) delay(250);
  Serial.println(WiFi.localIP());
  mqtt.setServer("broker.local", 1883);
  mqtt.setCallback(onMessage);
}

void loop() {
  if (!mqtt.connected()) {
    if (mqtt.connect("esp32-lamp")) {
      mqtt.subscribe("home/lamp/set");
      setLamp(lampOn);
    } else {
      delay(1000);
      return;
    }
  }
  mqtt.loop();
  delay(10);
}
