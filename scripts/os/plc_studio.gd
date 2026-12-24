class_name PlcStudio
extends OsApp
## Ladder editor, download tool and online monitor for the PLCs in the workshop.

const TOOLS := [["NO", "─┤ ├─", "Normally open contact"], ["NC", "─┤/├─", "Normally closed contact"], ["RISE", "─┤↑├─", "Rising edge contact"], ["WIRE", "────", "Connection"],
	["COIL", "─( )─", "Coil"], ["SET", "─(S)─", "Set (latch)"], ["RESET", "─(R)─", "Reset (unlatch)"], ["TON", "TON", "On-delay timer"], ["TOF", "TOF", "Off-delay timer"],
	["CTU", "CTU", "Count up"], ["CTD", "CTD", "Count down"], ["RES", "RES", "Reset timer or counter"]]

var view := LadderView.new()
var path := ""
var _plc := OptionButton.new()
var _keys: Array[String] = []
var _addr := LineEdit.new()
var _preset := LineEdit.new()
var _comment := LineEdit.new()
var _safety := LineEdit.new()
var _run: Button
var _state := UiKit.label("", 13)
var _issues := UiKit.para("", 13, UiKit.ORANGE)
var _monitor := CheckButton.new()
var _dirty := false                  ## differs from the program in the PLC
var _t := 0.0


func app_id() -> String:
	return "ladder"


func title() -> String:
	return "PLC Studio  " + (path.get_file() if path != "" else "New program")


func start_size() -> Vector2:
	return Vector2(1080, 700)


func build() -> void:
	_plc.custom_minimum_size.x = 210
	_plc.item_selected.connect(func(_i: int) -> void: Game.os_state["plc"] = _keys[_plc.selected] if not _keys.is_empty() else "")
	_run = UiKit.button("Run", func() -> void: toggle_run(), "play")
	_monitor.text = "Monitor"
	_monitor.button_pressed = true
	add_child(UiKit.hbox([UiKit.button("New", new_program, "plus"), UiKit.button("Open", _open_menu, "folder"), UiKit.button("Save", save, "save"), VSeparator.new(), UiKit.expand(_plc),
		UiKit.button("Upload from PLC", read_plc, "down"), UiKit.primary(UiKit.button("Download to PLC", func() -> void: download(), "upload")), _run, _monitor]))
	var tools := HFlowContainer.new()
	for t: Array in TOOLS:
		var b := UiKit.button(t[1], func() -> void: insert(t[0]), "", t[2])
		b.add_theme_font_override("font", UiKit.font("mono"))
		tools.add_child(b)
	tools.add_child(VSeparator.new())
	tools.add_child(UiKit.button("Clear cell", func() -> void: view.put(""), "minus"))
	tools.add_child(UiKit.button("Add rung", add_rung, "plus"))
	tools.add_child(UiKit.button("Delete rung", delete_rung, "trash"))
	add_child(tools)
	_addr.custom_minimum_size.x = 80
	_addr.placeholder_text = "I0"
	_addr.text_submitted.connect(func(_x: String) -> void: apply_cell())
	_preset.custom_minimum_size.x = 80
	_preset.placeholder_text = "seconds"
	_preset.text_submitted.connect(func(_x: String) -> void: apply_cell())
	_safety.custom_minimum_size.x = 70
	_safety.placeholder_text = "none"
	_safety.tooltip_text = "This input must be TRUE, otherwise every output is forced off, whatever the rungs say."
	_safety.text_changed.connect(func(t: String) -> void:
		view.prog.safety_input = t.strip_edges().to_upper()
		_on_edit())
	UiKit.expand(_comment)
	_comment.placeholder_text = "Rung comment"
	_comment.text_changed.connect(func(t: String) -> void:
		if view.sel_rung < view.prog.rungs.size():
			view.prog.rungs[view.sel_rung].comment = t
			view.queue_redraw())
	add_child(UiKit.hbox([UiKit.label("Address", 13, UiKit.MUTED), _addr, UiKit.label("Preset", 13, UiKit.MUTED), _preset, UiKit.button("Apply", apply_cell, "check"), _comment, UiKit.label("Safety input", 13, UiKit.MUTED), _safety]))
	add_child(UiKit.expand(UiKit.scroll(view), true, true))
	add_child(UiKit.para("I0-I7 inputs, Q0-Q5 outputs, M0-M63 internal relays, T0-T15 timers, C0-C15 counters. Click between two rows to join a parallel branch.", 12))
	add_child(_issues)
	add_child(_state)
	view.edited.connect(_on_edit)
	view.cell_selected.connect(_load_cell)
	_refresh_plcs()
	var st: Dictionary = Game.os_state.get("ladder", {})
	path = st.get("path", "")
	if st.has("program"):
		_set_program(LadderProgram.from_dict(st.program))
	elif not plc().is_empty() and not (plc().model as PlcModel).program.rungs.is_empty():
		read_plc()
	else:
		new_program()


