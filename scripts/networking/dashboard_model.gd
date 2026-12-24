class_name DashboardModel
extends RefCounted
## The IoT Dashboard's data side: a wired PC with its own MQTT session. A
## widget only ever shows payloads that arrived through the broker, and its
## controls only publish messages.

signal changed                       ## widget list or connection
signal message(topic: String, payload: String)
signal alert(text: String)

const TYPES := {"value": "Value", "graph": "Graph", "gauge": "Gauge", "lamp": "State lamp", "switch": "Switch", "slider": "Slider", "button": "Button", "log": "Event log"}
const HISTORY := 600

var network: NetworkSim
var device: NetworkSim.NetDevice
var session: NetworkSim.MqttSession
var widgets: Array[Dictionary] = []
var data := {}                       ## topic -> {payload, t, series: PackedVector2Array}
var host := "broker.local"
var port := 1883
var user := ""
var password := ""
var want_connection := true
var status := "Not connected"
var _retry := 0.0
var _seq := 1


func setup(net: NetworkSim) -> void:
	network = net
	device = net.register_device("pc", "electro-os", "pc")
	net.attach_wired(device, 20)


func is_online() -> bool:
	return session != null and session.connected and device.is_online()


func tick(dt: float) -> void:
	if session and not session.connected:
		session = null
		status = "Connection lost"
		changed.emit()
	if session == null and want_connection:
		_retry -= dt
		if _retry <= 0.0:
			_retry = 3.0
			connect_broker()


func connect_broker() -> bool:
	want_connection = true
	if session and session.connected:
		return true
	var r := network.mqtt_connect(device, "electro-dashboard", host, port, user, password)
	session = r.session
	if session == null:
		status = NetworkSim.mqtt_state_text(int(r.get("code", -2))).capitalize()
	else:
		status = "Connected to %s:%d" % [host, port]
		session.handler = _receive
		for f in filters():
			network.subscribe(session, f)
	changed.emit()
	return session != null


func disconnect_broker() -> void:
	want_connection = false
	if session:
		network.mqtt_disconnect(session)
	session = null
	status = "Disconnected"
	changed.emit()


func filters() -> PackedStringArray:
	var out := PackedStringArray()
	for w in widgets:
		if w.topic != "" and not out.has(w.topic):
			out.append(w.topic)
	return out


func _receive(topic: String, payload: String) -> void:
	var d: Dictionary = data.get_or_add(topic, {"payload": "", "t": 0.0, "series": PackedVector2Array(), "log": []})
	d.payload = payload
	d.t = network.time
	if payload.strip_edges().is_valid_float():
		var s: PackedVector2Array = d.series
		s.append(Vector2(network.time, float(payload)))
		if s.size() > HISTORY:
			s = s.slice(s.size() - HISTORY)
		d.series = s
	d.log.append([network.time, payload, topic])
	if d.log.size() > 60:
		d.log.pop_front()
	for w in widgets:
		if NetworkSim.topic_matches(w.topic, topic):
			_check_alert(w, payload)
	message.emit(topic, payload)


func _check_alert(w: Dictionary, payload: String) -> void:
	if not payload.is_valid_float():
		return
	var v := float(payload)
	var now := ""
	if w.get("above") != null and v > float(w.above):
		now = "%s is %s, above the limit of %s" % [w.title, payload, w.above]
	elif w.get("below") != null and v < float(w.below):
		now = "%s is %s, below the limit of %s" % [w.title, payload, w.below]
	if now != "" and not w.get("alarm", false):
		alert.emit(now)
	w["alarm"] = now != ""


## Last data for a widget; wildcard filters use the most recent match.
func latest(filter: String) -> Dictionary:
	if data.has(filter):
		return data[filter]
	var best := {}
	var log: Array = []
	for t: String in data:
		if NetworkSim.topic_matches(filter, t):
			log.append_array(data[t].log)
			if best.is_empty() or data[t].t > best.t:
				best = data[t].duplicate()
				best["topic"] = t
	if not best.is_empty():                  # one time line over all matching topics
		log.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		best.log = log
	return best


func add_widget(w: Dictionary) -> Dictionary:
	var n := {"id": _seq, "type": "value", "topic": "", "title": "Widget", "unit": "", "min": 0.0, "max": 100.0, "on": "ON", "off": "OFF", "above": null, "below": null}
	n.merge(w, true)
	n.id = _seq
	_seq += 1
	widgets.append(n)
	if session:
		network.subscribe(session, n.topic)
	changed.emit()
	return n


func update_widget(id: int, w: Dictionary) -> void:
	for k in widgets.size():
		if int(widgets[k].id) == id:
			var old: String = widgets[k].topic
			widgets[k].merge(w, true)
			widgets[k].erase("alarm")
			if session and old != widgets[k].topic:
				if not filters().has(old):
					network.unsubscribe(session, old)
				network.subscribe(session, widgets[k].topic)
	changed.emit()


func remove_widget(id: int) -> void:
	widgets = widgets.filter(func(w: Dictionary) -> bool: return int(w.id) != id)
	changed.emit()


## Returns "" or the reason why nothing was sent.
func publish(topic: String, payload: String, retain := false) -> String:
	var e := NetworkSim.topic_error(topic)
	if e != "":
		return e
	if not is_online():
		return "The dashboard is not connected to a broker"
	network.publish(session, topic, payload, retain)
	return ""


func to_dict() -> Dictionary:
	var ws := []
	for w in widgets:
		var c := w.duplicate()
		c.erase("alarm")
		ws.append(c)
	return {"widgets": ws, "host": host, "port": port, "user": user, "password": password, "connect": want_connection}


func from_dict(d: Dictionary) -> void:
	widgets.clear()
	for w: Dictionary in d.get("widgets", []):
		add_widget(w)
	host = d.get("host", host)
	port = int(d.get("port", port))
	user = d.get("user", "")
	password = d.get("password", "")
	want_connection = d.get("connect", true)
