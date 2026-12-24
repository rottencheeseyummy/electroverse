extends TestCase
## The five acceptance scenarios on the logic level. The same steps through
## the 3D world and ELECTRO OS are covered by tests/gameplay.


func test_scenario_a_led_on_breadboard() -> void:
	var s := sim_new()
	var g := s.graph
	g.add_component("breadboard", "BB1")
	g.add_component("bench_psu", "PS1")
	g.add_component("resistor", "R1", {"ohms": 330, "tolerance": 0})
	g.add_component("led", "D1")
	g.add_component("multimeter", "M1")
	equal(g.plug("R1", "BB1", "c10", 0), "", "plug R1 in c10-c14")
	equal(g.plug("D1", "BB1", "d14", 0), "", "plug D1 in d14-d15")
	g.connect_terminals("PS1.+", "BB1.tp1", "red")
	g.connect_terminals("PS1.-", "BB1.tn1", "black")
	g.connect_terminals("BB1.tp5", "BB1.a10", "red")
	g.connect_terminals("BB1.a15", "BB1.tn8", "black")
	var ps := g.get_component("PS1").model
	ps.set_control("volts", 5.0)
	ps.set_control("limit", 0.1)
	run_for(s, 0.2)
	equal(g.get_component("D1").model.visual().brightness, 0.0, "dark while the output is off")
	ps.set_control("output", true)
	run_for(s, 0.3)
	var i: float = g.get_component("D1").model.el.i
	near(i, (5.0 - 1.8) / 330.0, 0.0006, "LED current")
	check(g.get_component("D1").model.visual().brightness > 0.2, "LED lights")
	var m := g.get_component("M1").model
	m.set_control("mode", "V DC")
	g.touch_probe("M1.RED", "R1.1")
	g.touch_probe("M1.COM", "R1.2")
	run_for(s, 0.6)
	near(float(m.visual().text), i * 330.0, 0.02, "meter shows the resistor drop")
	equal(s.worst_severity(), 0, "no faults %s" % [s.faults])


func test_scenario_b_arduino_blink_serial() -> void:
	var s := sim_new()
	var g := s.graph
	g.add_component("breadboard", "BB1")
	g.add_component("arduino_uno", "U1")
	g.add_component("resistor", "R1", {"ohms": 220})
	g.add_component("led", "D1")
	g.plug("R1", "BB1", "c10", 0)
	g.plug("D1", "BB1", "d14", 0)
	g.connect_terminals("U1.13", "BB1.a10")
	g.connect_terminals("BB1.a15", "U1.GND", "black")
	run_for(s, 0.1)
	var m: McuModel = g.get_component("U1").model
	var got: Array[String] = []
	m.serial_output.connect(func(t: String) -> void: got.append(t))
	var r := m.upload("""const int ledPin = 13;
void setup() {
  pinMode(ledPin, OUTPUT);
  Serial.begin(9600);
  Serial.println("System Started");
}
void loop() {
  digitalWrite(ledPin, HIGH);
  Serial.println("ON");
  delay(1000);
  digitalWrite(ledPin, LOW);
  Serial.println("OFF");
  delay(1000);
}
""")
	check(r.ok, "compiles %s" % [r.errors])
	var seen := []
	for k in 8:
		run_for(s, 0.5)
		seen.append(float(g.get_component("D1").model.visual().brightness) > 0.1)
	equal(seen, [true, true, false, false, true, true, false, false], "LED follows the program")
	equal("".join(got).replace("\r", ""), "System Started\nON\nOFF\nON\nOFF\n", "serial output")


const ESP_SRC := """#include <WiFi.h>
#include <PubSubClient.h>
#include <DHT.h>
const char* ssid = "ELECTRO-LAB";
const char* password = "electro2026";
WiFiClient espClient;
PubSubClient client(espClient);
DHT dht(4, DHT22);
unsigned long last = 0;
void callback(char* topic, byte* payload, unsigned int length) {
  String msg = "";
  for (int i = 0; i < length; i++) msg += (char)payload[i];
  digitalWrite(2, msg == "ON" ? HIGH : LOW);
}
void reconnect() {
  while (!client.connected()) {
    if (client.connect("esp32-room")) {
      client.subscribe("home/livingroom/lamp");
    } else {
      Serial.print("MQTT error "); Serial.println(client.state());
      delay(1000);
    }
  }
}
void setup() {
  Serial.begin(115200);
  pinMode(2, OUTPUT);
  dht.begin();
  WiFi.begin(ssid, password);
  while (WiFi.status() != WL_CONNECTED) { delay(250); Serial.print("."); }
  Serial.println(WiFi.localIP());
  client.setServer("192.168.10.10", 1883);
  client.setCallback(callback);
}
void loop() {
  if (!client.connected()) reconnect();
  client.loop();
  if (millis() - last > 2000) {
    last = millis();
    float t = dht.readTemperature();
    if (isnan(t)) { Serial.println("sensor error"); return; }
    client.publish("home/livingroom/temperature", String(t, 1).c_str());
  }
  delay(10);
}
"""


