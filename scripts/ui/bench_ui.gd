class_name BenchUi
extends Control
## Work mode at a bench: parts tray, tools, inspector and direct manipulation
## of the 3D objects with a free cursor. All edits go through [Bench].

signal closed

enum Tool { HAND, WIRE, METER, SCOPE, CUT }

const TOOLS := [[Tool.HAND, "hand", "Hand", "Operate, select and move parts"], [Tool.WIRE, "wire", "Wire", "Click two terminals to connect them"],
	[Tool.METER, "probe", "Meter", "Place the red and black multimeter probes"], [Tool.SCOPE, "scope", "Scope", "Place the oscilloscope probes"],
	[Tool.CUT, "cutter", "Cutter", "Remove wires, probes and parts"]]
const SWATCHES := ["red", "black", "yellow", "blue", "green", "white", "orange"]

var ws: Workstation
var cam: BenchCamera
var tool := Tool.HAND
var color := "red"
var selected := ""                   ## component id
var selected_wire := -1
var ghost_type := ""
var ghost_rot := 0
var _ghost: Node3D
var _ghost_id := ""                  ## moved component, "" for a new part
var _ghost_ok := false
var _ghost_msg := ""
var _ghost_target := {}
var _wire_from := ""
var _hover_term := ""
var _hover_ctrl := {}
var _hover_comp := ""
var _hover_wire := -1
var _hover_obj := ""
var _press := {}
var _mouse := Vector2.ZERO
var _probe_next := {Tool.METER: 0, Tool.SCOPE: 0}
var _parts := PartsPanel.new()
var _inspector := InspectorPanel.new()
var _env_box := VBoxContainer.new()
var _wire_box := VBoxContainer.new()
var _tool_btns := {}
var _swatches := {}
var _probe_row: HBoxContainer
var _status: Label
var _status_icon: TextureRect
var _tip := UiKit.panel(null, Color(0.05, 0.08, 0.14, 0.95), Vector2(9, 6), 5)
var _tip_l := UiKit.label("", 13)
var _fault_box: VBoxContainer
var _right: PanelContainer
var _tabs: TabContainer
var _env_t := 0.0


func open(p_ws: Workstation, p_cam: BenchCamera) -> void:
	ws = p_ws
	cam = p_cam
	ws.focused = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_build()
	ws.bench.sim.graph.component_removed.connect(_on_component_gone)
	ws.bench.sim.faults_changed.connect(_refresh_faults)
	ws.bench.changed.connect(_refresh_buttons)
	set_tool(Tool.HAND)
	_refresh_faults()
	_refresh_buttons()
	grab_focus()


func close() -> void:
	_drop_ghost()
	ws.focused = false
	ws.bench.sim.graph.component_removed.disconnect(_on_component_gone)
	ws.bench.sim.faults_changed.disconnect(_refresh_faults)
	ws.bench.changed.disconnect(_refresh_buttons)
	closed.emit()
	queue_free()


# --- layout ------------------------------------------------------------------------

