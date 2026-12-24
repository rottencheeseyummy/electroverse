class_name Hud
extends Control
## First-person overlay: crosshair, prompt, objective, notifications, status.

var _prompt := UiKit.label("", 16)
var _prompt_panel: PanelContainer
var _toasts := VBoxContainer.new()
var _mission := MissionPanel.new()
var _status := UiKit.label("", 13, UiKit.MUTED)
var _fps := UiKit.label("", 12, UiKit.MUTED, "mono")
var _bar: PanelContainer
var _xp := ProgressBar.new()
var _level := UiKit.label("", 13)
var _room := UiKit.label("", 14, UiKit.TEXT, "medium")
var fp_visible := true               ## first-person parts (crosshair, prompt)
var player: Player
var facility: Facility
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiKit.theme()
	_prompt_panel = UiKit.panel(_prompt, Color(0.04, 0.07, 0.12, 0.82), Vector2(16, 8), 8)
	_prompt_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt_panel.offset_bottom = -92
	_prompt_panel.visible = false
	add_child(_prompt_panel)
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toasts.offset_right = -16
	_toasts.offset_top = 64
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.z_index = 60
	add_child(_toasts)
	_mission.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_mission.offset_left = 16
	_mission.offset_top = 16
	add_child(_mission)
	_xp.custom_minimum_size = Vector2(120, 8)
	_xp.show_percentage = false
	_xp.max_value = 1.0
	_xp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar = UiKit.panel(UiKit.hbox([_room, VSeparator.new(), _status, VSeparator.new(), _level, _xp], 12), Color(0.04, 0.07, 0.12, 0.74), Vector2(14, 6), 8)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar.offset_left = 16
	_bar.offset_bottom = -16
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	_fps.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_fps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_fps.offset_right = -14
	_fps.offset_bottom = -10
	add_child(_fps)
	Game.notify.connect(toast)


func attach(p: Player, f: Facility) -> void:
	player = p
	facility = f
	p.prompt_changed.connect(func(t: String) -> void:
		_prompt.text = t
		_prompt_panel.visible = t != "" and fp_visible
		_prompt_panel.reset_size())


func set_fp(on: bool) -> void:
	fp_visible = on
	_toasts.offset_right = -16 if on else -345      # keep clear of the inspector
	_toasts.offset_left = _toasts.offset_right
	_bar.visible = on
	_prompt_panel.visible = on and _prompt.text != ""
	queue_redraw()


## compact: the panel shares the screen with the bench or OS interface
func set_mission_visible(on: bool) -> void:
	_mission.allowed = on
	_mission.refresh()


func place_mission(left: float, top: float) -> void:
	_mission.offset_left = left
	_mission.offset_top = top


func toast(text: String, sev: int) -> void:
	for c in _toasts.get_children():
		if c.get_meta("text", "") == text:
			c.set_meta("ttl", 5.0)
			return
	var col: Color = [UiKit.CYAN, UiKit.ORANGE, UiKit.RED, UiKit.GREEN][clampi(sev, 0, 3)]
	var l := UiKit.para(text, 14, UiKit.TEXT)
	l.custom_minimum_size.x = 300
	var p := UiKit.panel(UiKit.hbox([UiKit.icon_rect(["info", "warning", "warning", "check"][clampi(sev, 0, 3)], 18, col), l], 10), Color(0.05, 0.08, 0.14, 0.94), Vector2(12, 9), 7)
	(p.get_theme_stylebox("panel") as StyleBoxFlat).border_color = Color(col, 0.7)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_meta("text", text)
	p.set_meta("ttl", 4.0 + text.length() * 0.035)
	_toasts.add_child(p)
	if _toasts.get_child_count() > 5:
		_toasts.get_child(0).queue_free()
	if sev == 2:
		Sfx.ui("error", -6.0)
	elif sev == 0 or sev == 3:
		Sfx.ui("notify", -8.0)


func _process(dt: float) -> void:
	for c in _toasts.get_children():
		var ttl: float = c.get_meta("ttl") - dt
		c.set_meta("ttl", ttl)
		(c as Control).modulate.a = clampf(ttl * 2.0, 0.0, 1.0)
		if ttl <= 0.0:
			c.queue_free()
	_t += dt
	if _t < 0.3:
		return
	_t = 0.0
	_fps.visible = Settings.get_value("show_fps")
	if _fps.visible:
		_fps.text = "%d fps  %.1f ms sim" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0]
	if facility and player:
		var id := facility.room_at(player.global_position)
		_room.text = facility.rooms[id].name if id != "" else "Outside"
	var live := 0
	var bad := 0
	for b: Bench in Game.benches.values():
		if not b.sim.graph.components.is_empty():
			live += 1
			bad = maxi(bad, b.sim.worst_severity())
	_status.text = "%d active circuit%s%s" % [live, "" if live == 1 else "s", ["", ", warning", ", fault"][bad]]
	_status.add_theme_color_override("font_color", UiKit.MUTED if bad == 0 else UiKit.sev_color(bad))
	_level.text = "Free practice" if Game.mode == Game.Mode.FREE else "Level %d   %d XP   %d credits" % [Game.career.level(), Game.career.xp, Game.career.credits]
	_xp.visible = Game.mode == Game.Mode.CAREER
	_xp.value = Game.career.level_progress()


func _draw() -> void:
	if fp_visible:
		var c := size * 0.5
		var hot := player != null and player.target != null
		draw_circle(c, 2.4, Color(0, 0, 0, 0.55), true, -1.0, true)
		draw_circle(c, 1.7, UiKit.CYAN if hot else Color(1, 1, 1, 0.85), true, -1.0, true)
		if hot:
			draw_arc(c, 9.0, 0, TAU, 32, Color(UiKit.CYAN, 0.7), 1.4, true)
	

func _physics_process(_dt: float) -> void:
	queue_redraw()
