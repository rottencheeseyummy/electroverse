// Environmental node: DHT22 IO4, light sensor IO34, gas sensor IO35.
#include <WiFi.h>
#include <PubSubClient.h>
#include <DHT.h>

DHT dht(4, DHT22);
WiFiClient net;
PubSubClient mqtt(net);
char topic[40];
char value[16];

void send(const char* name, float v) {
  snprintf(topic, 40, "station/%s", name);
  dtostrf(v, 1, 1, value);
  mqtt.publish(topic, value);
}

void setup() {
  Serial.begin(115200);
  dht.begin();
  WiFi.begin("ELECTRO-LAB", "electro2026");
  while (WiFi.status() != WL_CONNECTED) delay(250);
  mqtt.setServer("broker.local", 1883);
}

void loop() {
  if (!mqtt.connected() && !mqtt.connect("esp32-station")) {
    delay(1000);
    return;
  }
  mqtt.loop();
  float t = dht.readTemperature();
  if (!isnan(t)) {
    send("temperature", t);
    send("humidity", dht.readHumidity());
  }
  send("light", analogRead(34) * 3.3 / 4095);
  send("gas", analogRead(35) * 3.3 / 4095);
  delay(2000);
}
