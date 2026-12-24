class_name SolderUi
extends Control
## Close-up of the soldering station. Left button holds the iron against a
## joint, right button feeds solder wire.

signal closed

var b: SolderBench
var _board := Control.new()
var _iron := Vector2(-200, -200)
var _touch := ""
var _feed := ""
var _heat := false
var _wire := false
var _tool := "iron"                  ## iron | wick | inspect
var _part := ""                      ## part carried by the cursor
var _joint := "W+"
var _info := UiKit.rich("", 14)
var _temp := UiKit.label("", 26, UiKit.ORANGE, "mono")
var _tip := UiKit.label("", 13, UiKit.MUTED)
var _parts := VBoxContainer.new()
var _tool_btn := {}
var _result := UiKit.para("", 14, UiKit.TEXT)
var _smoke: Array[Dictionary] = []
var _sizzle: AudioStreamPlayer
var _t := 0.0


func _ready() -> void:
	b = Game.solder
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	var bg := ColorRect.new()
	bg.color = UiKit.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := MarginContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for m in ["left", "right", "top", "bottom"]:
		root.add_theme_constant_override("margin_" + m, 18)
	add_child(root)
	var col := UiKit.vbox([UiKit.hbox([UiKit.icon_rect("solder", 24, UiKit.CYAN), UiKit.expand(UiKit.label("Soldering station", 22, UiKit.TEXT, "bold")), UiKit.button("New board", func() -> void: _new_board(), "refresh"), UiKit.button("Leave", func() -> void: closed.emit(), "exit")])], 12)
	root.add_child(col)
	var row := UiKit.hbox([], 14)
	UiKit.expand(row, true, true)
	col.add_child(row)
	# left: station and preparation
	var power := CheckButton.new()
	power.text = "Iron on"
	power.button_pressed = b.station_on
	power.toggled.connect(func(on: bool) -> void:
		b.station_on = on
		Sfx.ui("switch"))
	var set_l := UiKit.label("Set %d °C" % int(b.set_temp), 14)
	var s := HSlider.new()
	s.min_value = 200
	s.max_value = 450
	s.step = 5
	s.value = b.set_temp
	s.value_changed.connect(func(v: float) -> void:
		b.set_temp = v
		set_l.text = "Set %d °C" % int(v))
	var left := UiKit.vbox([UiKit.label("Station", 15, UiKit.CYAN, "medium"), power, _temp, set_l, s, _tip, UiKit.button("Clean tip on sponge", func() -> void:
		b.clean_tip()
		Sfx.ui("sizzle", -8.0), "drop"), HSeparator.new(), UiKit.label("Parts and wires", 15, UiKit.CYAN, "medium"), _parts, HSeparator.new(), UiKit.label("Tool", 15, UiKit.CYAN, "medium")])
	for t: Array in [["iron", "Iron and solder", "solder"], ["wick", "Desoldering braid", "undo"], ["inspect", "Magnifier", "search"]]:
		var btn := UiKit.button(t[1], func() -> void: _set_tool(t[0]), t[2])
		btn.toggle_mode = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_tool_btn[t[0]] = btn
		left.add_child(btn)
	var lp := UiKit.panel(left)
	lp.custom_minimum_size.x = 250
	row.add_child(lp)
	UiKit.expand(_board, true, true)
	_board.clip_contents = true
	_board.draw.connect(_draw_board)
	_board.gui_input.connect(_input_board)
	row.add_child(_board)
	var right := UiKit.vbox([UiKit.label("Inspection", 15, UiKit.CYAN, "medium"), _info, HSeparator.new(), UiKit.label("Electrical test, 5 V", 15, UiKit.CYAN, "medium"), _result])
	var rp := UiKit.panel(right)
	rp.custom_minimum_size.x = 300
	row.add_child(rp)
	col.add_child(UiKit.para("Hold the left button to press the tip on a joint until pad and lead are hot. Then hold the right button as well to feed solder. Release the solder first, then the iron.", 13))
	_sizzle = AudioStreamPlayer.new()
	_sizzle.stream = load("res://assets/audio/sizzle.wav")
	_sizzle.bus = "Sfx"
	add_child(_sizzle)
	_set_tool("iron")
	_refresh_parts()


