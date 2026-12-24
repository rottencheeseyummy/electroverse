class_name InspectorPanel
extends VBoxContainer
## Editor and live read-out for one component. Shared by the 3D bench and the
## Circuit Designer; it only talks to the CircuitGraph and the model.

signal remove_requested(id: String)
signal repair_requested(id: String)

var sim: CircuitSimulation
var inst: ComponentInstance
var show_values := true
var _reads: GridContainer
var _health: Label
var _repair: Button
var _live := {}                      ## control name -> widget
var _busy := false
var _t := 0.0


func show_component(p_sim: CircuitSimulation, id: String) -> void:
	sim = p_sim
	inst = sim.graph.get_component(id) if sim else null
	UiKit.clear(self)
	_live.clear()
	if inst == null:
		add_child(UiKit.para("Select a part to see its data, controls and measured state."))
		return
	var d := inst.def
	add_child(UiKit.hbox([UiKit.label(id, 20, UiKit.CYAN, "bold"), UiKit.expand(UiKit.label(d.display_name, 15, UiKit.TEXT, "medium"))]))
	add_child(UiKit.para(d.description, 13))
	_health = UiKit.para("", 13, UiKit.ORANGE)
	add_child(_health)
	_repair = UiKit.button("Replace part", func() -> void: repair_requested.emit(id), "refresh")
	add_child(_repair)
	if not d.params.is_empty():
		_section("Values")
		for p: String in d.params:
			_param_row(p, d.params[p])
	if not d.controls.is_empty():
		_section("Controls")
		for c: Dictionary in d.controls:
			_control_row(c)
	_section("Live state")
	_reads = GridContainer.new()
	_reads.columns = 2
	_reads.add_theme_constant_override("h_separation", 14)
	_reads.add_theme_constant_override("v_separation", 2)
	add_child(_reads)
	if d.model != "breadboard" and d.pins.size() <= 16:
		_section("Terminals")
		var names := PackedStringArray()
		for p in d.pins:
			names.append(String(p.label))
		add_child(UiKit.para(", ".join(names), 13))
	add_child(UiKit.button("Remove", func() -> void: remove_requested.emit(id), "trash", "Put the part back into the inventory"))
	refresh()


func _section(t: String) -> void:
	var l := UiKit.label(t.to_upper(), 11, UiKit.MUTED, "bold")
	add_child(l)


func _param_row(p: String, spec: Dictionary) -> void:
	var id := inst.id
	var row := UiKit.hbox([])
	var name_l := UiKit.label(spec.get("label", p), 13, UiKit.MUTED)
	name_l.custom_minimum_size.x = 112
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(name_l)
	var cur: Variant = inst.params.get(p, spec.v)
	if spec.v is bool:
		var cb := CheckButton.new()
		cb.button_pressed = cur
		cb.toggled.connect(func(on: bool) -> void: sim.graph.set_param(id, p, on))
		row.add_child(cb)
	elif spec.v is String and not spec.has("choices"):
		var le := LineEdit.new()
		le.text = str(cur)
		UiKit.expand(le)
		le.text_submitted.connect(func(t: String) -> void: sim.graph.set_param(id, p, t.strip_edges()))
		le.focus_exited.connect(func() -> void: sim.graph.set_param(id, p, le.text.strip_edges()))
		row.add_child(le)
	elif spec.v is String:
		var ob := OptionButton.new()
		UiKit.expand(ob)
		for c: String in spec.choices:
			ob.add_item(c)
			if c == str(cur):
				ob.select(ob.item_count - 1)
		ob.item_selected.connect(func(i: int) -> void: sim.graph.set_param(id, p, ob.get_item_text(i)))
		row.add_child(ob)
	else:
		var le := LineEdit.new()
		le.text = Eng.fmt(float(cur), spec.get("unit", ""))
		le.tooltip_text = "Engineering notation is allowed: 4k7, 220, 10u"
		UiKit.expand(le)
		var commit := func() -> void:
			var v := Eng.parse(le.text)
			if is_nan(v):
				le.add_theme_color_override("font_color", UiKit.RED)
				return
			le.remove_theme_color_override("font_color")
			v = clampf(v, float(spec.get("min", -INF)), float(spec.get("max", INF)))
			le.text = Eng.fmt(v, spec.get("unit", ""))
			sim.graph.set_param(id, p, v)
		le.text_submitted.connect(func(_t: String) -> void:
			commit.call()
			le.release_focus())
		le.focus_exited.connect(commit)
		row.add_child(le)
		if spec.has("choices"):
			var mb := MenuButton.new()
			mb.icon = UiKit.icon("down")
			mb.add_theme_constant_override("icon_max_width", 12)
			mb.flat = false
			for c: float in spec.choices:
				mb.get_popup().add_item(Eng.fmt(c, spec.get("unit", "")))
			mb.get_popup().index_pressed.connect(func(i: int) -> void:
				le.text = mb.get_popup().get_item_text(i)
				commit.call())
			row.add_child(mb)
	add_child(row)


