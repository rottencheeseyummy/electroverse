// PIR on IO14 (supply 5 V from VIN), buzzer on IO25. Alarm state by MQTT.
#include <WiFi.h>
#include <PubSubClient.h>

const int pirPin = 14;
const int buzzerPin = 25;
WiFiClient net;
PubSubClient mqtt(net);
bool alarm = false;

void setup() {
  Serial.begin(115200);
  pinMode(pirPin, INPUT);
  pinMode(buzzerPin, OUTPUT);
  WiFi.begin("ELECTRO-LAB", "electro2026");
  while (WiFi.status() != WL_CONNECTED) delay(250);
  mqtt.setServer("broker.local", 1883);
}

void loop() {
  if (!mqtt.connected() && !mqtt.connect("esp32-alarm")) {
    delay(1000);
    return;
  }
  mqtt.loop();
  bool motion = digitalRead(pirPin) == HIGH;
  if (motion != alarm) {
    alarm = motion;
    mqtt.publish("security/motion", alarm ? "ALARM" : "CLEAR");
    Serial.println(alarm ? "ALARM" : "CLEAR");
  }
  digitalWrite(buzzerPin, alarm ? HIGH : LOW);
  delay(50);
}