func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		closed.emit()
	elif ev.is_action_pressed("rotate") and (_part == "LED1" or b.placed.LED1):
		_flip_led()


func _new_board() -> void:
	b.reset()
	_part = ""
	_refresh_parts()


func _flip_led() -> void:
	if b.total("LA") + b.total("LK") > 0.1:
		Game.notify.emit("Remove the solder of the LED before turning it.", 1)
		return
	b.led_rot = 1 - b.led_rot


func _set_tool(t: String) -> void:
	_tool = t
	for k: String in _tool_btn:
		_tool_btn[k].set_pressed_no_signal(k == t)


func _refresh_parts() -> void:
	UiKit.clear(_parts)
	for p: Array in [["R1", "Resistor 220 Ω"], ["LED1", "LED"]]:
		var bt := UiKit.button(p[1] + (" (inserted)" if b.placed[p[0]] else ""), func() -> void: _part = p[0])
		bt.disabled = b.placed[p[0]]
		bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_parts.add_child(bt)
	for p: Array in [["wire_p", "Red wire"], ["wire_n", "Black wire"]]:
		var mm: float = b.stripped[p[0]]
		var l := UiKit.label("%s: %s" % [p[1], "inserted" if b.placed[p[0]] else "%.1f mm bare" % mm], 13, UiKit.MUTED)
		_parts.add_child(l)
		if not b.placed[p[0]]:
			var strip := UiKit.button("Strip 1 mm", func() -> void:
				b.stripped[p[0]] += 1.0
				Sfx.ui("wire")
				_refresh_parts())
			var cut := UiKit.button("Cut end", func() -> void:
				b.stripped[p[0]] = 0.0
				Sfx.ui("click")
				_refresh_parts())
			var ins := UiKit.button("Insert", func() -> void:
				var why := b.place(p[0])
				if why != "":
					Game.notify.emit(why, 1)
				else:
					Sfx.ui("insert")
				_refresh_parts())
			_parts.add_child(UiKit.hbox([strip, cut, ins], 4))


# --- board view ---------------------------------------------------------------------

func _scale() -> float:
	return minf(_board.size.x / 66.0, _board.size.y / 40.0)


func _to_px(mm: Vector2) -> Vector2:
	return _board.size * 0.5 + (mm - Vector2(32, 14)) * _scale()


func _joint_at(p: Vector2) -> String:
	var best := ""
	var bd := 2.6 * _scale()
	for id: String in SolderBench.JOINTS:
		var d := _to_px(SolderBench.JOINTS[id][1]).distance_to(p)
		if d < bd:
			bd = d
			best = id
	return best


