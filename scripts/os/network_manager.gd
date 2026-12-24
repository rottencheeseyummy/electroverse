class_name NetworkManager
extends OsApp
## Router and broker administration, station list, traffic log and ping.

var _tabs := TabContainer.new()
var _clients := Tree.new()
var _log := RichTextLabel.new()
var _ssid := LineEdit.new()
var _pass := LineEdit.new()
var _router_on := CheckButton.new()
var _broker_on := CheckButton.new()
var _auth := CheckButton.new()
var _sessions := UiKit.para("", 13, UiKit.TEXT)
var _ping := LineEdit.new()
var _ping_out := UiKit.para("", 13, UiKit.TEXT)
var _only := OptionButton.new()
var _t := 1.0
var _shown := -1


func app_id() -> String:
	return "network"


func start_size() -> Vector2:
	return Vector2(900, 580)


func build() -> void:
	UiKit.expand(_tabs, true, true)
	add_child(_tabs)
	var net := Game.network
	# stations
	_clients.columns = 5
	_clients.hide_root = true
	_clients.column_titles_visible = true
	for k in 5:
		_clients.set_column_title(k, ["Station", "IP address", "MAC address", "Link", "State"][k])
		_clients.set_column_title_alignment(k, HORIZONTAL_ALIGNMENT_LEFT)
	UiKit.expand(_clients, true, true)
	_ping.placeholder_text = "Address or name, for example 192.168.10.100 or broker.local"
	UiKit.expand(_ping)
	_ping.text_submitted.connect(func(_x: String) -> void: do_ping())
	_clients.item_selected.connect(func() -> void: _ping.text = _clients.get_selected().get_text(1))
	_page("Stations", UiKit.vbox([_clients, UiKit.hbox([_ping, UiKit.button("Ping", do_ping, "send")]), _ping_out]))
	# router
	var r := net.routers[0]
	_ssid.text = r.ssid
	_pass.text = r.password
	_ssid.custom_minimum_size.x = 260
	_pass.custom_minimum_size.x = 260
	_router_on.text = "Router powered"
	_router_on.button_pressed = r.powered
	_router_on.toggled.connect(func(on: bool) -> void: net.set_router_power(r, on))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 8)
	for row: Array in [["Network name (SSID)", _ssid], ["WPA2 password", _pass], ["Gateway", UiKit.label(r.gateway())], ["DHCP range", UiKit.label("%s.100 to .%d" % [r.subnet, 99 + r.max_clients])]]:
		g.add_child(UiKit.label(row[0], 14, UiKit.MUTED))
		g.add_child(row[1])
	_page("Router", UiKit.vbox([_router_on, g, UiKit.hbox([UiKit.primary(UiKit.button("Apply", apply_router, "check"))]),
		UiKit.para("Changing the name or password disconnects every wireless station. Their programs must use the new data.")], 12))
	# broker
	_broker_on.text = "Broker service running"
	_broker_on.button_pressed = net.broker.running
	_broker_on.toggled.connect(func(on: bool) -> void:
		net.broker.running = on
		net.add_log("mqtt", "Broker service %s" % ("started" if on else "stopped"), 0 if on else 1))
	_auth.text = "Require user name and password"
	_auth.button_pressed = net.broker.require_auth
	_auth.toggled.connect(func(on: bool) -> void: net.broker.require_auth = on)
	var users := PackedStringArray()
	for u: String in net.broker.users:
		users.append("%s / %s" % [u, net.broker.users[u]])
	_page("MQTT broker", UiKit.vbox([_broker_on, _auth, UiKit.para("Address: %s (broker.local), port %d\nAccounts: %s" % [net.broker.device.ip, net.broker.port, ", ".join(users)]),
		UiKit.label("Clients", 14, UiKit.CYAN, "medium"), _sessions], 10))
	# log
	_only.add_item("All messages")
	for k: String in ["wifi", "dhcp", "router", "mqtt", "pub"]:
		_only.add_item(k)
	_only.item_selected.connect(func(_i: int) -> void: _shown = -1)
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.add_theme_font_override("normal_font", UiKit.font("mono"))
	_log.add_theme_font_size_override("normal_font_size", 13)
	UiKit.expand(_log, true, true)
	_page("Log", UiKit.vbox([_only, _log]))


func _page(nm: String, c: Control) -> void:
	var m := MarginContainer.new()
	m.name = nm
	m.add_child(c)
	_tabs.add_child(m)


func apply_router() -> void:
	var e := Game.network.configure_router(Game.network.routers[0], _ssid.text, _pass.text)
	say(e if e != "" else "Router configuration saved", 1 if e != "" else 3)


func do_ping() -> void:
	var t := _ping.text.strip_edges()
	if t == "":
		return
	var ms := Game.network.ping(Game.dashboard.device, t)
	_ping_out.text = "Reply from %s: time %.1f ms" % [Game.network.resolve(t), ms] if ms >= 0.0 else "Request timed out: %s is not reachable from this computer." % t


func _process(dt: float) -> void:
	_t += dt
	if _t < 0.5 or not is_visible_in_tree():
		return
	_t = 0.0
	var net := Game.network
	var keep := _clients.get_selected().get_text(0) if _clients.get_selected() else ""
	_clients.clear()
	var root := _clients.create_item()
	for d: NetworkSim.NetDevice in net.devices.values():
		var i := _clients.create_item(root)
		var vals := [d.name, d.ip if d.ip != "" else "-", d.mac, "cable" if d.wired else "Wi-Fi %d dBm" % d.rssi, ["off", "connecting", "online", "failed: " + d.reason][d.state]]
		for k in 5:
			i.set_text(k, vals[k])
		i.set_custom_color(4, UiKit.GREEN if d.is_online() else (UiKit.RED if d.state == NetworkSim.Link.FAILED else UiKit.MUTED))
		if d.name == keep:
			_clients.set_block_signals(true)
			i.select(0)
			_clients.set_block_signals(false)
	_router_on.set_pressed_no_signal(net.routers[0].powered)
	_broker_on.set_pressed_no_signal(net.broker.running)
	var s := ""
	for x: NetworkSim.MqttSession in net.broker.sessions.values():
		s += "%s  (%s)  sent %d, received %d, subscriptions: %s\n" % [x.client_id, x.device.ip, x.sent, x.received, ", ".join(x.subs.keys()) if not x.subs.is_empty() else "none"]
	_sessions.text = s if s != "" else "No client is connected."
	if _shown != net.logs.size() or net.logs.size() >= 200:
		_shown = net.logs.size()
		_log.clear()
		var f := _only.get_item_text(_only.selected)
		for e in net.logs.slice(-160):
			if _only.selected > 0 and e.kind != f:
				continue
			_log.push_color(UiKit.ORANGE if e.sev > 0 else (UiKit.CYAN if e.kind == "pub" else UiKit.MUTED))
			_log.add_text("%8.2f  %-6s %s\n" % [e.t, e.kind, e.msg])
			_log.pop()