func _control_row(c: Dictionary) -> void:
	var row := UiKit.hbox([])
	var l := UiKit.label(c.get("label", c.name), 13, UiKit.MUTED)
	l.custom_minimum_size.x = 112
	row.add_child(l)
	match c.type:
		"toggle":
			var cb := CheckButton.new()
			cb.button_pressed = bool(inst.model.get_control(c.name))
			cb.toggled.connect(func(on: bool) -> void:
				if not _busy:
					inst.model.set_control(c.name, on))
			_live[c.name] = cb
			row.add_child(cb)
		"momentary":
			var b := Button.new()
			b.text = "Hold"
			b.button_down.connect(func() -> void: inst.model.set_control(c.name, true))
			b.button_up.connect(func() -> void: inst.model.set_control(c.name, false))
			UiKit.expand(b)
			row.add_child(b)
		"select":
			var ob := OptionButton.new()
			UiKit.expand(ob)
			for o in c.options:
				ob.add_item(str(o))
			ob.item_selected.connect(func(i: int) -> void:
				inst.model.set_control(c.name, i if inst.def.id == "selector" else c.options[i]))
			_live[c.name] = ob
			row.add_child(ob)
		"knob":
			var s := HSlider.new()
			s.min_value = c.get("min", 0.0)
			s.max_value = c.get("max", 1.0)
			s.step = c.get("step", 0.005)
			s.exp_edit = s.min_value > 0.0 and s.max_value / s.min_value > 500.0
			s.custom_minimum_size.y = 22
			UiKit.expand(s)
			var v := UiKit.label("", 13)
			v.custom_minimum_size.x = 62
			v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			s.value_changed.connect(func(x: float) -> void:
				if not _busy:
					inst.model.set_control(c.name, x))
			_live[c.name] = s
			_live[c.name + "#"] = v
			row.add_child(s)
			row.add_child(v)
	add_child(row)


func _process(dt: float) -> void:
	_t += dt
	if _t > 0.15 and is_visible_in_tree():
		_t = 0.0
		refresh()


func refresh() -> void:
	if inst == null or _reads == null or not is_instance_valid(_reads) or sim.graph.get_component(inst.id) != inst:
		return
	_busy = true
	for c: Dictionary in inst.def.controls:
		var w: Variant = _live.get(c.name)
		var v: Variant = inst.model.get_control(c.name)
		if w is CheckButton:
			w.button_pressed = bool(v)
		elif w is HSlider:
			if not w.has_focus() or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				w.set_value_no_signal(float(v))
			(_live[c.name + "#"] as Label).text = Eng.fmt(float(v), c.get("unit", "")) if c.has("unit") else "%d %%" % roundi(float(v) * 100.0)
		elif w is OptionButton:
			var i: int = int(v) if inst.def.id == "selector" else (c.options as Array).find(v)
			if i >= 0 and w.selected != i:
				w.select(i)
	_busy = false
	var ro := inst.model.readouts() if show_values else []
	while _reads.get_child_count() > ro.size() * 2:
		var last := _reads.get_child(_reads.get_child_count() - 1)
		_reads.remove_child(last)
		last.queue_free()
	for k in ro.size():
		if _reads.get_child_count() <= k * 2:
			_reads.add_child(UiKit.label("", 13, UiKit.MUTED))
			var val := UiKit.label("", 13, UiKit.TEXT, "mono")
			val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			val.custom_minimum_size.x = 130
			UiKit.expand(val)
			_reads.add_child(val)
		(_reads.get_child(k * 2) as Label).text = str(ro[k][0])
		(_reads.get_child(k * 2 + 1) as Label).text = str(ro[k][1])
	_health.visible = inst.health != ComponentInstance.Health.OK
	_health.text = inst.health_msg
	_health.add_theme_color_override("font_color", UiKit.RED if inst.is_failed() else UiKit.ORANGE)
	_repair.visible = inst.is_failed()
