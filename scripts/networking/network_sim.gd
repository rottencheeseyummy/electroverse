class_name NetworkSim
extends RefCounted
## Local network: Wi-Fi routers with DHCP, addressed devices and an MQTT-style
## broker. Messages travel as queued packets with latency and are routed by
## topic filters. Nothing is delivered to a device that is not really online.

signal device_changed(dev: NetDevice)
signal message_routed(topic: String, payload: String, from: String)
signal log_added(entry: Dictionary)

enum Link { OFF, CONNECTING, ONLINE, FAILED }


class NetDevice:
	extends RefCounted
	var id := ""
	var name := ""
	var kind := "board"            ## board | pc | broker | phone
	var mac := ""
	var ip := ""
	var ssid := ""
	var state := Link.OFF
	var reason := ""
	var powered := true
	var wired := false
	var rssi := -48
	var want_ssid := ""
	var want_pass := ""
	var timer := 0.0
	var in_range: Array = []

	func is_online() -> bool:
		return state == Link.ONLINE and powered

	## WiFi.status() codes of the Arduino core.
	func arduino_status() -> int:
		match state:
			Link.ONLINE: return 3
			Link.FAILED:
				if reason == "no_ssid":
					return 1
				if reason == "auth":
					return 4
				return 5 if reason == "lost" else 6
			Link.CONNECTING: return 6
		return 6


class WifiRouter:
	extends RefCounted
	var id := ""
	var ssid := "ELECTRO-LAB"
	var password := "electro2026"
	var subnet := "192.168.10"
	var powered := true
	var leases := {}               ## mac -> host number
	var max_clients := 32
	var latency := 0.004

	func gateway() -> String:
		return subnet + ".1"


class MqttSession:
	extends RefCounted
	var client_id := ""
	var device: NetDevice
	var connected := false
	var subs := {}                 ## filter -> true
	var inbox: Array[Dictionary] = []
	var will := {}
	var last_seen := 0.0
	var sent := 0
	var received := 0
	var handler: Callable          ## host-side clients receive messages here

	func touch(t: float) -> void:
		last_seen = t


class MqttBroker:
	extends RefCounted
	var device: NetDevice
	var port := 1883
	var running := true
	var require_auth := false
	var users := {"student": "electro"}
	var sessions := {}             ## client id -> MqttSession
	var retained := {}             ## topic -> payload
	var routed := 0

const RETRY := 3.0                    ## s between attempts after a lost Wi-Fi link
const KEEPALIVE := 25.0

var routers: Array[WifiRouter] = []
var devices := {}                  ## id -> NetDevice
var broker := MqttBroker.new()
var time := 0.0
var packets: Array[Dictionary] = []
var logs: Array[Dictionary] = []
var _mac_seq := 0x10


func _init() -> void:
	var r := WifiRouter.new()
	r.id = "router1"
	routers.append(r)
	broker.device = register_device("broker", "mqtt-broker", "broker")
	attach_wired(broker.device, 10)


# --- devices and links ------------------------------------------------------

func register_device(id: String, nm: String, kind := "board") -> NetDevice:
	if devices.has(id):
		return devices[id]
	var d := NetDevice.new()
	d.id = id
	d.name = nm
	d.kind = kind
	d.mac = "24:6F:28:%02X:%02X:%02X" % [(hash(id) >> 8) & 0xFF, hash(id) & 0xFF, _mac_seq & 0xFF]
	_mac_seq += 1
	devices[id] = d
	return d


func unregister_device(id: String) -> void:
	if devices.has(id):
		_drop(devices[id], "removed")
		devices.erase(id)


func attach_wired(d: NetDevice, host_num: int) -> void:
	d.wired = true
	d.ssid = routers[0].ssid
	d.ip = "%s.%d" % [routers[0].subnet, host_num]
	d.state = Link.ONLINE
	routers[0].leases[d.mac] = host_num


func router_by_ssid(ssid: String) -> WifiRouter:
	for r in routers:
		if r.ssid == ssid:
			return r
	return null


func _router_of(d: NetDevice) -> WifiRouter:
	return router_by_ssid(d.ssid) if d else null


func gateway_of(d: NetDevice) -> String:
	var r := _router_of(d)
	return r.gateway() if r else "0.0.0.0"


## SSIDs a station can see (empty in_range list = everything in the building).
func scan(in_range: Array = []) -> Array[WifiRouter]:
	var out: Array[WifiRouter] = []
	for r in routers:
		if r.powered and (in_range.is_empty() or in_range.has(r.ssid)):
			out.append(r)
	return out


