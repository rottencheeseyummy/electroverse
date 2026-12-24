class_name MainMenu
extends Control
## Title screen over a live view of the laboratory.

var main: Node
var _side := VBoxContainer.new()
var _panel: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.03, 0.05, 0.09, 0.95), Color(0.03, 0.05, 0.09, 0.72), Color(0.03, 0.05, 0.09, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.32, 0.68])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	shade.texture = gt
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	col.offset_left = 80
	col.offset_right = 400
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 9)
	add_child(col)
	col.add_child(UiKit.label("ELECTROVERSE", 46, UiKit.TEXT, "bold"))
	col.add_child(UiKit.label("Electrical, electronics, IoT and automation laboratory", 15, UiKit.MUTED))
	var gap := Control.new()
	gap.custom_minimum_size.y = 26
	col.add_child(gap)
	var latest := _latest()
	if latest != "":
		var i := SaveSystem.info(latest)
		_button(col, "Continue", "play", func() -> void: main.continue_game(latest), "%s, %s" % ["Career" if latest == Game.SLOT else "Free practice", _when(i)], true)
	_button(col, "New Game", "plus", _new_game)
	_button(col, "Free Practice", "chip", _free)
	_button(col, "Career", "trophy", _career)
	_button(col, "Projects", "project", _projects)
	_button(col, "Settings", "settings", func() -> void: _open("Settings", [SettingsPanel.new()]))
	_button(col, "Quit", "power", func() -> void: main.quit_game())
	_panel = UiKit.panel(_side, Color(UiKit.PANEL, 0.96), Vector2(20, 16), 10)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.anchor_left = 0.0
	_panel.offset_left = 450
	_panel.offset_right = -70
	_panel.offset_top = 80
	_panel.offset_bottom = -80
	_panel.visible = false
	add_child(_panel)
	var v := UiKit.label("Version %s   Virtual simulation. Never copy mains or three-phase wiring from a game to a real installation." % ProjectSettings.get_setting("application/config/version", "1.0"), 12, UiKit.MUTED)
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	v.offset_left = 80
	v.offset_top = -40
	add_child(v)


static func _latest() -> String:
	var best := ""
	var t := ""
	for s: String in [Game.SLOT, Game.SLOT_FREE]:
		if SaveSystem.exists(s):
			var u := str(SaveSystem.info(s).get("saved_at", ""))
			if u > t or best == "":
				t = u
				best = s
	return best


static func _when(i: Dictionary) -> String:
	return str(i.get("saved_at", "")).left(16)


func _button(col: Control, t: String, ic: String, f: Callable, sub := "", prim := false) -> void:
	var b := UiKit.button(t, func() -> void:
		Sfx.ui("click")
		f.call(), ic, sub)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(300, 44)
	b.add_theme_font_size_override("font_size", 18)
	if prim:
		UiKit.primary(b)
	col.add_child(b)
	if sub != "":
		col.add_child(UiKit.label(sub, 12, UiKit.MUTED))


func _open(heading: String, items: Array) -> void:
	UiKit.clear(_side)
	_side.add_child(UiKit.hbox([UiKit.expand(UiKit.label(heading, 22, UiKit.TEXT, "bold")), UiKit.button("", func() -> void: _panel.visible = false, "close")]))
	for i: Control in items:
		_side.add_child(i)
	_panel.visible = true


func _new_game() -> void:
	var items: Array = [UiKit.para("Start the career as a beginner engineering student. You begin with basic tools and unlock electronics, microcontrollers, IoT and industrial automation.", 15, UiKit.TEXT)]
	if SaveSystem.exists(Game.SLOT):
		items.append(UiKit.para("A career is already stored. Starting again replaces it at the next save.", 15, UiKit.ORANGE))
	items.append(UiKit.hbox([UiKit.primary(UiKit.button("Start new career", func() -> void: main.new_game(Game.Mode.CAREER), "play")), UiKit.spacer()]))
	_open("New Game", items)


func _free() -> void:
	var items: Array = [UiKit.para("Sandbox with every part, room and assignment unlocked and unlimited stock. It has its own save slot.", 15, UiKit.TEXT)]
	var row := UiKit.hbox([])
	if SaveSystem.exists(Game.SLOT_FREE):
		row.add_child(UiKit.primary(UiKit.button("Continue practice", func() -> void: main.continue_game(Game.SLOT_FREE), "play")))
	row.add_child(UiKit.button("New practice session", func() -> void: main.new_game(Game.Mode.FREE), "plus"))
	items.append(row)
	_open("Free Practice", items)


func _career() -> void:
	var items: Array = []
	var d := SaveSystem.read(Game.SLOT) if SaveSystem.exists(Game.SLOT) else {}
	var c := Career.new()
	if not d.is_empty():
		c.from_dict(d.get("career", {}))
		items.append(UiKit.label("Level %d  %s, %d XP, %d credits" % [c.level(), c.level_name(), c.xp, c.credits], 16, UiKit.CYAN))
	for l in range(1, 7):
		var done := 0
		var list := MissionRunner.of_level(l)
		for m in list:
			if c.results.has(m.id):
				done += 1
		items.append(UiKit.hbox([UiKit.icon_rect("check" if done == list.size() and done > 0 else ("star" if l <= c.level() else "lock"), 18, UiKit.GREEN if done == list.size() and done > 0 else UiKit.MUTED),
			UiKit.expand(UiKit.label("Level %d  %s" % [l, Career.LEVELS[l - 1]], 16)), UiKit.label("%d of %d assignments" % [done, list.size()], 14, UiKit.MUTED)]))
	if d.is_empty():
		items.append(UiKit.hbox([UiKit.primary(UiKit.button("Start the career", func() -> void: main.new_game(Game.Mode.CAREER), "play")), UiKit.spacer()]))
	else:
		items.append(UiKit.hbox([UiKit.primary(UiKit.button("Continue career", func() -> void: main.continue_game(Game.SLOT), "play")), UiKit.spacer()]))
	_open("Career", items)


func _projects() -> void:
	var items: Array = []
	var any := false
	for s: String in [Game.SLOT, Game.SLOT_FREE]:
		if not SaveSystem.exists(s):
			continue
		var d := SaveSystem.read(s)
		var files: Dictionary = d.get("disk", {}).get("files", {})
		for p: String in files:
			if p.get_extension() in ["project", "circuit", "ino", "py", "ladder"] and not p.begins_with("/Examples"):
				any = true
				items.append(UiKit.hbox([UiKit.icon_rect(FileExplorer.ICONS.get(p.get_extension(), "project"), 16), UiKit.expand(UiKit.label(p, 14)), UiKit.label("Career" if s == Game.SLOT else "Free practice", 13, UiKit.MUTED),
					UiKit.button("Open", func() -> void:
						if main.continue_game(s):
							main.open_computer("projects" if p.ends_with(".project") else FileExplorer.OPENERS[p.get_extension()], null if p.ends_with(".project") else p), "right")]))
	if not any:
		items.append(UiKit.para("No stored projects yet. Save circuits, programs and complete benches on any computer in the building.", 15, UiKit.TEXT))
	var v := UiKit.scroll(UiKit.vbox(items))
	_open("Projects", [UiKit.expand(v, true, true)])


func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("pause") and _panel.visible:
		_panel.visible = false
		get_viewport().set_input_as_handled()