func _build() -> void:
	var left := UiKit.panel(null, Color(UiKit.PANEL, 0.94))
	left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = 14
	left.offset_top = 64
	left.offset_right = 274
	left.offset_bottom = -88
	add_child(left)
	_parts.filter_mount = "panel" if ws.bench.kind == "panel" else "bench"
	_parts.show_theory = false
	_parts.picked.connect(start_ghost)
	left.add_child(UiKit.vbox([UiKit.hbox([UiKit.icon_rect("package", 18, UiKit.CYAN), UiKit.label("Parts", 16, UiKit.TEXT, "bold")]), _parts]))
	(_parts.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	# header
	var close_b := UiKit.button("Leave bench", func() -> void: close(), "exit", "Escape")
	_status_icon = UiKit.icon_rect("check", 18, UiKit.GREEN)
	_status = UiKit.label("", 14)
	var head := UiKit.panel(UiKit.hbox([UiKit.label(ws.bench.title, 17, UiKit.TEXT, "bold"), VSeparator.new(), _status_icon, _status, VSeparator.new(), close_b], 12), Color(UiKit.PANEL, 0.94), Vector2(14, 6))
	if ws.bench.kind == "panel":
		var row := head.get_child(0) as HBoxContainer
		var tag := UiKit.panel(UiKit.label("VIRTUAL %s V SIMULATION" % ("400" if ws.bench.id == "ind_a" else "230"), 13, Color("141a26"), "bold"), UiKit.ORANGE, Vector2(8, 2), 4)
		tag.tooltip_text = "Training simulation. Real mains and three-phase work is reserved for qualified electricians."
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(tag)
		row.move_child(tag, 1)
	head.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	head.grow_horizontal = Control.GROW_DIRECTION_BOTH
	head.offset_top = 12
	add_child(head)
	# inspector
	_right = UiKit.panel(null, Color(UiKit.PANEL, 0.94), Vector2(4, 4))
	_right.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_right.offset_left = -330
	_right.offset_right = -14
	_right.offset_top = 64
	_right.offset_bottom = -88
	add_child(_right)
	_tabs = TabContainer.new()
	_tabs.add_theme_stylebox_override("panel", UiKit.style(Color.TRANSPARENT, 0, Color.TRANSPARENT, Vector2(8, 8)))
	_right.add_child(_tabs)
	var ins := UiKit.scroll(UiKit.vbox([_inspector, _wire_box]))
	ins.name = "Inspector"
	_tabs.add_child(ins)
	var envs := UiKit.scroll(_env_box)
	envs.name = "Environment"
	_tabs.add_child(envs)
	_fault_box = VBoxContainer.new()
	var fs := UiKit.scroll(_fault_box)
	fs.name = "Diagnosis"
	_tabs.add_child(fs)
	_inspector.show_values = Game.mode == Game.Mode.FREE or Settings.get_value("wire_values")
	_inspector.remove_requested.connect(func(id: String) -> void: ws.bench.remove(id))
	_inspector.repair_requested.connect(_replace)
	_build_env()
	select("")
	# toolbar
	var bar := UiKit.hbox([], 6)
	for t: Array in TOOLS:
		var b := UiKit.button(t[2], set_tool.bind(t[0]), t[1], "%s  [%s]" % [t[3], Settings.key_name("tool_%d" % (int(t[0]) + 1))])
		b.toggle_mode = true
		_tool_btns[t[0]] = b
		bar.add_child(b)
	bar.add_child(VSeparator.new())
	for c: String in SWATCHES:
		var b := Button.new()
		b.custom_minimum_size = Vector2(26, 26)
		b.tooltip_text = "%s wire" % c.capitalize()
		b.pressed.connect(set_color.bind(c))
		_swatches[c] = b
		bar.add_child(b)
	_probe_row = UiKit.hbox([], 4)
	bar.add_child(_probe_row)
	bar.add_child(VSeparator.new())
	var ub := UiKit.button("", func() -> void: _undo(), "undo", "Undo the last change")
	ub.name = "Undo"
	bar.add_child(ub)
	bar.add_child(UiKit.button("", func() -> void: _clear_bench(), "trash", "Clear the bench"))
	bar.add_child(UiKit.button("", func() -> void: cam.focus_home(), "home", "Reset the view"))
	var bp := UiKit.panel(bar, Color(UiKit.PANEL, 0.94), Vector2(10, 8))
	bp.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bp.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bp.offset_bottom = -14
	add_child(bp)
	set_color("red")
	_tip.add_child(_tip_l)
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.visible = false
	_tip.z_index = 20
	add_child(_tip)


func _build_env() -> void:
	UiKit.clear(_env_box)
	_env_box.add_child(UiKit.para("Values come from the room and the objects on the bench. Switch a row to manual to fix a value, as in a climate chamber.", 13))
	for k: String in SimEnvironment.LIMITS:
		var lim: Array = SimEnvironment.LIMITS[k]
		var cb := CheckBox.new()
		cb.text = lim[3]
		cb.button_pressed = ws.bench.overrides.has(k)
		cb.add_theme_font_size_override("font_size", 13)
		var val := UiKit.label("", 13, UiKit.TEXT, "mono")
		var sl := HSlider.new()
		sl.min_value = lim[0]
		sl.max_value = lim[1]
		sl.step = (lim[1] - lim[0]) / 200.0 if lim[1] > 1.0 else 1.0
		sl.editable = cb.button_pressed
		sl.custom_minimum_size.y = 18
		sl.set_value_no_signal(ws.bench.sim.env.get_value(k))
		cb.toggled.connect(func(on: bool) -> void:
			sl.editable = on
			if on:
				ws.bench.overrides[k] = sl.value
			else:
				ws.bench.overrides.erase(k))
		sl.value_changed.connect(func(v: float) -> void:
			if cb.button_pressed:
				ws.bench.overrides[k] = v)
		_env_box.add_child(UiKit.hbox([UiKit.expand(cb), val]))
		_env_box.add_child(sl)
		sl.set_meta("k", k)
		sl.set_meta("l", val)
		sl.set_meta("u", lim[2])


func _refresh_env() -> void:
	for c in _env_box.get_children():
		if c is HSlider:
			var v: float = ws.bench.sim.env.get_value(c.get_meta("k"))
			(c.get_meta("l") as Label).text = "%s %s" % [String.num(v, 1 if v < 100.0 else 0), c.get_meta("u")]
			if not c.editable:
				c.set_value_no_signal(v)


func _refresh_faults() -> void:
	var sev := ws.bench.sim.worst_severity()
	var f := ws.bench.sim.faults
	_status_icon.texture = UiKit.icon("check" if sev == 0 else "warning")
	_status_icon.modulate = UiKit.GREEN if sev == 0 else UiKit.sev_color(sev)
	_status.text = "Simulation running" if f.is_empty() else String(f[0].msg)
	_status.text = _status.text.left(90) + ("…" if _status.text.length() > 90 else "")
	_status.add_theme_color_override("font_color", UiKit.TEXT if sev == 0 else UiKit.sev_color(sev))


func _refresh_diagnosis() -> void:
	UiKit.clear(_fault_box)
	var d := ws.bench.sim.diagnose()
	if d.is_empty():
		_fault_box.add_child(UiKit.para("No open terminals and no faults detected.", 14))
	for f in d:
		_fault_box.add_child(UiKit.hbox([UiKit.icon_rect("warning" if f.sev > 0 else "info", 16, UiKit.sev_color(f.sev)), UiKit.para(f.msg, 13, UiKit.TEXT)]))


func _refresh_buttons() -> void:
	var u: Button = find_child("Undo", true, false)
	if u:
		u.disabled = not ws.bench.can_undo()


func set_tool(t: Tool) -> void:
	tool = t
	_wire_from = ""
	_drop_ghost()
	for k: int in _tool_btns:
		_tool_btns[k].set_pressed_no_signal(k == t)
	for c: String in _swatches:
		_swatches[c].visible = t == Tool.WIRE
	UiKit.clear(_probe_row)
	if t == Tool.METER or t == Tool.SCOPE:
		var inst := _instrument()
		if inst == null:
			Game.notify.emit("Put %s on this bench first." % ("a digital multimeter" if t == Tool.METER else "an oscilloscope"), 1)
			tool = Tool.HAND
			_tool_btns[t].set_pressed_no_signal(false)
			_tool_btns[Tool.HAND].set_pressed_no_signal(true)
			return
		var g := ButtonGroup.new()
		var pins := _probe_pins()
		for k in pins.size():
			var b := UiKit.button(pins[k][1], func() -> void: _probe_next[tool] = k)
			b.toggle_mode = true
			b.button_group = g
			b.button_pressed = k == _probe_next[t]
			_probe_row.add_child(b)
		_probe_row.add_child(UiKit.button("Lift", func() -> void: _lift_probes(), "close", "Take the probes off the circuit"))
		if t == Tool.METER and inst.model.get_control("mode") == "OFF":
			inst.model.set_control("mode", "V DC")
		select(inst.id)
	queue_redraw()


func set_color(c: String) -> void:
	color = c
	for k: String in _swatches:
		var col: Color = CircuitGraph.WIRE_COLORS[k]
		var on := k == c
		for st: String in ["normal", "hover", "pressed"]:
			_swatches[k].add_theme_stylebox_override(st, UiKit.style(col, 13, UiKit.CYAN if on else UiKit.LINE, Vector2(2, 2), 3 if on else 1))


func _probe_pins() -> Array:
	return [["RED", "Red probe"], ["COM", "Black probe"]] if tool == Tool.METER else [["CH1", "CH1"], ["CH2", "CH2"], ["GND", "Ground"]]


func _instrument() -> ComponentInstance:
	var model := "multimeter" if tool == Tool.METER else "oscilloscope"
	var sel := ws.bench.sim.graph.get_component(selected)
	if sel and sel.def.model == model:
		return sel
	var l := ws.bench.sim.graph.of_model(model)
	return l[0] if not l.is_empty() else null


func _lift_probes() -> void:
	var inst := _instrument()
	if inst:
		for p: Array in _probe_pins():
			ws.bench.sim.graph.lift_probe(inst.key(p[0]))


func _undo() -> void:
	select("")
	if ws.bench.undo():
		Sfx.ui("click")


func _clear_bench() -> void:
	var d := ConfirmationDialog.new()
	d.title = "Clear the bench"
	d.dialog_text = "Remove every part and wire from %s?\nParts go back to the inventory. You can undo this." % ws.bench.title
	d.ok_button_text = "Clear bench"
	d.theme = theme
	d.confirmed.connect(func() -> void:
		select("")
		ws.bench.clear())
	add_child(d)
	d.popup_centered()


func _replace(id: String) -> void:
	var inst := ws.bench.sim.graph.get_component(id)
	if not Game.has_stock(inst.def.id):
		Game.notify.emit("No replacement for %s in the inventory." % inst.def.display_name, 1)
		return
	Game.adjust_stock(inst.def.id, -1)
	inst.repair()
	ws.bench.sim.request_rebuild()
	Sfx.ui("insert")
	_inspector.show_component(ws.bench.sim, id)


func select(id: String) -> void:
	selected = id
	selected_wire = -1
	UiKit.clear(_wire_box)
	_inspector.visible = true
	_inspector.show_component(ws.bench.sim, id)
	if id != "":
		_tabs.current_tab = 0
	queue_redraw()


func select_wire(uid: int) -> void:
	select("")
	selected_wire = uid
	var c := ws.bench.sim.graph.connection(uid)
	if c.is_empty():
		return
	_inspector.visible = false
	UiKit.clear(_wire_box)
	_wire_box.add_child(UiKit.label("Wire" if c.kind == "wire" else "Probe lead", 18, UiKit.CYAN, "bold"))
	_wire_box.add_child(UiKit.para("From  %s\nTo  %s" % [c.a, c.b], 14, UiKit.TEXT))
	var others := ws.bench.sim.graph.terminals_on_net(c.a)
	_wire_box.add_child(UiKit.para("Same node: " + (", ".join(others) if not others.is_empty() else "no component terminal"), 13))
	_wire_box.add_child(UiKit.button("Remove wire", func() -> void:
		ws.bench.remove_wire(uid)
		select(""), "trash"))
	_tabs.current_tab = 0


func _on_component_gone(id: String) -> void:
	if id == selected:
		select("")


# --- ghost placement ------------------------------------------------------------------

func start_ghost(type: String, moving_id := "") -> void:
	_drop_ghost()
	if tool != Tool.HAND:
		set_tool(Tool.HAND)
	var def := ComponentLibrary.get_def(type)
	var why := ws.bench.accepts(def)
	if why != "":
		Game.notify.emit(why, 1)
		return
	ghost_type = type
	_ghost_id = moving_id
	_ghost = AssetLib.spawn("components/" + def.mesh)
	ws.surface.add_child(_ghost)
	if moving_id != "":
		ghost_rot = int(ws.bench.sim.graph.get_component(moving_id).placement.get("rot", 0))
		ws.visuals[moving_id].visible = false
	else:
		ghost_rot = 0
	_update_ghost()


func _drop_ghost() -> void:
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	if _ghost_id != "" and ws.visuals.has(_ghost_id):
		ws.visuals[_ghost_id].visible = true
	ghost_type = ""
	_ghost_id = ""
	_ghost_target = {}
	_parts.deselect()


func _ray() -> Array:
	return [cam.project_ray_origin(_mouse), cam.project_ray_normal(_mouse)]


func _update_ghost() -> void:
	if _ghost == null:
		return
	var def := ComponentLibrary.get_def(ghost_type)
	var r := _ray()
	_ghost_ok = false
	_ghost_msg = ""
	_ghost_target = {}
	if not def.footprint.is_empty():
		var bb := ws.breadboard_at(r[0], r[1])
		if bb != "" and bb != _ghost_id:
			var h := ws.hole_at(bb, r[0], r[1])
			var holes := Breadboard.footprint_holes(h, def.footprint, ghost_rot) if h != "" else PackedStringArray()
			if holes.is_empty():
				_ghost_msg = "The legs do not line up with the holes here"
				var p: Variant = ws.plane_hit(r[0], r[1], 0.014)
				if p != null:
					_ghost.transform = Transform3D(Bench.quarter(ghost_rot), p)
			else:
				_ghost_ok = true
				for x in holes:
					if not ws.bench.sim.graph.hole_free(bb, x) and not _own_hole(bb, x):
						_ghost_ok = false
						_ghost_msg = "Hole %s is occupied" % x
				_ghost_target = {"bb": bb, "hole": h}
				var bt: Transform3D = ws.visuals[bb].transform
				_ghost.transform = bt * Transform3D(Bench.quarter(ghost_rot), Breadboard.hole_pos(h) * 0.001)
			_tint_ghost()
			return
	var p: Variant = ws.plane_hit(r[0], r[1])
	if p == null:
		return
	var off := Bench.rect_at(def, 0, 0, ghost_rot).get_center()
	var at := ws.bench.snap(def, p.x * 1000.0 - off.x, p.z * 1000.0 - off.y)
	_ghost_msg = ws.bench.why_not_at(def, at.x, at.y, ghost_rot, _ghost_id)
	_ghost_ok = _ghost_msg == ""
	_ghost_target = {"x": at.x, "z": at.y}
	_ghost.transform = Transform3D(Bench.quarter(ghost_rot), Vector3(at.x, Bench.LEG_LENGTH if def.mount == "breadboard" else 0.0, at.y) * 0.001)
	_tint_ghost()


func _own_hole(bb: String, hole: String) -> bool:
	for c in ws.bench.sim.graph.connections:
		if c.kind == "lead" and c.b == bb + "." + hole and CircuitGraph.key_component(c.a) == _ghost_id:
			return true
	return false


static var _tints := {}

func _tint_ghost() -> void:
	if not _tints.has(_ghost_ok):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(UiKit.GREEN, 0.33) if _ghost_ok else Color(UiKit.RED, 0.42)
		_tints[_ghost_ok] = m
	for mi: MeshInstance3D in _ghost.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = _tints[_ghost_ok]


func _commit_ghost(keep: bool) -> void:
	if not _ghost_ok:
		if _ghost_msg != "":
			Game.notify.emit(_ghost_msg, 1)
			Sfx.ui("error", -8.0)
		return
	var type := ghost_type
	var id := _ghost_id
	var why := ""
	if id != "":
		ws.visuals[id].visible = true
		if _ghost_target.has("bb"):
			why = ws.bench.plug(id, _ghost_target.bb, _ghost_target.hole, ghost_rot)
		else:
			why = ws.bench.move(id, _ghost_target.x, _ghost_target.z, ghost_rot)
		Sfx.play_at("place", ws.component_center(id), -4.0)
	else:
		var inst: ComponentInstance
		if _ghost_target.has("bb"):
			inst = ws.bench.place_plugged(type, _ghost_target.bb, _ghost_target.hole, ghost_rot)
		else:
			inst = ws.bench.place(type, _ghost_target.x, _ghost_target.z, ghost_rot)
		if inst == null:
			why = ws.bench.last_error
		else:
			id = inst.id
			Game.career.stats.parts += 1
	if why != "":
		Game.notify.emit(why, 1)
		return
	var rot := ghost_rot
	_drop_ghost()
	select(id)
	if keep and Game.has_stock(type):
		start_ghost(type)
		ghost_rot = rot
		_update_ghost()


# --- input ------------------------------------------------------------------------------

func _unhandled_key_input(ev: InputEvent) -> void:
	_keys(ev)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventKey:
		_keys(ev)
		return
	if ev is InputEventMouseMotion:
		_mouse = ev.position
		if _press.has("orbit"):
			cam.orbit(ev.relative)
		elif _press.has("pan"):
			cam.pan(ev.relative)
		elif _press.has("knob"):
			_press.acc += ev.relative.x - ev.relative.y
			var st := int(_press.acc / 6.0)
			if st != 0:
				_press.acc -= st * 6.0
				ws.nudge(_press.knob.id, _press.knob.control, st, ev.shift_pressed)
		elif _press.has("object"):
			_drag_object()
		elif _press.has("comp") and _press.at.distance_to(ev.position) > 6.0:
			var id: String = _press.comp
			_press = {"drop": true}
			start_ghost(ws.bench.sim.graph.get_component(id).def.id, id)
		if _ghost:
			_update_ghost()
		else:
			_hover()
		queue_redraw()
		return
	if ev is InputEventMouseButton:
		_mouse = ev.position
		_button(ev)
		queue_redraw()


func _button(ev: InputEventMouseButton) -> void:
	match ev.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if ev.pressed:
				var s := 1 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else -1
				if not _hover_ctrl.is_empty() and ws.control_def(_hover_ctrl.id, _hover_ctrl.control).type in ["knob", "select"]:
					ws.nudge(_hover_ctrl.id, _hover_ctrl.control, s, ev.shift_pressed)
				else:
					cam.zoom(s)
		MOUSE_BUTTON_RIGHT:
			if ev.pressed:
				if _ghost:
					_drop_ghost()
				elif _wire_from != "":
					_wire_from = ""
				else:
					_press = {"orbit": true}
			else:
				_press = {}
		MOUSE_BUTTON_MIDDLE:
			_press = {"pan": true} if ev.pressed else {}
		MOUSE_BUTTON_LEFT:
			grab_focus()
			if ev.pressed:
				_left_down(ev)
			else:
				_left_up()


func _left_down(ev: InputEventMouseButton) -> void:
	if _ghost:
		_commit_ghost(ev.shift_pressed)
		return
	_hover()
	match tool:
		Tool.HAND:
			if not _hover_ctrl.is_empty():
				var c := ws.control_def(_hover_ctrl.id, _hover_ctrl.control)
				select(_hover_ctrl.id)
				if c.type == "momentary":
					ws.bench.sim.graph.get_component(_hover_ctrl.id).model.set_control(c.name, true)
					_press = {"hold": _hover_ctrl.duplicate()}
				elif c.type == "knob":
					_press = {"knob": _hover_ctrl.duplicate(), "acc": 0.0}
				else:
					ws.operate(_hover_ctrl.id, _hover_ctrl.control)
			elif _hover_obj != "":
				_press = {"object": _hover_obj, "at": ev.position, "moved": false}
				var o := ws.bench.object(_hover_obj)
				if o.type == "watering_can":
					o.on = true
			elif _hover_comp != "":
				select(_hover_comp)
				_press = {"comp": _hover_comp, "at": ev.position}
			elif _hover_wire >= 0:
				select_wire(_hover_wire)
			else:
				select("")
				_press = {"pan": true}
		Tool.WIRE:
			if _hover_term == "":
				Game.notify.emit("Click exactly on a hole, pin or screw terminal.", 0)
			elif _wire_from == "":
				_wire_from = _hover_term
				Sfx.ui("click")
			else:
				var why := ws.bench.connect_wire(_wire_from, _hover_term, color)
				if why != "":
					Game.notify.emit(why, 1)
					Sfx.ui("error", -8.0)
				else:
					Game.career.stats.wires += 1
				_wire_from = ""
		Tool.METER, Tool.SCOPE:
			var inst := _instrument()
			if inst and _hover_term != "" and CircuitGraph.key_component(_hover_term) != inst.id:
				var pins := _probe_pins()
				var k: int = _probe_next[tool]
				ws.bench.sim.graph.touch_probe(inst.key(pins[k][0]), _hover_term)
				Sfx.play_at("wire", ws.surface.global_position, -8.0)
				_probe_next[tool] = (k + 1) % pins.size()
				var btn := _probe_row.get_child(_probe_next[tool]) as Button
				btn.button_pressed = true
			elif _hover_term == "":
				if not _hover_ctrl.is_empty():
					ws.operate(_hover_ctrl.id, _hover_ctrl.control)
				else:
					_press = {"pan": true}
		Tool.CUT:
			if _hover_wire >= 0:
				ws.bench.remove_wire(_hover_wire)
				_hover_wire = -1
			elif _hover_comp != "":
				ws.bench.remove(_hover_comp)


func _left_up() -> void:
	if _press.has("hold"):
		var inst := ws.bench.sim.graph.get_component(_press.hold.id)
		if inst:
			inst.model.set_control(_press.hold.control, false)
	elif _press.has("drop") and _ghost:
		if _ghost_ok:
			_commit_ghost(false)
		else:
			Game.notify.emit(_ghost_msg, 1)
			_drop_ghost()
	elif _press.has("object"):
		var o := ws.bench.object(_press.object)
		if not o.is_empty():
			if o.type == "watering_can":
				o.on = false
			elif not _press.moved and o.type in ["flashlight", "heat_gun"]:
				o.on = not o.on
				Sfx.ui("switch")
			ws.refresh_objects()
	_press = {}


func _drag_object() -> void:
	if not _press.moved and _press.at.distance_to(_mouse) < 5.0:
		return
	_press.moved = true
	var r := _ray()
	var p: Variant = ws.plane_hit(r[0], r[1])
	var o := ws.bench.object(_press.object)
	if p == null or o.is_empty():
		return
	var a := ws.bench.area * 0.5
	o.x = clampf(p.x * 1000.0, -a.x, a.x)
	o.z = clampf(p.z * 1000.0, -a.y, a.y)
	ws.refresh_objects()


func _keys(ev: InputEvent) -> void:
	if ev.is_echo() or not ev.is_pressed():
		return
	var ctl := ev as InputEventKey
	if ctl and ctl.ctrl_pressed and ctl.is_action("undo"):
		_undo()
	elif ev.is_action("pause"):
		if _ghost:
			_drop_ghost()
		elif _wire_from != "":
			_wire_from = ""
		elif tool != Tool.HAND:
			set_tool(Tool.HAND)
		else:
			close()
	elif ev.is_action("rotate"):
		_rotate_key()
	elif ev.is_action("delete_item"):
		if selected != "":
			ws.bench.remove(selected)
		elif selected_wire >= 0:
			ws.bench.remove_wire(selected_wire)
			select("")
	else:
		for k in 5:
			if ev.is_action("tool_%d" % (k + 1)):
				set_tool(k as Tool)
				accept_event()
				return
		return
	accept_event()


func _rotate_key() -> void:
	if _ghost:
		ghost_rot = (ghost_rot + 1) % 4
		_update_ghost()
		return
	if _hover_obj != "":
		var o := ws.bench.object(_hover_obj)
		o.rot = wrapf(o.rot + PI / 8.0, -PI, PI)
		ws.refresh_objects()
		return
	var inst := ws.bench.sim.graph.get_component(selected)
	if inst == null:
		return
	var why := ""
	if inst.placement.get("mode", "") == "breadboard":
		why = ws.bench.plug(selected, inst.placement.bb, inst.placement.hole, int(inst.placement.rot) + 1)
	else:
		why = ws.bench.move(selected, inst.placement.x, inst.placement.z, int(inst.placement.rot) + 1)
	if why != "":
		Game.notify.emit(why, 1)


# --- hover and drawing ---------------------------------------------------------------------

func _hover() -> void:
	var r := _ray()
	_hover_term = ""
	_hover_ctrl = {}
	_hover_comp = ""
	_hover_wire = -1
	_hover_obj = ""
	var tip := ""
	match tool:
		Tool.HAND:
			_hover_ctrl = ws.pick_control(r[0], r[1])
			if not _hover_ctrl.is_empty():
				var c := ws.control_def(_hover_ctrl.id, _hover_ctrl.control)
				var v: Variant = ws.bench.sim.graph.get_component(_hover_ctrl.id).model.get_control(c.name)
				var t := str(v)
				if v is float:
					t = Eng.fmt(v, c.get("unit", "")) if c.has("unit") else "%d %%" % roundi(v * 100.0)
				elif v is bool:
					t = "on" if v else "off"
				tip = "%s  %s: %s" % [_hover_ctrl.id, c.get("label", c.name), t]
				if c.type in ["knob", "select"]:
					tip += "\nWheel or drag to adjust, Shift for fine steps"
			else:
				var c := ws.pick_component(r[0], r[1])
				_hover_obj = ws.pick_object(r[0], r[1])
				if _hover_obj != "":
					var info: Array = Bench.OBJECTS[ws.bench.object(_hover_obj).type]
					tip = "%s\n%s" % [info[0], info[2]]
				elif not c.is_empty():
					_hover_comp = c.id
					var inst := ws.bench.sim.graph.get_component(c.id)
					tip = "%s  %s" % [c.id, inst.def.display_name]
					if inst.health != ComponentInstance.Health.OK:
						tip += "\n" + inst.health_msg
				if _hover_obj == "" and (c.is_empty() or ws.bench.sim.graph.is_breadboard(c.id)):
					_hover_wire = ws.pick_wire(r[0], r[1])
					if _hover_wire >= 0:
						var w := ws.bench.sim.graph.connection(_hover_wire)
						_hover_comp = ""
						tip = "%s  →  %s" % [w.a, w.b]
		Tool.WIRE, Tool.METER, Tool.SCOPE:
			_hover_term = ws.pick_terminal(r[0], r[1], 0.0055, tool != Tool.WIRE)
			if _hover_term != "":
				tip = _terminal_tip(_hover_term)
				if tool == Tool.WIRE and _wire_from != "":
					var why := ws.bench.sim.graph.why_not_connect(_wire_from, _hover_term)
					if why != "":
						tip += "\n" + why
			elif tool != Tool.WIRE:
				_hover_ctrl = ws.pick_control(r[0], r[1])
		Tool.CUT:
			_hover_wire = ws.pick_wire(r[0], r[1])
			if _hover_wire < 0:
				var c := ws.pick_component(r[0], r[1])
				_hover_comp = c.get("id", "")
				if _hover_comp != "":
					tip = "Remove " + _hover_comp
			else:
				tip = "Remove wire"
	if _ghost:
		tip = _ghost_msg if _ghost_msg != "" else "Click to place, %s to rotate, Shift+click for several" % Settings.key_name("rotate")
	_show_tip(tip)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hover_term != "" or not _hover_ctrl.is_empty() or _hover_comp != "" or _hover_obj != "" or _hover_wire >= 0 else Control.CURSOR_ARROW


func _terminal_tip(key: String) -> String:
	var inst := ws.bench.sim.graph.get_component(CircuitGraph.key_component(key))
	var pin := CircuitGraph.key_pin(key)
	var t := ""
	if inst.def.model == "breadboard":
		var s := Breadboard.strip_of(pin)
		t = "%s  hole %s" % [inst.id, pin]
		t += "\nRail, connected along its whole length" if s.length() == 3 and s[1] in ["t", "b"] else "\nStrip %s: rows %s" % [pin.substr(1), "a-e" if "abcde".contains(pin[0]) else "f-j"]
	else:
		for p in inst.def.pins:
			if p.n == pin:
				t = "%s  %s" % [inst.id, p.label]
	var on := ws.bench.sim.graph.terminals_on_net(key)
	if not on.is_empty():
		t += "\nNode: " + ", ".join(on.slice(0, 5)) + (" …" if on.size() > 5 else "")
	return t


func _show_tip(t: String) -> void:
	_tip.visible = t != ""
	if t != "":
		_tip_l.text = t
		_tip.reset_size()
		var p := _mouse + Vector2(18, 20)
		p.x = minf(p.x, size.x - _tip.size.x - 8)
		p.y = minf(p.y, size.y - _tip.size.y - 8)
		_tip.position = p


func _process(dt: float) -> void:
	_env_t += dt
	if _env_t > 0.25:
		_env_t = 0.0
		if _tabs.current_tab == 1:
			_refresh_env()
		elif _tabs.current_tab == 2:
			_refresh_diagnosis()
		queue_redraw()
	if cam.blend < 1.0:
		queue_redraw()


func _screen(local: Vector3) -> Vector2:
	return cam.unproject_position(ws.surface.global_transform * local)


func _draw() -> void:
	if ws == null or cam == null or not cam.is_inside_tree():
		return
	if selected != "" and ws.visuals.has(selected) and _ghost == null:
		_bracket(selected, UiKit.CYAN)
	if _hover_comp != "" and _hover_comp != selected and _ghost == null:
		_bracket(_hover_comp, Color(UiKit.TEXT, 0.55) if tool != Tool.CUT else UiKit.RED)
	if not _hover_ctrl.is_empty() and ws.visuals.has(_hover_ctrl.id):
		var v: ComponentVisual = ws.visuals[_hover_ctrl.id]
		var n: MeshInstance3D = v.controls[_hover_ctrl.control]
		var c := v.transform * v.transform_to_self(n) * n.get_aabb().get_center()
		draw_arc(_screen(c), 15.0, 0, TAU, 32, UiKit.CYAN, 2.0, true)
	for uid in [_hover_wire, selected_wire]:
		if ws.wires.has(uid):
			var pts := PackedVector2Array()
			for p: Vector3 in ws.wires[uid].path:
				pts.append(_screen(p))
			draw_polyline(pts, Color(UiKit.RED if tool == Tool.CUT else UiKit.CYAN, 0.85), 2.5, true)
	if _hover_term != "":
		_net_marks(_hover_term)
		draw_arc(_screen(ws.terminal_m(_hover_term)), 8.0, 0, TAU, 24, UiKit.CYAN, 2.0, true)
	if _wire_from != "":
		var a := ws.terminal_m(_wire_from)
		draw_circle(_screen(a), 5.0, CircuitGraph.WIRE_COLORS[color])
		var b := a
		if _hover_term != "":
			b = ws.terminal_m(_hover_term)
		else:
			var r := _ray()
			var h: Variant = ws.plane_hit(r[0], r[1], a.y)
			if h != null:
				b = h
		if a.distance_to(b) > 0.003:
			var pts := PackedVector2Array()
			for p in WireVisual.curve_between(a, b, 0, ws.bench.kind == "panel"):
				pts.append(_screen(p))
			draw_polyline(pts, CircuitGraph.WIRE_COLORS[color].lightened(0.15), 4.0, true)


## Marks every terminal that shares the node: connection inspection.
func _net_marks(key: String) -> void:
	for k in ws.bench.sim.graph.terminals_on_net(key):
		draw_circle(_screen(ws.terminal_m(k)), 3.5, UiKit.GREEN)


func _bracket(id: String, col: Color) -> void:
	var v: ComponentVisual = ws.visuals[id]
	var box := v.body_box()
	var r := Rect2()
	for k in 8:
		var p := _screen(v.transform * box.get_endpoint(k))
		r = Rect2(p, Vector2.ZERO) if k == 0 else r.expand(p)
	r = r.grow(5)
	var l := minf(minf(r.size.x, r.size.y) * 0.3, 16.0)
	for c: Array in [[r.position, 1, 1], [Vector2(r.end.x, r.position.y), -1, 1], [r.end, -1, -1], [Vector2(r.position.x, r.end.y), 1, -1]]:
		draw_line(c[0], c[0] + Vector2(l * c[1], 0), col, 2.0, true)
		draw_line(c[0], c[0] + Vector2(0, l * c[2]), col, 2.0, true)
