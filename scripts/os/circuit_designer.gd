class_name CircuitDesigner
extends OsApp
## Schematic editor. A document is either a live workbench, edited through
## [Bench] with the player's own parts, or a stored design that runs in its own
## CircuitSimulation. Both use the same engine and component models.

const FORMAT := "electroverse-circuit"

var view := SchematicView.new()
var sim: CircuitSimulation
var bench: Bench                     ## null for a stored design
var path := ""
var running := true
var _src := OptionButton.new()
var _parts := PartsPanel.new()
var _inspector := InspectorPanel.new()
var _errors := VBoxContainer.new()
var _run: Button
var _send: Button
var _status := UiKit.label("", 13)
var _undo: Array[Dictionary] = []
var _saved := ""
var _acc := 0.0
var _color := "blue"
var _sources: Array = []


func app_id() -> String:
	return "designer"


func title() -> String:
	return "Circuit Designer  " + (bench.title if bench else (path.get_file() if path != "" else "New design"))


func start_size() -> Vector2:
	return Vector2(1240, 760)


func build() -> void:
	_src.custom_minimum_size.x = 210
	_src.item_selected.connect(_choose_source)
	_run = UiKit.button("Pause", func() -> void: _toggle_run(), "pause")
	_send = UiKit.button("Build on bench", func() -> void: _send_menu(), "send", "Place these parts and wires on a workbench")
	var volts := CheckBox.new()
	volts.text = "Voltages"
	volts.button_pressed = true
	volts.toggled.connect(func(on: bool) -> void: view.show_v = on)
	var amps := CheckBox.new()
	amps.text = "Currents"
	amps.button_pressed = true
	amps.toggled.connect(func(on: bool) -> void: view.show_i = on)
	add_child(UiKit.hbox([_src, UiKit.button("New", func() -> void: new_design(), "plus"), UiKit.button("Open", _open_menu, "folder"), UiKit.button("Save", func() -> void: save(), "save"),
		VSeparator.new(), _run, UiKit.button("", undo, "undo", "Undo"), UiKit.button("", view.rotate_selected, "rotate", "Rotate the selected part"), UiKit.button("", view.delete_selected, "trash", "Delete the selection"),
		UiKit.button("", func() -> void:
			_snapshot()
			view.arrange(true)
			view.fit(), "grid", "Arrange the drawing"), UiKit.button("", view.fit, "search", "Show everything (F)"), VSeparator.new(), volts, amps, UiKit.spacer(), _send]))
	var row := HSplitContainer.new()
	UiKit.expand(row, true, true)
	add_child(row)
	_parts.custom_minimum_size.x = 215
	_parts.show_boards = false
	_parts.picked.connect(func(t: String) -> void:
		if bench:
			var why := bench.accepts(ComponentLibrary.get_def(t))
			if why != "":
				say(why, 1)
				return
		view.start_place(t))
	row.add_child(_parts)
	var row2 := HSplitContainer.new()
	UiKit.expand(row2, true, true)
	row.add_child(row2)
	UiKit.expand(view, true, true)
	row2.add_child(view)
	var side := TabContainer.new()
	side.custom_minimum_size.x = 285
	var a := UiKit.scroll(_inspector)
	a.name = "Part"
	var b := UiKit.scroll(_errors)
	b.name = "Checks"
	side.add_child(a)
	side.add_child(b)
	row2.add_child(side)
	add_child(_status)
	_inspector.remove_requested.connect(_remove)
	_inspector.repair_requested.connect(func(id: String) -> void:
		if bench and not Game.has_stock(sim.graph.get_component(id).def.id):
			say("No replacement in the inventory", 1)
			return
		if bench:
			Game.adjust_stock(sim.graph.get_component(id).def.id, -1)
		sim.graph.get_component(id).repair()
		sim.request_rebuild())
	view.selection_changed.connect(func(id: String, _w: int) -> void: _inspector.show_component(sim, id))
	view.request_add.connect(add_part)
	view.request_connect.connect(connect_pins)
	view.request_remove.connect(_remove)
	view.request_unwire.connect(_unwire)
	view.request_undo_point.connect(_snapshot)
	view.message.connect(func(t: String) -> void: say(t))
	view.context_requested.connect(_context)
	var st: Dictionary = Game.os_state.get("designer", {})
	if st.has("bench") and Game.benches.has(st.bench):
		open_bench(st.bench)
	elif st.get("path", "") != "" and Game.disk.files.has(st.path):
		open_file(st.path)
	else:
		new_design()
	view.resized.connect(view.fit, CONNECT_ONE_SHOT)


func open_arg(arg: Variant) -> void:
	if arg is String:
		if Game.benches.has(arg):
			open_bench(arg)
		else:
			open_file(arg)
	elif arg is Dictionary and arg.has("new"):
		new_design()


