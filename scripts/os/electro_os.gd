class_name ElectroOs
extends Control
## ELECTRO OS: desktop, taskbar, start menu, notifications and windows. The
## instance lives as long as the world, so open work survives leaving the PC.

signal shut_down

const VERSION := "4.2"
const APPS := {
	"code": ["Code Studio", "code"], "designer": ["Circuit Designer", "circuit"], "ladder": ["PLC Studio", "ladder"], "devices": ["Device Manager", "chip"],
	"serial": ["Serial Monitor", "serial"], "dashboard": ["IoT Dashboard", "chart"], "network": ["Network Manager", "router"], "terminal": ["Terminal", "terminal"],
	"docs": ["Documentation", "book"], "projects": ["Project Manager", "project"], "files": ["File Explorer", "folder"], "settings": ["Settings", "settings"],
}
const WALLPAPERS := {"Navy grid": Color("10203a"), "Graphite": Color("1b1f26"), "Teal": Color("0c2a30")}

var desk := Control.new()
var windows := {}                    ## app id -> OsWindow
var active := ""
var _task := HBoxContainer.new()
var _clock := UiKit.label("", 13)
var _net := UiKit.icon_rect("wifi", 16, UiKit.GREEN)
var _toasts := VBoxContainer.new()
var _start: PanelContainer
var _menu := PopupMenu.new()
var _notes: Array[Dictionary] = []
var _note_btn: Button
var _note_panel: PanelContainer
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_build_icons()
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desk.offset_bottom = -44
	desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(desk)
	desk.resized.connect(func() -> void:
		for w: OsWindow in windows.values():
			w.fit())
	_build_taskbar()
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toasts.offset_right = -14
	_toasts.offset_bottom = -56
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)
	add_child(_menu)
	Game.notify.connect(func(t: String, s: int) -> void:
		if is_visible_in_tree():
			toast(t, s, "Lab"))


func _draw() -> void:
	var c: Color = WALLPAPERS.get(Game.os_state.get("wallpaper", "Navy grid"), Color("10203a"))
	draw_rect(Rect2(Vector2.ZERO, size), c)
	var line := Color(1, 1, 1, 0.022)
	for x in range(0, int(size.x), 40):
		draw_line(Vector2(x, 0), Vector2(x, size.y), line)
	for y in range(0, int(size.y), 40):
		draw_line(Vector2(0, y), Vector2(size.x, y), line)
	var f := UiKit.font("bold")
	var at := Vector2(size.x - 330, size.y - 96)
	draw_string(f, at, "ELECTRO OS", HORIZONTAL_ALIGNMENT_RIGHT, 300, 34, Color(1, 1, 1, 0.13))
	draw_string(UiKit.font(), at + Vector2(0, 24), "Engineering workstation %s" % VERSION, HORIZONTAL_ALIGNMENT_RIGHT, 300, 14, Color(1, 1, 1, 0.16))


# --- desktop ------------------------------------------------------------------------

func _build_icons() -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.position = Vector2(18, 18)
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 8)
	add_child(g)
	for id: String in APPS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(104, 84)
		b.icon = UiKit.icon(APPS[id][1])
		b.text = APPS[id][0]
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 34)
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("icon_normal_color", UiKit.CYAN)
		b.add_theme_stylebox_override("normal", UiKit.style(Color.TRANSPARENT, 6, Color.TRANSPARENT, Vector2(4, 9)))
		b.add_theme_stylebox_override("hover", UiKit.style(Color(1, 1, 1, 0.07), 6, Color.TRANSPARENT, Vector2(4, 9)))
		b.add_theme_stylebox_override("pressed", UiKit.style(Color(1, 1, 1, 0.12), 6, Color.TRANSPARENT, Vector2(4, 9)))
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			Sfx.ui("click")
			launch(id))
		b.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				context([["Open", func() -> void: launch(id)], ["Close", func() -> void: close_app(id)] if windows.has(id) else []], ev.global_position)
				b.accept_event())
		g.add_child(b)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		_hide_popups()
		if ev.button_index == MOUSE_BUTTON_RIGHT:
			var items := [["New sketch", func() -> void: launch("code", {"new": "ino"})], ["New circuit", func() -> void: launch("designer", {"new": true})], [],
				["Open terminal", func() -> void: launch("terminal")], []]
			for w: String in WALLPAPERS:
				items.append(["Wallpaper: " + w, func() -> void:
					Game.os_state["wallpaper"] = w
					queue_redraw()])
			context(items, ev.global_position)