func _input_board(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		_iron = ev.position
	elif ev is InputEventMouseButton:
		_iron = ev.position
		if ev.button_index == MOUSE_BUTTON_LEFT:
			if _part != "" and ev.pressed:
				_drop_part()
				return
			_heat = ev.pressed
			var j := _joint_at(_iron)
			if ev.pressed and j != "":
				_joint = j
				var why := b.why_not(j)
				if why != "" and _tool != "inspect":
					Game.notify.emit(why, 1)
		elif ev.button_index == MOUSE_BUTTON_RIGHT:
			_wire = ev.pressed
			if _part != "" and ev.pressed:
				_part = ""


func _drop_part() -> void:
	var want: Vector2 = (SolderBench.JOINTS.R1a[1] + SolderBench.JOINTS.R1b[1]) * 0.5 if _part == "R1" else (SolderBench.JOINTS.LA[1] + SolderBench.JOINTS.LK[1]) * 0.5
	if _to_px(want).distance_to(_iron) < 5.0 * _scale():
		b.place(_part)
		Sfx.ui("insert")
		_part = ""
		_refresh_parts()
	else:
		Game.notify.emit("The leads of this part do not fit there. Use the pads marked %s." % _part, 1)


func _process(dt: float) -> void:
	var j := _joint_at(_iron) if _tool != "inspect" else ""
	_touch = j if _heat and _part == "" else ""
	_feed = j if _wire and _tool == "iron" else ""
	if _touch != "" or _feed != "":
		_joint = j
	var c := 1.0
	if j != "":
		c = clampf(1.25 - _to_px(SolderBench.JOINTS[j][1]).distance_to(_iron) / (2.6 * _scale()), 0.3, 1.0)
	b.tick(dt, _touch, _feed, c)
	if _tool == "wick" and _touch != "":
		b.wick(_touch, dt)
	var hot: bool = _touch != "" and b.joints[_touch].flux > 0.05 and b.joints[_touch].molten()
	if hot and not _sizzle.playing:
		_sizzle.play(randf() * 0.5)
	elif not hot and _sizzle.playing:
		_sizzle.stop()
	if hot and randf() < dt * 22.0:
		_smoke.append({"p": _to_px(SolderBench.JOINTS[_touch][1]), "a": 0.35, "v": Vector2(randf_range(-9, 9), -34), "r": 5.0})
	for s in _smoke:
		s.p += s.v * dt
		s.a -= dt * 0.22
		s.r += dt * 12.0
	_smoke = _smoke.filter(func(s: Dictionary) -> bool: return s.a > 0.0)
	_t += dt
	if _t > 0.15:
		_t = 0.0
		_refresh_info()
	_board.queue_redraw()


func _refresh_info() -> void:
	_temp.text = "%d °C" % int(b.tip_temp)
	_tip.text = "Tip: %s" % ("clean" if b.tip_clean > 0.8 else ("slightly oxidised" if b.tip_clean > 0.45 else "oxidised, heat transfer is poor"))
	var i := b.inspect(_joint)
	var j: SolderBench.Joint = b.joints[_joint]
	_info.text = "[b]%s[/b]  %s\n\n%s\n\nPad temperature  %d °C\nSolder  %.1f mm³ (ideal %.1f)\nWetting  %d %%\nResistance  %s" % [_joint, SolderBench.JOINTS[_joint][2], i.text, int(j.temp), b.total(_joint), SolderBench.IDEAL,
		int(j.wet * 100.0), "open" if i.ohms == INF else Eng.fmt(i.ohms, "Ω")]
	var ma := b.led_ma()
	var t := "%d of %d joints are good.\n" % [b.good_joints(), SolderBench.JOINTS.size()]
	if ma > 3.0:
		t += "The LED lights with %s." % Eng.fmt(ma / 1000.0, "A")
	elif b.bridged():
		t += "The LED pads are bridged: the LED is shorted and stays dark."
	elif b.led_rot == 1 and b.placed.LED1:
		t += "No current: the LED is inserted the wrong way round."
	elif ma > 0.02:
		t += "Only %s flows: a joint has a high resistance." % Eng.fmt(ma / 1000.0, "A")
	else:
		t += "No current: the circuit is still open."
	_result.text = t


func _draw_board() -> void:
	var c := _board
	var s := _scale()
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("27313f"))
	var r := Rect2(_to_px(Vector2(2, 0)), Vector2(60, 28) * s)
	c.draw_style_box(UiKit.style(Color("1d5b3a"), int(1.5 * s), Color("154a2e"), Vector2.ZERO, 3), r)
	for h in [Vector2(5, 3), Vector2(59, 3), Vector2(5, 25), Vector2(59, 25)]:
		c.draw_circle(_to_px(h), 1.5 * s, Color("27313f"))
	var pos := func(id: String) -> Vector2: return _to_px(SolderBench.JOINTS[id][1])
	var cu := Color("2f7d50")
	for t: Array in [["W+", "R1a"], ["R1b", "LA"], ["LK", "W-"]]:
		c.draw_line(pos.call(t[0]), pos.call(t[1]), cu, 1.4 * s)
	var f := UiKit.font("bold")
	c.draw_string(f, _to_px(Vector2(23, 7)), "R1", HORIZONTAL_ALIGNMENT_LEFT, -1, int(2.2 * s), Color(1, 1, 1, 0.7))
	c.draw_string(f, _to_px(Vector2(39.6, 4.6)), "LED1", HORIZONTAL_ALIGNMENT_LEFT, -1, int(2.2 * s), Color(1, 1, 1, 0.7))
	c.draw_string(f, _to_px(Vector2(5.5, 7)), "+5V", HORIZONTAL_ALIGNMENT_LEFT, -1, int(2.0 * s), Color(1, 1, 1, 0.7))
	c.draw_string(f, _to_px(Vector2(53.5, 7)), "GND", HORIZONTAL_ALIGNMENT_LEFT, -1, int(2.0 * s), Color(1, 1, 1, 0.7))
	c.draw_string(f, _to_px(Vector2(37.2, 13)), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, int(2.6 * s), Color(1, 1, 1, 0.8))
	# parts lie below the joints
	if b.placed.wire_p:
		c.draw_line(_to_px(Vector2(-6, 20)), pos.call("W+") + Vector2(-2, 1.2) * s, Color("c0322b"), 1.7 * s)
	if b.placed.wire_n:
		c.draw_line(_to_px(Vector2(70, 20)), pos.call("W-") + Vector2(2, 1.2) * s, Color("16181c"), 1.7 * s)
	if b.placed.R1:
		_resistor((pos.call("R1a") + pos.call("R1b")) * 0.5, s, 1.0)
	for id: String in SolderBench.JOINTS:
		_draw_joint(id, pos.call(id), s)
	if b.placed.LED1:
		_led((pos.call("LA") + pos.call("LK")) * 0.5, s, 1.0)
	if _part == "R1":
		_resistor(_iron, s, 0.75)
	elif _part == "LED1":
		_led(_iron, s, 0.75)
	for m in _smoke:
		c.draw_circle(m.p, m.r, Color(0.85, 0.88, 0.92, m.a * 0.5))
	if _tool == "iron" and _part == "":
		if _wire:
			c.draw_line(_iron + Vector2(-1.0, 0.4) * s, _iron + Vector2(-16, -10) * s, Color("c9ced6"), 0.5 * s)
		_draw_iron(s)
	elif _tool == "wick":
		c.draw_line(_iron, _iron + Vector2(14, -3) * s, Color("b8743a"), 1.8 * s)
		if _heat:
			_draw_iron(s)
	elif _tool == "inspect":
		var j := _joint_at(_iron)
		if j != "":
			_joint = j
		c.draw_arc(_iron, 4.0 * s, 0, TAU, 48, Color(0.8, 0.85, 0.9), 0.6 * s, true)