func test_scenario_c_esp32_mqtt() -> void:
	var s := sim_new()
	s.network = NetworkSim.new()
	wire_up(s, {"U1": ["esp32"], "S1": ["dht22"]}, [["U1.3V3", "S1.VCC"], ["U1.GND", "S1.GND"], ["U1.IO4", "S1.DATA"]])
	s.env.set_value("temperature", 28.5)
	run_for(s, 0.1)
	var pc: NetworkSim.NetDevice = s.network.register_device("pc", "Workstation", "pc")
	s.network.attach_wired(pc, 20)
	var dash: NetworkSim.MqttSession = s.network.mqtt_connect(pc, "dashboard", "broker.local").session
	var got: Array[float] = []
	dash.handler = func(topic: String, payload: String) -> void:
		if topic == "home/livingroom/temperature":
			got.append(float(payload))
	s.network.subscribe(dash, "home/#")
	var m: McuModel = s.graph.get_component("U1").model
	var r := m.upload(ESP_SRC)
	check(r.ok, "compiles %s" % [r.errors])
	run_for(s, 16.0, 1.0 / 30.0)
	check(got.size() >= 3, "messages arrived: %d (serial: %s)" % [got.size(), m.serial_text.right(200)])
	if got.size() > 0:
		near(got[-1], 28.5, 1.0, "temperature value")
	s.env.set_value("temperature", 35.0)
	run_for(s, 25.0, 1.0 / 30.0)
	near(got[-1] if got.size() else 0.0, 35.0, 1.0, "follows the room temperature")
	s.network.publish(dash, "home/livingroom/lamp", "ON")
	run_for(s, 0.5)
	check(m.output_level(2), "command from the dashboard switches GPIO 2")
	s.network.set_router_power(s.network.routers[0], false)
	var n := got.size()
	run_for(s, 5.0, 1.0 / 30.0)
	equal(got.size(), n, "nothing arrives while the router is off")


func test_scenario_c_micropython() -> void:
	var s := sim_new()
	s.network = NetworkSim.new()
	wire_up(s, {"U1": ["esp32"], "S1": ["dht22"]}, [["U1.3V3", "S1.VCC"], ["U1.GND", "S1.GND"], ["U1.IO4", "S1.DATA"]])
	run_for(s, 0.1)
	var pc: NetworkSim.NetDevice = s.network.register_device("pc", "Workstation", "pc")
	s.network.attach_wired(pc, 20)
	var dash: NetworkSim.MqttSession = s.network.mqtt_connect(pc, "dashboard", "broker.local").session
	s.network.subscribe(dash, "lab/#")
	var m: McuModel = s.graph.get_component("U1").model
	var r := m.upload("""import network, time, dht
from machine import Pin
from umqtt.simple import MQTTClient
wlan = network.WLAN(network.STA_IF)
wlan.active(True)
wlan.connect('ELECTRO-LAB', 'electro2026')
while not wlan.isconnected():
    time.sleep_ms(200)
print('IP', wlan.ifconfig()[0])
sensor = dht.DHT22(Pin(4))
c = MQTTClient('esp-py', '192.168.10.10')
c.connect()
while True:
    time.sleep(2)
    try:
        sensor.measure()
        c.publish('lab/temp', '{:.1f}'.format(sensor.temperature()))
    except OSError as e:
        print('error', e)
""", "main.py")
	check(r.ok, "compiles %s" % [r.errors])
	run_for(s, 14.0, 1.0 / 30.0)
	check(dash.inbox.size() >= 3, "MicroPython publishes (%d) %s" % [dash.inbox.size(), m.serial_text.right(300)])


func test_scenario_e_save_restore() -> void:
	var s := sim_new()
	s.network = NetworkSim.new()
	wire_up(s, {"BB1": ["breadboard"], "U1": ["esp32"], "S1": ["dht22"], "R1": ["resistor", {"ohms": 470}], "D1": ["led", {"color": "blue"}]},
		[["U1.3V3", "S1.VCC"], ["U1.GND", "S1.GND"], ["U1.IO4", "S1.DATA"], ["U1.IO2", "BB1.a10"], ["BB1.a15", "U1.GND"]])
	s.graph.plug("R1", "BB1", "c10", 0)
	s.graph.plug("D1", "BB1", "d14", 0)
	run_for(s, 0.1)
	var m: McuModel = s.graph.get_component("U1").model
	m.upload(ESP_SRC)
	run_for(s, 5.0, 1.0 / 30.0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify({"sim": s.to_dict(), "net": s.network.to_dict()}))
	var t := sim_new()
	t.network = NetworkSim.new()
	t.network.from_dict(saved.net)
	equal(t.from_dict(saved.sim).size(), 0, "loads without problems")
	run_for(t, 14.0, 1.0 / 30.0)
	var m2: McuModel = t.graph.get_component("U1").model
	equal(m2.inst.state.source, ESP_SRC, "source code restored")
	check(m2.net_dev != null and m2.net_dev.is_online(), "program runs and is online again: %s" % m2.serial_text.right(120))
	equal(t.graph.get_component("D1").params.color, "blue", "parameters restored")
	check(t.graph.same_net("R1.2", "D1.A"), "breadboard connections restored")
	equal(t.graph.wires().size(), s.graph.wires().size(), "all wires restored")