## items: [[text, callable], [] = separator]
func context(items: Array, at: Vector2) -> void:
	_menu.clear()
	for c in _menu.id_pressed.get_connections():
		_menu.id_pressed.disconnect(c.callable)
	var calls := {}
	for k in items.size():
		if items[k].is_empty():
			if _menu.item_count > 0:
				_menu.add_separator()
		else:
			_menu.add_item(items[k][0], k)
			calls[k] = items[k][1]
	_menu.id_pressed.connect(func(id: int) -> void: calls[id].call())
	_menu.position = Vector2i(get_viewport().get_screen_transform() * at) if not _menu.is_embedded() else Vector2i(at)
	_menu.reset_size()
	_menu.popup()


# --- taskbar --------------------------------------------------------------------------

func _build_taskbar() -> void:
	var start := UiKit.button("ELECTRO", func() -> void: _toggle_start(), "power")
	start.add_theme_color_override("icon_normal_color", UiKit.CYAN)
	UiKit.expand(_task)
	_task.clip_contents = true
	_note_btn = UiKit.flat(UiKit.button("", func() -> void: _toggle_notes(), "bell", "Notifications"))
	var leave := UiKit.button("Stand up", func() -> void: shut_down.emit(), "exit", "Leave the computer (Escape). Programs keep running.")
	var bar := UiKit.panel(UiKit.hbox([start, VSeparator.new(), _task, _net, _note_btn, _clock, leave], 8), Color("0d1524"), Vector2(8, 5), 0)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -44
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(bar)
	var list := VBoxContainer.new()
	list.add_child(UiKit.hbox([UiKit.icon_rect("user", 18, UiKit.CYAN), UiKit.label("Engineering student", 14, UiKit.TEXT, "medium")]))
	list.add_child(HSeparator.new())
	for id: String in APPS:
		var b := UiKit.flat(UiKit.button(APPS[id][0], func() -> void:
			_hide_popups()
			launch(id), APPS[id][1]))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		list.add_child(b)
	_start = UiKit.panel(list, Color("0f1a2c"), Vector2(10, 10))
	_start.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_start.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_start.offset_left = 8
	_start.offset_bottom = -50
	_start.custom_minimum_size.x = 230
	_start.visible = false
	_start.z_index = 40
	add_child(_start)
	_note_panel = UiKit.panel(null, Color("0f1a2c"), Vector2(12, 10))
	_note_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_note_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_note_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_note_panel.offset_right = -8
	_note_panel.offset_bottom = -50
	_note_panel.custom_minimum_size = Vector2(340, 300)
	_note_panel.visible = false
	_note_panel.z_index = 40
	add_child(_note_panel)


func _toggle_start() -> void:
	_note_panel.visible = false
	_start.visible = not _start.visible
	_start.move_to_front()


func _toggle_notes() -> void:
	_start.visible = false
	_note_panel.visible = not _note_panel.visible
	_note_panel.move_to_front()
	UiKit.clear(_note_panel)
	var l := VBoxContainer.new()
	for k in range(_notes.size() - 1, maxi(_notes.size() - 30, -1), -1):
		var n := _notes[k]
		l.add_child(UiKit.vbox([UiKit.hbox([UiKit.label(n.from, 12, UiKit.CYAN, "medium"), UiKit.label(n.time, 12, UiKit.MUTED)]), UiKit.para(n.text, 13, UiKit.TEXT)], 1))
	if _notes.is_empty():
		l.add_child(UiKit.para("No notifications yet."))
	_note_panel.add_child(UiKit.scroll(l))


func _hide_popups() -> void:
	_start.visible = false
	_note_panel.visible = false


func _refresh_tasks() -> void:
	UiKit.clear(_task)
	for id: String in windows:
		var w: OsWindow = windows[id]
		var b := UiKit.button(APPS[id][0], func() -> void:
			if active == id and w.visible:
				w.minimize()
			else:
				raise(id), APPS[id][1])
		b.toggle_mode = true
		b.set_pressed_no_signal(active == id and w.visible)
		b.add_theme_font_size_override("font_size", 13)
		_task.add_child(b)


# --- windows -----------------------------------------------------------------------------

static func create_app(id: String) -> OsApp:
	match id:
		"code": return CodeStudio.new()
		"designer": return CircuitDesigner.new()
		"ladder": return PlcStudio.new()
		"devices": return DeviceManager.new()
		"serial": return SerialMonitor.new()
		"dashboard": return IotDashboard.new()
		"network": return NetworkManager.new()
		"terminal": return OsTerminal.new()
		"docs": return DocsApp.new()
		"projects": return ProjectManager.new()
		"files": return FileExplorer.new()
		"settings": return SettingsApp.new()
	return null