# --- documents -------------------------------------------------------------------------

func _show(s: CircuitSimulation) -> void:
	sim = s
	_undo.clear()
	view.show_circuit(s)
	_inspector.show_component(s, "")
	_run.visible = bench == null
	_send.visible = bench == null
	running = true
	_run.text = "Pause"
	_saved = _content()
	_refresh_sources()
	if window:
		window.refresh_title()
	Game.os_state["designer"] = {"bench": bench.id} if bench else {"path": path}


func _refresh_sources() -> void:
	_src.clear()
	_sources.clear()
	for b: Bench in Game.benches.values():
		_src.add_item("Live: " + b.title)
		_sources.append(b.id)
		if b == bench:
			_src.select(_src.item_count - 1)
	_src.add_separator("Stored designs")
	_sources.append(null)
	for e in Game.disk.list("/Circuits") + Game.disk.list("/Examples"):
		if String(e.path).ends_with(".circuit"):
			_src.add_item(e.name)
			_sources.append(e.path)
			if bench == null and e.path == path:
				_src.select(_src.item_count - 1)
	if bench == null and path == "":
		_src.add_item("New design (not saved)")
		_sources.append("")
		_src.select(_src.item_count - 1)


func _choose_source(i: int) -> void:
	var s: Variant = _sources[i]
	if s == null or s == "":
		return
	if Game.benches.has(s):
		_guard(func() -> void: open_bench(s))
	else:
		_guard(func() -> void: open_file(s))


## Asks before unsaved changes are dropped.
func _guard(then: Callable) -> void:
	if bench == null and sim and _content() != _saved and not view.parts().is_empty():
		os.ask("Unsaved design", "The design has changes that are not saved. Continue without saving?", "Discard changes", func(_t: String) -> void: then.call())
		_refresh_sources()
	else:
		then.call()


func open_bench(id: String) -> void:
	bench = Game.benches[id]
	path = ""
	_show(bench.sim)


func new_design() -> void:
	_guard(func() -> void:
		bench = null
		path = ""
		_show(_new_sim()))


static func _new_sim() -> CircuitSimulation:
	var s := CircuitSimulation.new(CircuitGraph.new())
	s.graph.name = "Design"
	s.network = Game.network
	return s


func _content() -> String:
	return JSON.stringify(sim.graph.to_dict()) if sim and bench == null else ""


static func parse_file(text: String) -> Dictionary:
	var j := JSON.new()
	if j.parse(text) != OK or not j.data is Dictionary or j.data.get("format", "") != FORMAT:
		return {}
	return j.data


func open_file(p: String) -> void:
	var d := parse_file(Game.disk.read(p))
	if d.is_empty():
		say("%s is not a circuit file" % p.get_file(), 2)
		return
	bench = null
	path = p
	var s := _new_sim()
	for e in s.from_dict(d):
		say(e, 1)
	s.graph.name = "Design"
	_show(s)


func save() -> void:
	if bench:
		os.ask("Save a copy", "Store the circuit of %s as a design" % bench.title, "Save", func(t: String) -> void: _write(t), "bench_circuit")
	elif path == "" or path.begins_with("/Examples"):
		os.ask("Save design", "File name", "Save", func(t: String) -> void: _write(t), path.get_file().get_basename() if path != "" else "design")
	else:
		_write(path.get_file().get_basename())


func _write(nm: String) -> void:
	var p := "/Circuits/%s.circuit" % nm.strip_edges().trim_suffix(".circuit")
	var d := sim.to_dict()
	d["format"] = FORMAT
	d["version"] = 1
	var e := Game.disk.write(p, JSON.stringify(d))
	if e != "":
		say(e, 2)
		return
	if bench == null:
		path = p
		_saved = _content()
		Game.os_state["designer"] = {"path": path}
	_refresh_sources()
	window.refresh_title()
	say("Saved as %s" % p, 3)


func _open_menu() -> void:
	var items := []
	for e in Game.disk.list("/Circuits") + Game.disk.list("/Examples"):
		if String(e.path).ends_with(".circuit"):
			items.append([String(e.path).trim_prefix("/"), func() -> void: _guard(func() -> void: open_file(e.path))])
	if items.is_empty():
		items = [["No stored designs yet", func() -> void: pass]]
	os.context(items, get_global_mouse_position())


func can_close() -> bool:
	if bench == null and sim and _content() != _saved and not view.parts().is_empty():
		os.ask("Close Circuit Designer", "The design has changes that are not saved.", "Discard and close", func(_t: String) -> void: window.force_close())
		return false
	return true


func on_close() -> void:
	view.show_circuit(null)


# --- editing -------------------------------------------------------------------------------