func wifi_begin(d: NetDevice, ssid: String, password: String, in_range: Array = []) -> void:
	if d.state == Link.ONLINE and d.ssid == ssid and _router_of(d) and _router_of(d).powered:
		return
	_drop(d, "reconnect")
	d.want_ssid = ssid
	d.want_pass = password
	d.in_range = in_range
	d.state = Link.CONNECTING
	d.reason = ""
	d.timer = 1.1
	add_log("wifi", "%s: association with '%s' started" % [d.name, ssid])
	device_changed.emit(d)


func wifi_disconnect(d: NetDevice) -> void:
	_drop(d, "")
	d.state = Link.OFF
	device_changed.emit(d)


func set_device_power(d: NetDevice, on: bool) -> void:
	if d.powered == on:
		return
	d.powered = on
	if not on:
		_drop(d, "power")
		d.state = Link.OFF
	device_changed.emit(d)


func _drop(d: NetDevice, why: String) -> void:
	if d.wired:
		return
	if d.state == Link.ONLINE:
		add_log("wifi", "%s left the network%s" % [d.name, " (%s)" % why if why != "" else ""])
	d.state = Link.FAILED if why == "lost" else Link.OFF
	d.reason = why
	d.timer = RETRY
	d.ip = ""


func _associate(d: NetDevice) -> void:
	var r := router_by_ssid(d.want_ssid)
	if r == null or not r.powered or not (d.in_range.is_empty() or d.in_range.has(r.ssid)):
		d.state = Link.FAILED
		d.reason = "no_ssid"
		add_log("wifi", "%s: network '%s' not found" % [d.name, d.want_ssid], 1)
	elif r.password != "" and r.password != d.want_pass:
		d.state = Link.FAILED
		d.reason = "auth"
		add_log("wifi", "%s: wrong password for '%s'" % [d.name, d.want_ssid], 1)
	else:
		var num := _lease(r, d)
		if num < 0:
			d.state = Link.FAILED
			d.reason = "full"
			add_log("dhcp", "%s: address pool of '%s' is exhausted" % [d.name, r.ssid], 1)
		else:
			d.ssid = r.ssid
			d.ip = "%s.%d" % [r.subnet, num]
			d.state = Link.ONLINE
			add_log("dhcp", "%s received %s from '%s'" % [d.name, d.ip, r.ssid])
	device_changed.emit(d)


func _lease(r: WifiRouter, d: NetDevice) -> int:
	if r.leases.has(d.mac):
		return r.leases[d.mac]
	var used: Array = r.leases.values()
	for n in range(100, 100 + r.max_clients):
		if not used.has(n):
			r.leases[d.mac] = n
			return n
	return -1


func set_router_power(r: WifiRouter, on: bool) -> void:
	if r.powered == on:
		return
	r.powered = on
	add_log("router", "Router '%s' switched %s" % [r.ssid, "on" if on else "off"], 0 if on else 1)
	for d: NetDevice in devices.values():
		if d.ssid != r.ssid:
			continue
		if d.wired:
			d.state = Link.ONLINE if on else Link.FAILED
		elif not on and d.state == Link.ONLINE:
			_drop(d, "lost")
		device_changed.emit(d)


## Changing SSID or password disconnects every wireless client.
func configure_router(r: WifiRouter, ssid: String, password: String) -> String:
	if ssid.strip_edges() == "" or ssid.length() > 32:
		return "The SSID must have 1 to 32 characters"
	if password != "" and password.length() < 8:
		return "A WPA2 password needs at least 8 characters"
	for d: NetDevice in devices.values():
		if d.ssid == r.ssid:
			if d.wired:
				d.ssid = ssid
			else:
				_drop(d, "lost")
	r.ssid = ssid
	r.password = password
	add_log("router", "Wi-Fi configuration changed, SSID is now '%s'" % ssid)
	return ""


func device_by_ip(ip: String) -> NetDevice:
	for d: NetDevice in devices.values():
		if d.ip == ip and d.is_online():
			return d
	return null


func resolve(host: String) -> String:
	if host in ["broker.local", "mqtt.local", "mqtt-broker"]:
		return broker.device.ip
	return host


## Round trip in ms, or -1 when the target is unreachable.
func ping(from: NetDevice, target: String) -> float:
	var ip := resolve(target)
	if not from.is_online() or not same_subnet(from.ip, ip):
		return -1.0
	var r := _router_of(from)
	if ip == gateway_of(from):
		return r.latency * 1000.0
	var d := device_by_ip(ip)
	if d == null:
		return -1.0
	return (r.latency * 2.0 + (0.0 if d.wired else 0.003)) * 1000.0


static func same_subnet(a: String, b: String) -> bool:
	return a.get_slice_count(".") == 4 and b.get_slice_count(".") == 4 and a.substr(0, a.rfind(".")) == b.substr(0, b.rfind("."))


