class_name IotDashboard
extends OsApp
## View of [DashboardModel]. Tiles show received payloads and publish commands.

var model: DashboardModel
var _grid := HFlowContainer.new()
var _status := UiKit.label("", 13)
var _connect: Button
var _tiles := {}                     ## widget id -> {root, refresh: Callable}
var _t := 0.0


func app_id() -> String:
	return "dashboard"


func start_size() -> Vector2:
	return Vector2(1000, 640)


func build() -> void:
	model = Game.dashboard
	_connect = UiKit.button("Connect", func() -> void:
		if model.is_online():
			model.disconnect_broker()
		elif not model.connect_broker():
			say("Broker: " + model.status, 2), "wifi")
	add_child(UiKit.hbox([UiKit.primary(UiKit.button("Add widget", func() -> void: edit_widget({}), "plus")), UiKit.button("Publish", _publish_dialog, "send", "Send a single message"),
		UiKit.button("Broker", _broker_dialog, "settings", "Address and account"), UiKit.spacer(), _status, _connect]))
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	UiKit.expand(_grid, true, true)
	add_child(UiKit.expand(UiKit.scroll(_grid), true, true))
	model.changed.connect(_rebuild)
	_rebuild()


func on_close() -> void:
	if model.changed.is_connected(_rebuild):
		model.changed.disconnect(_rebuild)


func _rebuild() -> void:
	_status.text = model.status
	_status.add_theme_color_override("font_color", UiKit.GREEN if model.is_online() else UiKit.ORANGE)
	_connect.text = "Disconnect" if model.is_online() else "Connect"
	UiKit.clear(_grid)
	_tiles.clear()
	if model.widgets.is_empty():
		_grid.add_child(UiKit.para("No widgets yet. Add one and enter the MQTT topic your board publishes, for example home/livingroom/temperature."))
	for w in model.widgets:
		_grid.add_child(_tile(w))
	_refresh()


func _tile(w: Dictionary) -> Control:
	var id := int(w.id)
	var body := VBoxContainer.new()
	var foot := UiKit.label("", 11, UiKit.MUTED)
	foot.clip_text = true
	var edit := UiKit.flat(UiKit.button("", func() -> void: edit_widget(w), "edit", "Edit widget"))
	var head := UiKit.hbox([UiKit.expand(UiKit.label(w.title, 14, UiKit.TEXT, "medium")), edit])
	var width := 230
	var fn := Callable()
	match String(w.type):
		"value", "gauge":
			var v := UiKit.label("-", 32, UiKit.TEXT, "medium")
			body.add_child(v)
			var pb: ProgressBar = null
			if w.type == "gauge":
				pb = ProgressBar.new()
				pb.min_value = w.min
				pb.max_value = w.max
				pb.show_percentage = false
				pb.custom_minimum_size.y = 12
				body.add_child(pb)
			fn = func(d: Dictionary) -> void:
				v.text = ("%s %s" % [d.payload, w.unit]).strip_edges() if not d.is_empty() else "-"
				v.add_theme_color_override("font_color", UiKit.ORANGE if w.get("alarm", false) else UiKit.TEXT)
				if pb and not d.is_empty() and String(d.payload).is_valid_float():
					pb.value = float(d.payload)
		"graph":
			width = 470
			var c := TimeChart.new()
			c.custom_minimum_size.y = 170
			for l: Variant in [w.above, w.below]:
				if l != null:
					c.limits.append(float(l))
			var v := UiKit.label("", 18, UiKit.CYAN, "medium")
			head.add_child(v)
			head.move_child(v, 1)
			body.add_child(c)
			fn = func(d: Dictionary) -> void:
				c.series = d.get("series", PackedVector2Array())
				c.now = Game.network.time
				c.queue_redraw()
				v.text = "%s %s" % [d.payload, w.unit] if not d.is_empty() else ""
		"lamp":
			var dot := Panel.new()
			dot.custom_minimum_size = Vector2(44, 44)
			var t := UiKit.label("no data", 18)
			body.add_child(UiKit.hbox([dot, t], 14))
			fn = func(d: Dictionary) -> void:
				var on: bool = not d.is_empty() and d.payload == w.on
				dot.add_theme_stylebox_override("panel", UiKit.style(UiKit.GREEN if on else Color("2a3446"), 22, UiKit.LINE))
				t.text = d.payload if not d.is_empty() else "no data"
		"switch":
			var b := CheckButton.new()
			b.text = "Off"
			b.toggled.connect(func(on: bool) -> void: _send(w, w.on if on else w.off))
			body.add_child(b)
			fn = func(d: Dictionary) -> void:
				if not d.is_empty():
					b.set_pressed_no_signal(d.payload == w.on)
				b.text = "On" if b.button_pressed else "Off"
		"slider":
			var s := HSlider.new()
			s.min_value = w.min
			s.max_value = w.max
			s.step = 1.0 if absf(w.max - w.min) >= 20.0 else 0.01
			s.custom_minimum_size.y = 26
			var v := UiKit.label("", 18)
			s.drag_ended.connect(func(_c: bool) -> void: _send(w, String.num(s.value, 2)))
			s.value_changed.connect(func(x: float) -> void: v.text = "%s %s" % [String.num(x, 2), w.unit])
			body.add_child(v)
			body.add_child(s)
			fn = func(d: Dictionary) -> void:
				if not d.is_empty() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
					s.value = float(d.payload)
		"button":
			body.add_child(UiKit.primary(UiKit.button("Send '%s'" % w.on, func() -> void: _send(w, w.on), "send")))
			fn = func(_d: Dictionary) -> void: pass
		"log":
			width = 470
			var r := RichTextLabel.new()
			r.custom_minimum_size.y = 170
			r.scroll_following = true
			r.add_theme_font_override("normal_font", UiKit.font("mono"))
			r.add_theme_font_size_override("normal_font_size", 12)
			body.add_child(r)
			fn = func(d: Dictionary) -> void:
				r.clear()
				for e: Array in d.get("log", []).slice(-40):
					r.add_text("%s  %s%s\n" % [_time(e[0]), (str(e[2]) + "  ") if e.size() > 2 and str(w.topic) != str(e[2]) else "", e[1]])
	var p := UiKit.panel(UiKit.vbox([head, body, foot]), UiKit.PANEL2, Vector2(12, 8))
	p.custom_minimum_size = Vector2(width, 118)
	_tiles[id] = {"w": w, "fn": fn, "foot": foot}
	return p