func _draw_iron(s: float) -> void:
	var up := Vector2(0.75, -1.0).normalized()
	var a := _iron + (Vector2.ZERO if _heat else Vector2(1.2, -1.6) * s)
	var glow := clampf((b.tip_temp - 150.0) / 300.0, 0.0, 1.0)
	_board.draw_line(a, a + up * 3.0 * s, Color("8f979f").lerp(Color("d98a52"), glow * 0.6), 0.9 * s, true)
	_board.draw_line(a + up * 3.0 * s, a + up * 9.0 * s, Color("aeb6bf"), 1.7 * s, true)
	_board.draw_line(a + up * 9.0 * s, a + up * 24.0 * s, Color("1b2a44"), 3.2 * s, true)
	_board.draw_line(a + up * 11.0 * s, a + up * 14.0 * s, UiKit.CYAN.darkened(0.3), 3.3 * s, true)


func _draw_joint(id: String, p: Vector2, s: float) -> void:
	var j: SolderBench.Joint = b.joints[id]
	var c := _board
	var pad := Color("c98d4b") if j.damage < 1.0 else Color("5b4630")
	if j.damage > 0.3:
		pad = pad.lerp(Color("3b2f25"), j.damage * 0.7)
	c.draw_circle(p, 1.55 * s, pad)
	c.draw_circle(p, 0.55 * s, Color("0f1a14"))
	var placed: bool = b.placed[SolderBench.JOINTS[id][0]]
	var v := b.total(id)
	if v > 0.05:
		var shiny := clampf(j.wet - (0.6 if j.cold > j.volume * 0.6 else 0.0), 0.0, 1.0)
		var col := Color("7d828a").lerp(Color("cfd6df"), shiny)
		if j.molten():
			col = col.lerp(Color.WHITE, 0.25)
		var r := (0.75 + 0.62 * sqrt(v)) * s
		c.draw_circle(p, r, col.darkened(0.25))
		c.draw_circle(p, r * 0.88, col)
		c.draw_circle(p + Vector2(-0.3, -0.3) * r, r * 0.25, Color(1, 1, 1, 0.75 * shiny + (0.2 if j.molten() else 0.0)))
	if placed:
		c.draw_circle(p, 0.36 * s, Color("d9dde2"))
	if id == _joint:
		c.draw_arc(p, 2.4 * s, 0, TAU, 40, Color(UiKit.CYAN, 0.8), 2.0, true)
	if j.temp > 60.0:
		c.draw_string(UiKit.font("mono"), p + Vector2(-2.4, 5.2) * s, "%d°" % int(j.temp), HORIZONTAL_ALIGNMENT_CENTER, 4.8 * s, int(1.9 * s), UiKit.ORANGE if j.temp < SolderBench.PAD_LIMIT else UiKit.RED)


