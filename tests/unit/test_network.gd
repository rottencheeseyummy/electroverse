extends TestCase
## Router, DHCP, MQTT-style broker and the error paths.


func _net() -> NetworkSim:
	return NetworkSim.new()


func _adv(n: NetworkSim, sec: float) -> void:
	for k in roundi(sec / 0.02):
		n.tick(0.02)


func _online(n: NetworkSim, id: String) -> NetworkSim.NetDevice:
	var d := n.register_device(id, id)
	n.set_device_power(d, true)
	n.wifi_begin(d, "ELECTRO-LAB", "electro2026")
	_adv(n, 4.0)
	return d


func test_wifi_join_and_dhcp() -> void:
	var n := _net()
	var a := _online(n, "a")
	var b := _online(n, "b")
	check(a.is_online() and b.is_online(), "both online (%s %s)" % [a.reason, b.reason])
	check(a.ip.begins_with("192.168.10.") and a.ip != b.ip, "unique addresses %s %s" % [a.ip, b.ip])
	check(n.ping(a, b.ip) >= 0.0, "ping reaches the other device")
	check(n.ping(a, "192.168.10.250") < 0.0, "unknown address times out")


func test_wifi_errors() -> void:
	var n := _net()
	var d := n.register_device("x", "x")
	n.set_device_power(d, true)
	n.wifi_begin(d, "ELECTRO-LAB", "wrong")
	_adv(n, 12.0)
	equal(d.arduino_status(), 4, "wrong password")
	n.wifi_begin(d, "NoSuchNet", "abc")
	_adv(n, 12.0)
	equal(d.arduino_status(), 1, "SSID not found")


func test_topic_matching() -> void:
	for t in [["home/+/temp", "home/living/temp", true], ["home/+/temp", "home/a/b/temp", false], ["home/#", "home/a/b", true], ["#", "x/y", true], ["home/temp", "home/Temp", false], ["a/+", "a", false], ["a/#", "a", true]]:
		equal(NetworkSim.topic_matches(t[0], t[1]), t[2], "%s ~ %s" % [t[0], t[1]])
	check(NetworkSim.topic_error("home/+/x") != "", "wildcards are invalid when publishing")
	check(NetworkSim.topic_error("") != "", "empty topic")
	check(NetworkSim.topic_error("home/#/x", true) != "", "# only at the end")
	equal(NetworkSim.topic_error("home/livingroom/temperature"), "", "valid topic")


func test_publish_subscribe() -> void:
	var n := _net()
	var a := _online(n, "a")
	var b := _online(n, "b")
	var sa: NetworkSim.MqttSession = n.mqtt_connect(a, "sensor", "192.168.10.10").session
	var sb: NetworkSim.MqttSession = n.mqtt_connect(b, "dash", "broker.local").session
	equal(n.subscribe(sb, "home/+/temperature"), "", "subscribe")
	_adv(n, 0.2)
	equal(n.publish(sa, "home/livingroom/temperature", "28.5"), "", "publish")
	equal(sb.inbox.size(), 0, "not delivered instantly")
	n.publish(sa, "home/livingroom/humidity", "40")
	_adv(n, 0.5)
	equal(sb.inbox.size(), 1, "only the matching topic")
	equal(sb.inbox[0].payload if sb.inbox.size() else "", "28.5", "payload")
	check(n.publish(sa, "bad/#", "1") != "", "invalid topic is refused")


func test_retained_and_last_will() -> void:
	var n := _net()
	var a := _online(n, "a")
	var b := _online(n, "b")
	var sa: NetworkSim.MqttSession = n.mqtt_connect(a, "dev", "broker.local", 1883, "", "", {"topic": "dev/status", "payload": "offline", "retain": true}).session
	n.publish(sa, "dev/status", "online", true)
	_adv(n, 0.3)
	var sb: NetworkSim.MqttSession = n.mqtt_connect(b, "late", "broker.local").session
	n.subscribe(sb, "dev/status")
	_adv(n, 0.3)
	equal(sb.inbox[-1].payload if sb.inbox.size() else "", "online", "retained message for late subscribers")
	n.set_device_power(a, false)
	_adv(n, 60.0)
	equal(sb.inbox[-1].payload, "offline", "last will after a lost device")
	check(not sa.connected, "session closed")


func test_connection_failures() -> void:
	var n := _net()
	var a := _online(n, "a")
	check(n.mqtt_connect(a, "c", "192.168.10.99").session == null, "wrong broker address")
	check(n.mqtt_connect(a, "c", "broker.local", 1884).session == null, "wrong port")
	n.broker.require_auth = true
	var r := n.mqtt_connect(a, "c", "broker.local", 1883, "student", "nope")
	check(r.session == null, "bad credentials refused %s" % [r])
	check(n.mqtt_connect(a, "c", "broker.local", 1883, "student", "electro").session != null, "good credentials accepted")
	var off := n.register_device("z", "z")
	check(n.mqtt_connect(off, "z", "broker.local").session == null, "no Wi-Fi, no MQTT")


func test_router_outage_and_reconnect() -> void:
	var n := _net()
	var a := _online(n, "a")
	var s: NetworkSim.MqttSession = n.mqtt_connect(a, "c", "broker.local").session
	n.set_router_power(n.routers[0], false)
	_adv(n, 1.0)
	check(not a.is_online(), "device offline")
	check(n.publish(s, "a/b", "1") != "", "publish fails while offline")
	n.set_router_power(n.routers[0], true)
	_adv(n, 15.0)
	if not a.is_online():
		n.wifi_begin(a, "ELECTRO-LAB", "electro2026")
		_adv(n, 5.0)
	check(a.is_online(), "reconnected")
	check(n.mqtt_connect(a, "c", "broker.local").session != null, "MQTT reconnect")
