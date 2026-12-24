// Room node: DHT22 on IO4, publishes lab/room/temperature every 2 s
#include <WiFi.h>
#include <PubSubClient.h>
#include <DHT.h>

const char* ssid = "ELECTRO-LAB";
const char* password = "electro2026";
const char* topic = "lab/room/temperature";
WiFiClient net;
PubSubClient mqtt(net);
DHT dht(4, DHT22);

void setup() {
  Serial.begin(115200);
  dht.begin();
  WiFi.begin(ssid, password);
  Serial.print("Connecting to ");
  Serial.println(ssid);
}

void loop() {
  if (WiFi.status() != WL_CONNECTED) {
    Serial.print("Wi-Fi status ");
    Serial.println(WiFi.status());
    delay(1000);
    return;
  }
  if (!mqtt.connected()) {
    mqtt.setServer("broker.local", 1883);
    if (!mqtt.connect("room-node")) {
      Serial.print("MQTT error ");
      Serial.println(mqtt.state());
      delay(1000);
      return;
    }
    Serial.println("MQTT connected");
  }
  mqtt.loop();
  float t = dht.readTemperature();
  if (isnan(t)) {
    Serial.println("Sensor error");
  } else {
    bool ok = mqtt.publish(topic, String(t, 1).c_str());
    Serial.print(ok ? "sent " : "publish failed ");
    Serial.println(t, 1);
  }
  delay(2000);
}