func _resistor(p: Vector2, s: float, a: float) -> void:
	_board.draw_line(p + Vector2(-5, 0) * s, p + Vector2(5, 0) * s, Color(0.8, 0.82, 0.85, a), 0.6 * s)
	_board.draw_style_box(UiKit.style(Color("d8bf94", a), int(s), Color.TRANSPARENT, Vector2.ZERO), Rect2(p + Vector2(-3.1, -1.2) * s, Vector2(6.2, 2.4) * s))
	for k: Array in [[-2.1, Color("b5282a")], [-1.1, Color("b5282a")], [-0.1, Color("6b3f1f")], [1.7, Color("c9a227")]]:
		_board.draw_rect(Rect2(p + Vector2(k[0], -1.2) * s, Vector2(0.5, 2.4) * s), Color(k[1], a))


func _led(p: Vector2, s: float, a: float) -> void:
	var on := clampf(b.led_ma() / 14.0, 0.0, 1.0) if a == 1.0 else 0.0
	var q := p + Vector2(0, -4.4) * s
	if on > 0.03:
		for k in 5:
			_board.draw_circle(q, (3.0 + k * 1.6) * s, Color(1, 0.2, 0.12, 0.10 * on))
	var sgn := -1.0 if b.led_rot else 1.0
	_board.draw_line(p + Vector2(-1.25, 0) * s, q + Vector2(-1.25, 0) * s, Color(0.8, 0.82, 0.85, a), 0.5 * s)
	_board.draw_line(p + Vector2(1.25, 0) * s, q + Vector2(1.25, 0) * s, Color(0.8, 0.82, 0.85, a), 0.5 * s)
	_board.draw_circle(q, 2.5 * s, Color(Color("8a1a16").lerp(Color("ff5a44"), on), a))
	_board.draw_line(q + Vector2(2.35 * sgn, -1.3) * s, q + Vector2(2.35 * sgn, 1.3) * s, Color(0.9, 0.9, 0.92, a), 0.4 * s)
	_board.draw_circle(q + Vector2(-0.8, -0.8) * s, 0.6 * s, Color(1, 1, 1, 0.35 * a))