func open_arg(arg: Variant) -> void:
	if arg is String:
		open_file(arg)


# --- PLC access ----------------------------------------------------------------------------

func _refresh_plcs() -> void:
	var keys: Array[String] = []
	var names := PackedStringArray()
	for b: Bench in Game.benches.values():
		for i in b.sim.graph.of_model("plc"):
			keys.append(b.id + "/" + i.id)
			names.append("%s  %s" % [i.id, b.title])
	if keys == _keys and _plc.item_count > 0:
		return
	_keys = keys
	_plc.clear()
	for n in names:
		_plc.add_item(n)
	if keys.is_empty():
		_plc.add_item("No PLC installed")
	else:
		_plc.select(maxi(keys.find(Game.os_state.get("plc", "")), 0))


## {bench, inst, model} of the selected controller, or {}.
func plc() -> Dictionary:
	_refresh_plcs()
	if _keys.is_empty():
		return {}
	var k: String = _keys[clampi(_plc.selected, 0, _keys.size() - 1)]
	var b: Bench = Game.benches[k.get_slice("/", 0)]
	var i := b.sim.graph.get_component(k.get_slice("/", 1))
	return {"bench": b, "inst": i, "model": i.model} if i else {}


func download() -> bool:
	var p := plc()
	if p.is_empty():
		say("Install a PLC on the control cabinet first", 1)
		return false
	if not p.model.powered:
		say("%s has no 24 V supply, the download failed" % p.inst.id, 2)
		return false
	var was: bool = p.model.running
	p.model.set_control("run", false)
	var issues: Array[Dictionary] = p.model.load_program(view.prog)
	_show_issues(issues)
	if issues.any(func(x: Dictionary) -> bool: return not String(x.msg).begins_with("Double coil")):
		say("The program has errors. The PLC stays in STOP.", 2)
		return false
	p.model.set_control("run", was)
	_dirty = false
	say("Program downloaded to %s%s" % [p.inst.id, "" if was else ". Press Run to start it."], 3)
	return true


func toggle_run() -> void:
	var p := plc()
	if p.is_empty():
		say("No PLC installed", 1)
		return
	p.model.set_control("run", not p.model.running)


func read_plc() -> void:
	var p := plc()
	if p.is_empty():
		say("No PLC installed", 1)
		return
	path = ""
	_set_program(LadderProgram.from_dict(p.model.program.to_dict()))
	_dirty = false


# --- program and files --------------------------------------------------------------------------

func _set_program(p: LadderProgram) -> void:
	if p.rungs.is_empty():
		p.add_rung("New rung")
	view.set_program(p)
	_safety.text = p.safety_input
	_load_cell()
	_on_edit()
	if window:
		window.refresh_title()


func new_program() -> void:
	path = ""
	_set_program(LadderProgram.new())


func open_file(p: String) -> void:
	var j: Variant = JSON.parse_string(Game.disk.read(p))
	if not j is Dictionary or not j.has("rungs"):
		say("%s is not a ladder program" % p.get_file(), 2)
		return
	path = p if not p.begins_with("/Examples") else ""
	_set_program(LadderProgram.from_dict(j))


func _open_menu() -> void:
	var items := [["Start/stop example", func() -> void:
		path = ""
		_set_program(LadderProgram.example_start_stop())]]
	for e in Game.disk.list("/PLC") + Game.disk.list("/Examples"):
		if String(e.path).ends_with(".ladder"):
			items.append([String(e.path).trim_prefix("/"), func() -> void: open_file(e.path)])
	os.context(items, get_global_mouse_position())


func save() -> void:
	if path == "":
		os.ask("Save program", "File name", "Save", func(t: String) -> void: _write("/PLC/%s.ladder" % t.strip_edges().trim_suffix(".ladder")), "program")
	else:
		_write(path)