func _snapshot() -> void:
	if bench:
		return
	_undo.append(sim.to_dict())
	if _undo.size() > 40:
		_undo.pop_front()


func undo() -> void:
	view.select("")
	if bench:
		if bench.undo():
			view.arrange(false)
	elif not _undo.is_empty():
		sim.from_dict(_undo.pop_back())
		view.queue_redraw()


func add_part(type: String, at: Vector2, rot: int) -> void:
	var inst: ComponentInstance
	if bench:
		inst = bench.place_auto(type)
		if inst == null:
			say(bench.last_error, 1)
			return
	else:
		_snapshot()
		inst = sim.graph.add_component(type)
		sim.request_rebuild()
	inst.sch = {"x": at.x, "y": at.y, "rot": rot}
	Sfx.ui("click")
	view.select(inst.id)


func connect_pins(a: String, b: String) -> void:
	var why := ""
	if bench:
		why = bench.connect_wire(a, b, _color)
	else:
		why = sim.graph.why_not_connect(a, b)
		if why == "":
			_snapshot()
			sim.graph.connect_terminals(a, b, _color)
			sim.request_rebuild()
	if why != "":
		say(why, 1)


func _remove(id: String) -> void:
	if bench:
		bench.remove(id)
	else:
		_snapshot()
		sim.graph.remove_component(id)
		sim.request_rebuild()
	view.select("")


func _unwire(uid: int) -> void:
	if bench:
		bench.remove_wire(uid)
	else:
		_snapshot()
		sim.graph.remove_connection(uid)
		sim.request_rebuild()


func _context(at: Vector2) -> void:
	var items := []
	if view.selected != "":
		items = [["Rotate", view.rotate_selected], ["Delete %s" % view.selected, view.delete_selected]]
	elif view.wire >= 0:
		items = [["Delete wire", view.delete_selected]]
	else:
		items = [["Show everything", view.fit]]
		for c: String in CircuitGraph.WIRE_COLORS:
			items.append(["Draw wires in " + c, func() -> void: _color = c])
	os.context(items, at)


## Places the design on a real bench: same parts, same connections.
func _send_menu() -> void:
	var items := []
	for b: Bench in Game.benches.values():
		items.append([b.title, func() -> void: build_on(b)])
	os.context(items, get_global_mouse_position())


func build_on(b: Bench) -> bool:
	for c in view.parts():
		var why := b.accepts(c.def)
		if why != "":
			say("%s: %s" % [b.title, why], 1)
			return false
	var ids := {}
	for c in view.parts():
		var n := b.place_auto(c.def.id, c.params.duplicate())
		if n == null:
			say("%s: %s" % [c.id, b.last_error], 2)
			return false
		n.sch = c.sch.duplicate()
		ids[c.id] = n.id
	for w in sim.graph.connections:
		if ids.has(CircuitGraph.key_component(w.a)) and ids.has(CircuitGraph.key_component(w.b)):
			b.connect_wire(ids[CircuitGraph.key_component(w.a)] + "." + CircuitGraph.key_pin(w.a), ids[CircuitGraph.key_component(w.b)] + "." + CircuitGraph.key_pin(w.b), w.color)
	say("%d parts were placed on %s" % [ids.size(), b.title], 3)
	open_bench(b.id)
	return true


# --- simulation ------------------------------------------------------------------------------

func _toggle_run() -> void:
	running = not running
	_run.text = "Pause" if running else "Run"
	_run.icon = UiKit.icon("pause" if running else "play")


func _process(dt: float) -> void:
	if sim == null:
		return
	if bench == null and running and Game.running:
		_acc = minf(_acc + dt, 0.05)
		while _acc >= 1.0 / 60.0:
			_acc -= 1.0 / 60.0
			sim.tick(1.0 / 60.0)
	if Engine.get_process_frames() % 20 == 0 and is_visible_in_tree():
		_refresh_status()


func _refresh_status() -> void:
	var sev := sim.worst_severity()
	_status.text = "%d parts, %d nodes. %s" % [view.parts().size(), sim.graph.nets().size(), "Paused" if bench == null and not running else (sim.faults[0].msg if not sim.faults.is_empty() else "Simulation running, no faults")]
	_status.add_theme_color_override("font_color", UiKit.MUTED if sev == 0 else UiKit.sev_color(sev))
	if _errors.is_visible_in_tree():
		UiKit.clear(_errors)
		var d := sim.diagnose()
		if d.is_empty():
			_errors.add_child(UiKit.para("No open terminals and no faults."))
		for x in d:
			_errors.add_child(UiKit.hbox([UiKit.icon_rect("warning" if x.sev > 0 else "info", 15, UiKit.sev_color(x.sev)), UiKit.para(x.msg, 13, UiKit.TEXT)]))