# --- MQTT -------------------------------------------------------------------

static func mqtt_state_text(code: int) -> String:
	match code:
		0: return "connected"
		-1: return "disconnected"
		-2: return "network connection failed"
		-3: return "connection lost"
		-4: return "connection timeout"
		2: return "client id rejected"
		4: return "bad user name or password"
		5: return "not authorised"
	return "code %d" % code


## Validates a topic name ("" = valid). Wildcards are only legal in filters.
static func topic_error(topic: String, is_filter := false) -> String:
	if topic == "":
		return "The topic is empty"
	if topic.length() > 128:
		return "The topic is longer than 128 characters"
	var parts := topic.split("/")
	for k in parts.size():
		var p := parts[k]
		if not is_filter and (p.contains("+") or p.contains("#")):
			return "Wildcards are not allowed when publishing ('%s')" % topic
		if is_filter:
			if p.contains("#") and (p != "#" or k != parts.size() - 1):
				return "'#' must be the last level of the filter"
			if p.contains("+") and p != "+":
				return "'+' must occupy a whole level"
	return ""


static func topic_matches(filter: String, topic: String) -> bool:
	var f := filter.split("/")
	var t := topic.split("/")
	for k in f.size():
		if f[k] == "#":
			return true
		if k >= t.size():
			return false
		if f[k] != "+" and f[k] != t[k]:
			return false
	return f.size() == t.size()


## Returns {code, session, time}. time is how long the client is blocked.
func mqtt_connect(d: NetDevice, client_id: String, host: String, port := 1883, user := "", password := "", will := {}) -> Dictionary:
	var ip := resolve(host)
	if not d.is_online():
		add_log("mqtt", "%s: cannot reach the broker without a network" % d.name, 1)
		return {"code": -2, "session": null, "time": 0.05}
	if not same_subnet(d.ip, ip) or not broker.running or broker.device.ip != ip or not broker.device.is_online():
		add_log("mqtt", "%s: connection to %s:%d timed out" % [d.name, host, port], 1)
		return {"code": -4, "session": null, "time": 3.0}
	if port != broker.port:
		add_log("mqtt", "%s: %s:%d refused the connection" % [d.name, host, port], 1)
		return {"code": -2, "session": null, "time": 0.2}
	if client_id == "":
		return {"code": 2, "session": null, "time": 0.05}
	if broker.require_auth and (not broker.users.has(user) or broker.users[user] != password):
		add_log("mqtt", "%s: broker rejected the credentials of '%s'" % [d.name, user], 1)
		return {"code": 4 if user != "" else 5, "session": null, "time": 0.05}
	if will.has("topic") and topic_error(will.topic) != "":
		return {"code": 2, "session": null, "time": 0.05}
	if broker.sessions.has(client_id):
		var old: MqttSession = broker.sessions[client_id]
		old.connected = false
		add_log("mqtt", "Client id '%s' was taken over by a new connection" % client_id, 1)
	var s := MqttSession.new()
	s.client_id = client_id
	s.device = d
	s.connected = true
	s.will = will
	s.last_seen = time
	broker.sessions[client_id] = s
	add_log("mqtt", "Client '%s' connected from %s" % [client_id, d.ip])
	return {"code": 0, "session": s, "time": 0.03}


func mqtt_disconnect(s: MqttSession) -> void:
	if not s.connected:
		return
	s.connected = false
	broker.sessions.erase(s.client_id)
	add_log("mqtt", "Client '%s' disconnected" % s.client_id)


## Ungraceful loss: the broker publishes the last will.
func _lost(s: MqttSession, why: String) -> void:
	s.connected = false
	broker.sessions.erase(s.client_id)
	add_log("mqtt", "Client '%s' lost (%s)" % [s.client_id, why], 1)
	if s.will.has("topic"):
		_route(s.will.topic, s.will.payload, s.client_id, s.will.get("retain", false))


## Returns "" or the reason why the message was refused.
func publish(s: MqttSession, topic: String, payload: String, retain := false) -> String:
	var e := topic_error(topic)
	if e != "":
		add_log("mqtt", "%s: %s" % [s.client_id, e], 1)
		return e
	if payload.length() > 1024:
		add_log("mqtt", "%s: payload of %d bytes is too large" % [s.client_id, payload.length()], 1)
		return "The payload is larger than 1024 bytes"
	if not s.connected or not s.device.is_online():
		return "The client is not connected"
	s.sent += 1
	s.last_seen = time
	packets.append({"at": time + _latency(s.device), "kind": "pub", "topic": topic, "payload": payload, "from": s.client_id, "retain": retain})
	return ""