func launch(id: String, arg: Variant = null) -> OsApp:
	_hide_popups()
	if not APPS.has(id):
		toast("Unknown application '%s'" % id, 2)
		return null
	if not windows.has(id):
		var app := create_app(id)
		app.os = self
		var w := OsWindow.new()
		app.window = w
		w.setup(app)
		desk.add_child(w)
		var area := desk.size if desk.size.x > 10 else Vector2(1600, 856)
		w.size = app.start_size().min(area - Vector2(20, 20))
		var n := windows.size()
		w.position = ((area - w.size) * Vector2(0.62, 0.42) + Vector2(26, 24) * float(n % 6 - 2)).clamp(Vector2(0, 0), (area - w.size).max(Vector2.ZERO)).round()
		windows[id] = w
		w.activated.connect(func() -> void: raise(id) if w.visible else _after_hide(id))
		w.closed.connect(func() -> void:
			windows.erase(id)
			_after_hide(id))
		app.build()
	raise(id)
	var a: OsApp = windows[id].app
	if arg != null:
		a.open_arg(arg)
	return a


func app(id: String) -> OsApp:
	return windows[id].app if windows.has(id) else null


func close_app(id: String) -> void:
	if windows.has(id):
		windows[id].close()


func raise(id: String) -> void:
	var w: OsWindow = windows[id]
	w.visible = true
	if active == id and desk.get_child(-1) == w:
		w.set_active(true)
		_refresh_tasks()
		return
	active = id
	w.move_to_front()
	for k: String in windows:
		windows[k].set_active(k == id)
	_refresh_tasks()


func _after_hide(id: String) -> void:
	if active == id:
		active = ""
		for k in range(desk.get_child_count() - 1, -1, -1):
			var w := desk.get_child(k) as OsWindow
			if w and w.visible and not w.is_queued_for_deletion() and windows.values().has(w):
				raise(windows.find_key(w))
				return
	_refresh_tasks()


func top_window_at(p: Vector2) -> OsWindow:
	for k in range(desk.get_child_count() - 1, -1, -1):
		var w := desk.get_child(k) as OsWindow
		if w and w.visible and w.get_global_rect().has_point(p):
			return w
	return null


# --- notifications ----------------------------------------------------------------------------

func toast(text: String, sev := 0, from := "System") -> void:
	_notes.append({"text": text, "sev": sev, "from": from, "time": Time.get_time_string_from_system().left(5)})
	if _notes.size() > 60:
		_notes.pop_front()
	var col: Color = [UiKit.CYAN, UiKit.ORANGE, UiKit.RED, UiKit.GREEN][clampi(sev, 0, 3)]
	var l := UiKit.para(text, 13, UiKit.TEXT)
	l.custom_minimum_size.x = 290
	var p := UiKit.panel(UiKit.vbox([UiKit.label(from, 12, col, "medium"), l], 2), Color("0f1a2c"), Vector2(12, 8), 6)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_meta("ttl", 4.0 + text.length() * 0.03)
	_toasts.add_child(p)
	_toasts.move_to_front()
	if _toasts.get_child_count() > 4:
		_toasts.get_child(0).queue_free()
	if sev == 2:
		Sfx.ui("error", -8.0)


func _process(dt: float) -> void:
	for c: Control in _toasts.get_children():
		var ttl: float = c.get_meta("ttl") - dt
		c.set_meta("ttl", ttl)
		c.modulate.a = clampf(ttl * 2.0, 0.0, 1.0)
		if ttl <= 0.0:
			c.queue_free()
	_t += dt
	if _t > 0.5:
		_t = 0.0
		_clock.text = Time.get_time_string_from_system().left(5)
		_net.modulate = UiKit.GREEN if Game.dashboard.device.is_online() else UiKit.RED
		_net.tooltip_text = "%s  %s" % [Game.dashboard.device.ssid, Game.dashboard.device.ip]


func _unhandled_key_input(ev: InputEvent) -> void:
	if is_visible_in_tree() and ev.is_action_pressed("pause"):
		if _start.visible or _note_panel.visible:
			_hide_popups()
		else:
			shut_down.emit()
		get_viewport().set_input_as_handled()


## Simple modal question. on_ok receives the typed text (or "" without input).
func ask(heading: String, text: String, ok: String, on_ok: Callable, input: Variant = null) -> void:
	var d := ConfirmationDialog.new()
	d.title = heading
	d.ok_button_text = ok
	d.theme = theme
	var le: LineEdit = null
	if input == null:
		d.dialog_text = text
	else:
		le = LineEdit.new()
		le.text = str(input)
		le.custom_minimum_size.x = 340
		d.add_child(UiKit.vbox([UiKit.label(text, 14, UiKit.MUTED), le]))
		d.register_text_enter(le)
	d.confirmed.connect(func() -> void:
		on_ok.call(le.text if le else "")
		d.queue_free())
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered()
	if le:
		le.grab_focus()
		le.select_all()
