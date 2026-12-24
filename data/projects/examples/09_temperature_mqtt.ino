// ESP32 + DHT22 on IO4: publishes the room temperature by MQTT.
#include <WiFi.h>
#include <PubSubClient.h>
#include <DHT.h>

const char* ssid = "ELECTRO-LAB";
const char* password = "electro2026";
const char* broker = "192.168.10.10";

WiFiClient net;
PubSubClient mqtt(net);
DHT dht(4, DHT22);
unsigned long lastSend = 0;

void setup() {
  Serial.begin(115200);
  dht.begin();
  WiFi.begin(ssid, password);
  while (WiFi.status() != WL_CONNECTED) {
    delay(500);
    Serial.print(".");
  }
  Serial.println();
  Serial.print("IP address: ");
  Serial.println(WiFi.localIP());
  mqtt.setServer(broker, 1883);
}

void loop() {
  if (!mqtt.connected()) {
    if (!mqtt.connect("esp32-room")) {
      Serial.print("MQTT error ");
      Serial.println(mqtt.state());
      delay(2000);
      return;
    }
  }
  mqtt.loop();
  if (millis() - lastSend >= 2000) {
    lastSend = millis();
    float t = dht.readTemperature();
    if (isnan(t)) {
      Serial.println("Sensor error");
      return;
    }
    mqtt.publish("home/livingroom/temperature", String(t, 1).c_str());
    Serial.print("Temperature: ");
    Serial.println(t, 1);
  }
  delay(20);
}