static func _time(t: float) -> String:
	return "%02d:%02d:%02d" % [int(t / 3600.0), int(t / 60.0) % 60, int(t) % 60]


func _send(w: Dictionary, payload: String) -> void:
	var e := model.publish(w.topic, payload)
	if e != "":
		say(e, 2)


func _process(dt: float) -> void:
	_t += dt
	if _t > 0.25 and is_visible_in_tree():
		_t = 0.0
		_refresh()


func _refresh() -> void:
	for id: int in _tiles:
		var x: Dictionary = _tiles[id]
		var d := model.latest(x.w.topic)
		x.fn.call(d)
		x.foot.text = "%s   %s" % [x.w.topic, "no message yet" if d.is_empty() else "%d s ago" % int(Game.network.time - d.t)]


# --- dialogs ------------------------------------------------------------------------------

## fields: [[key, label, value, kind]] kind: text | number | optional | [choices]
func _form(heading: String, fields: Array, ok: String, on_ok: Callable, extra := "", on_extra := Callable()) -> void:
	var d := ConfirmationDialog.new()
	d.title = heading
	d.ok_button_text = ok
	d.theme = theme
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 7)
	var get_v := {}
	for f: Array in fields:
		g.add_child(UiKit.label(f[1], 14, UiKit.MUTED))
		if f[3] is Array:
			var o := OptionButton.new()
			for c: Array in f[3]:
				o.add_item(c[1])
				o.set_item_metadata(o.item_count - 1, c[0])
				if c[0] == f[2]:
					o.select(o.item_count - 1)
			g.add_child(o)
			get_v[f[0]] = func() -> Variant: return o.get_item_metadata(o.selected)
		else:
			var le := LineEdit.new()
			le.custom_minimum_size.x = 300
			le.text = "" if f[2] == null else str(f[2])
			if f[3] == "optional":
				le.placeholder_text = "none"
			g.add_child(le)
			var kind: String = f[3]
			get_v[f[0]] = func() -> Variant:
				if kind == "text":
					return le.text.strip_edges()
				if kind == "optional" and le.text.strip_edges() == "":
					return null
				return float(le.text)
	d.add_child(g)
	if extra != "":
		d.add_button(extra, true, "extra")
		d.custom_action.connect(func(_a: StringName) -> void:
			on_extra.call()
			d.queue_free())
	d.confirmed.connect(func() -> void:
		var out := {}
		for k: String in get_v:
			out[k] = get_v[k].call()
		on_ok.call(out)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	os.add_child(d)
	d.popup_centered()


func edit_widget(w: Dictionary) -> void:
	var is_new := w.is_empty()
	var kinds := []
	for k: String in DashboardModel.TYPES:
		kinds.append([k, DashboardModel.TYPES[k]])
	_form("Add widget" if is_new else "Edit widget", [["title", "Title", w.get("title", ""), "text"], ["type", "Type", w.get("type", "value"), kinds], ["topic", "MQTT topic", w.get("topic", ""), "text"],
		["unit", "Unit", w.get("unit", ""), "text"], ["min", "Minimum", w.get("min", 0), "number"], ["max", "Maximum", w.get("max", 100), "number"], ["on", "Payload for on", w.get("on", "ON"), "text"],
		["off", "Payload for off", w.get("off", "OFF"), "text"], ["above", "Alert above", w.get("above"), "optional"], ["below", "Alert below", w.get("below"), "optional"]],
		"Add" if is_new else "Save", func(v: Dictionary) -> void:
			var e := NetworkSim.topic_error(v.topic, not v.type in ["switch", "slider", "button"])
			if e != "":
				say(e, 2)
				return
			if v.title == "":
				v.title = v.topic
			if is_new:
				model.add_widget(v)
			else:
				model.update_widget(w.id, v), "" if is_new else "Delete", func() -> void: model.remove_widget(w.id))


func _publish_dialog() -> void:
	_form("Publish a message", [["topic", "Topic", "home/test", "text"], ["payload", "Payload", "hello", "text"], ["retain", "Retain", false, [[false, "No"], [true, "Yes, keep as last value"]]]], "Publish",
		func(v: Dictionary) -> void:
			var e := model.publish(v.topic, v.payload, v.retain)
			say(e if e != "" else "Published to %s" % v.topic, 2 if e != "" else 0))


func _broker_dialog() -> void:
	_form("Broker connection", [["host", "Address", model.host, "text"], ["port", "Port", model.port, "number"], ["user", "User name", model.user, "text"], ["password", "Password", model.password, "text"]], "Connect",
		func(v: Dictionary) -> void:
			model.disconnect_broker()
			model.host = v.host
			model.port = int(v.port)
			model.user = v.user
			model.password = v.password
			if not model.connect_broker():
				say("Broker: " + model.status, 2))
