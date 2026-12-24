class_name ProjectManager
extends OsApp
## Overview of the assignment in progress, stored work and bench snapshots.

const FORMAT := "electroverse-project"

var _body := VBoxContainer.new()


func app_id() -> String:
	return "projects"


func start_size() -> Vector2:
	return Vector2(820, 580)


func build() -> void:
	add_child(UiKit.hbox([UiKit.primary(UiKit.button("Save bench as project", _pick_bench, "save")), UiKit.button("Assignments", func() -> void: _refresh(), "refresh"), UiKit.spacer(),
		UiKit.button("Save game", func() -> void: say("Game saved" if Game.save_game() else "Saving failed", 3), "save")]))
	add_child(UiKit.expand(UiKit.scroll(_body), true, true))
	Game.missions.progress_changed.connect(_refresh)
	Game.disk.changed.connect(func(_p: String) -> void: _refresh())
	_refresh()


func _refresh() -> void:
	UiKit.clear(_body)
	var m := Game.missions.active
	_body.add_child(UiKit.label("Current assignment", 16, UiKit.CYAN, "medium"))
	if m.is_empty():
		_body.add_child(UiKit.para("None. Start one from the journal (%s) or the career desk." % Settings.key_name("journal")))
	else:
		_body.add_child(UiKit.label(m.title, 18, UiKit.TEXT, "bold"))
		_body.add_child(UiKit.para(m.objective))
		for k in Game.missions.state.size():
			_body.add_child(UiKit.hbox([UiKit.icon_rect("check" if Game.missions.state[k].ok else "minus", 15, UiKit.GREEN if Game.missions.state[k].ok else UiKit.MUTED), UiKit.para(m.checks[k].text, 14, UiKit.TEXT)]))
	_body.add_child(UiKit.label("Stored projects", 16, UiKit.CYAN, "medium"))
	var any := false
	for e in Game.disk.list("/Projects"):
		if String(e.path).ends_with(".project"):
			any = true
			_body.add_child(UiKit.hbox([UiKit.icon_rect("project", 16), UiKit.expand(UiKit.label(e.name, 14)), UiKit.button("Restore", func() -> void: _restore_ask(e.path), "upload"),
				UiKit.button("", func() -> void: os.ask("Delete %s" % e.name, "Delete this project? This cannot be undone.", "Delete", func(_t: String) -> void: Game.disk.remove(e.path)), "trash", "Delete")]))
	if not any:
		_body.add_child(UiKit.para("A project stores a complete bench: parts, wires, settings, programs and objects."))
	_body.add_child(UiKit.label("Recent files", 16, UiKit.CYAN, "medium"))
	var files := []
	for p: String in Game.disk.files:
		if Game.disk.files[p].time > 0 and not p.ends_with(".project"):
			files.append(p)
	files.sort_custom(func(a: String, b: String) -> bool: return Game.disk.files[a].time > Game.disk.files[b].time)
	for p: String in files.slice(0, 8):
		var app: String = FileExplorer.OPENERS.get(p.get_extension(), "")
		var b := UiKit.flat(UiKit.button(p, func() -> void: os.launch(app, p) if app != "" else os.launch("files", VirtualDisk.dir_of(p)), FileExplorer.ICONS.get(p.get_extension(), "file")))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_body.add_child(b)


func _pick_bench() -> void:
	var items := []
	for b: Bench in Game.benches.values():
		if not b.sim.graph.components.is_empty():
			items.append(["%s (%d parts)" % [b.title, b.sim.graph.components.size()], func() -> void:
				os.ask("Save project", "Project name", "Save", func(t: String) -> void: store(b, t), b.title.to_lower().replace(" ", "_"))])
	if items.is_empty():
		items = [["All benches are empty", func() -> void: pass]]
	os.context(items, get_global_mouse_position())


func store(b: Bench, nm: String) -> String:
	var d := {"format": FORMAT, "version": 1, "bench": b.id, "kind": b.kind, "data": b.to_dict()}
	var e := Game.disk.write("/Projects/%s.project" % nm.strip_edges(), JSON.stringify(d))
	say(e if e != "" else "Project '%s' saved" % nm, 2 if e != "" else 3)
	return e


func _restore_ask(p: String) -> void:
	var j: Variant = JSON.parse_string(Game.disk.read(p))
	if not j is Dictionary or j.get("format", "") != FORMAT or not Game.benches.has(j.get("bench", "")):
		say("%s is damaged" % p.get_file(), 2)
		return
	var b: Bench = Game.benches[j.bench]
	os.ask("Restore project", "Replace everything on %s with this project?" % b.title, "Restore", func(_t: String) -> void: restore(j))


## Parts are taken from the inventory again, exactly like building by hand.
func restore(d: Dictionary) -> bool:
	var b: Bench = Game.benches[d.bench]
	var need := {}
	for c: Dictionary in d.data.sim.circuit.components:
		need[c.type] = int(need.get(c.type, 0)) + 1
	var have := b._count_types()
	if not Game.unlimited():
		for t: String in need:
			if int(Game.stock.get(t, 0)) + int(have.get(t, 0)) < int(need[t]):
				say("Not enough parts: %s" % ComponentLibrary.get_def(t).display_name, 1)
				return false
	b.clear()
	for t: String in need:
		Game.adjust_stock(t, -int(need[t]))
	for e in b.from_dict(d.data):
		say(e, 1)
	say("Project restored on %s" % b.title, 3)
	return true