func subscribe(s: MqttSession, filter: String) -> String:
	var e := topic_error(filter, true)
	if e != "":
		add_log("mqtt", "%s: %s" % [s.client_id, e], 1)
		return e
	if not s.connected:
		return "The client is not connected"
	s.subs[filter] = true
	s.last_seen = time
	add_log("mqtt", "%s subscribed to '%s'" % [s.client_id, filter])
	for t: String in broker.retained:
		if topic_matches(filter, t):
			packets.append({"at": time + _latency(s.device), "kind": "dlv", "topic": t, "payload": broker.retained[t], "from": "retained", "to": s})
	return ""


func unsubscribe(s: MqttSession, filter: String) -> void:
	s.subs.erase(filter)


func _latency(d: NetDevice) -> float:
	return 0.002 if d.wired else 0.006 + clampf(-(d.rssi + 40) * 0.0004, 0.0, 0.03)


func _route(topic: String, payload: String, from: String, retain: bool) -> void:
	broker.routed += 1
	if retain:
		if payload == "":
			broker.retained.erase(topic)
		else:
			broker.retained[topic] = payload
	add_log("pub", "%s  =  %s   (%s)" % [topic, payload, from])
	message_routed.emit(topic, payload, from)
	for s: MqttSession in broker.sessions.values():
		for f: String in s.subs:
			if topic_matches(f, topic):
				packets.append({"at": time + _latency(s.device), "kind": "dlv", "topic": topic, "payload": payload, "from": from, "to": s})
				break


func tick(dt: float) -> void:
	time += dt
	for d: NetDevice in devices.values():
		if d.state == Link.CONNECTING:
			d.timer -= dt
			if d.timer <= 0.0:
				_associate(d)
		elif d.reason == "lost" and d.powered and not d.wired and d.want_ssid != "":
			# like the real ESP32, a station that lost its network keeps trying
			d.timer -= dt
			if d.timer <= 0.0:
				d.timer = RETRY
				var r := router_by_ssid(d.want_ssid)
				if r and r.powered and (d.in_range.is_empty() or d.in_range.has(r.ssid)):
					add_log("wifi", "%s: reconnecting to '%s'" % [d.name, d.want_ssid])
					d.reason = ""
					_associate(d)
	for s: MqttSession in broker.sessions.values().duplicate():
		if not s.device.is_online():
			_lost(s, "network down")
		elif not broker.running or not broker.device.is_online():
			_lost(s, "broker offline")
		elif not s.handler.is_valid() and time - s.last_seen > KEEPALIVE:
			_lost(s, "keep-alive timeout, loop() is not called")
	var k := 0
	while k < packets.size():
		if packets[k].at > time:
			k += 1
			continue
		var p := packets[k]
		packets.remove_at(k)
		if p.kind == "pub":
			if broker.running and broker.device.is_online():
				_route(p.topic, p.payload, p.from, p.retain)
			else:
				add_log("mqtt", "Message for '%s' was lost: broker offline" % p.topic, 1)
		else:
			var s: MqttSession = p.to
			if s.connected and s.device.is_online():
				s.received += 1
				if s.handler.is_valid():
					s.handler.call(p.topic, p.payload)
				else:
					s.inbox.append({"topic": p.topic, "payload": p.payload})
					if s.inbox.size() > 32:
						s.inbox.pop_front()


func add_log(kind: String, msg: String, sev := 0) -> void:
	var e := {"t": time, "kind": kind, "msg": msg, "sev": sev}
	logs.append(e)
	if logs.size() > 400:
		logs = logs.slice(logs.size() - 300)
	log_added.emit(e)


# --- persistence ------------------------------------------------------------

func to_dict() -> Dictionary:
	var rs := []
	for r in routers:
		rs.append({"id": r.id, "ssid": r.ssid, "password": r.password, "subnet": r.subnet, "powered": r.powered})
	return {"routers": rs, "broker": {"running": broker.running, "require_auth": broker.require_auth, "users": broker.users.duplicate(),
		"retained": broker.retained.duplicate(), "port": broker.port}}


func from_dict(d: Dictionary) -> void:
	var rs: Array = d.get("routers", [])
	for k in mini(rs.size(), routers.size()):
		var r := routers[k]
		configure_router(r, rs[k].get("ssid", r.ssid), rs[k].get("password", r.password))
		set_router_power(r, rs[k].get("powered", true))
	var b: Dictionary = d.get("broker", {})
	broker.running = b.get("running", true)
	broker.require_auth = b.get("require_auth", false)
	broker.users = b.get("users", broker.users)
	broker.retained = b.get("retained", {})
	broker.port = int(b.get("port", 1883))