func _write(p: String) -> void:
	var e := Game.disk.write(p, JSON.stringify(view.prog.to_dict(), "  "))
	if e != "":
		say(e, 2)
		return
	path = p
	_on_edit()
	window.refresh_title()
	say("Saved as %s" % p, 3)


# --- editing ---------------------------------------------------------------------------------------

func insert(type: String) -> void:
	var a := _addr.text.strip_edges().to_upper()
	if type != "WIRE" and not LadderProgram.valid_address(a):
		a = {"NO": "I0", "NC": "I1", "RISE": "I0", "COIL": "Q0", "SET": "M0", "RESET": "M0", "TON": "T0", "TOF": "T0", "CTU": "C0", "CTD": "C0", "RES": "C0"}[type]
	var ok: String = {"TON": "T", "TOF": "T", "CTU": "C", "CTD": "C"}.get(type, "")
	if ok != "" and a[0] != ok:
		a = ok + "0"
	if type in ["COIL", "SET", "RESET"] and not a[0] in ["Q", "M"]:
		a = "Q0"
	view.put(type, a if type != "WIRE" else "", maxf(_preset.text.to_float(), 1.0) if type in ["TON", "TOF", "CTU", "CTD"] else 0.0)


func apply_cell() -> void:
	var c := view.current_cell()
	if c.is_empty() or c.t == "WIRE":
		return
	var a := _addr.text.strip_edges().to_upper()
	if not LadderProgram.valid_address(a):
		say("'%s' is not a valid address" % a, 1)
		return
	c.a = a
	if c.t in ["TON", "TOF", "CTU", "CTD"]:
		c.p = maxf(_preset.text.to_float(), 0.1 if c.t in ["TON", "TOF"] else 1.0)
	_on_edit()
	view.queue_redraw()


func add_rung() -> void:
	view.prog.rungs.insert(mini(view.sel_rung + 1, view.prog.rungs.size()), {"comment": "", "cells": {}, "links": {}})
	view.sel_rung = mini(view.sel_rung + 1, view.prog.rungs.size() - 1)
	view.sel = Vector2i.ZERO
	view.relayout()
	_load_cell()
	_on_edit()


func delete_rung() -> void:
	view.prog.rungs.remove_at(view.sel_rung)
	if view.prog.rungs.is_empty():
		view.prog.add_rung("")
	view.sel_rung = mini(view.sel_rung, view.prog.rungs.size() - 1)
	view.sel = Vector2i.ZERO
	view.relayout()
	_load_cell()
	_on_edit()


func _load_cell() -> void:
	var c := view.current_cell()
	if not c.is_empty() and c.t != "WIRE":
		_addr.text = c.a
		_preset.text = String.num(c.p, 1) if c.p > 0.0 else ""
	if view.sel_rung < view.prog.rungs.size() and not _comment.has_focus():
		_comment.text = view.prog.rungs[view.sel_rung].comment


func _on_edit() -> void:
	_dirty = true
	Game.os_state["ladder"] = {"path": path, "program": view.prog.to_dict()}
	_show_issues(view.prog.validate())


func _show_issues(list: Array[Dictionary]) -> void:
	var t := PackedStringArray()
	for i in list.slice(0, 4):
		t.append("Rung %d: %s" % [i.rung + 1, i.msg])
	_issues.text = "\n".join(t)
	_issues.visible = not t.is_empty()


func _process(dt: float) -> void:
	_t += dt
	if _t < 0.1 or not is_visible_in_tree():
		return
	_t = 0.0
	var p := plc()
	var on: bool = not p.is_empty() and p.model.running and p.model.powered
	_run.text = "Stop" if on else "Run"
	_run.icon = UiKit.icon("stop" if on else "play")
	view.live = p.model.program if on and _monitor.button_pressed and not _dirty else null
	view.queue_redraw()
	if p.is_empty():
		_state.text = "Offline. Place a PLC on the control cabinet to test the program."
	elif not p.model.powered:
		_state.text = "%s: no 24 V supply" % p.inst.id
	else:
		var r: Array = p.model.readouts()
		_state.text = "%s: %s   inputs %s   outputs %s%s" % [p.inst.id, "RUN" if on else "STOP", r[-3][1], r[-2][1], "   (editor differs from the PLC)" if _dirty else ""]
	_state.add_theme_color_override("font_color", UiKit.GREEN if on else UiKit.ORANGE)
