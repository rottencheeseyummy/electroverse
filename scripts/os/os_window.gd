class_name OsWindow
extends PanelContainer
## Desktop window: move by the title bar, resize at the edges, minimise,
## maximise, close.

signal activated
signal closed

const GRIP := 7.0
const MIN_SIZE := Vector2(420, 280)

var app: OsApp
var maximized := false
var _restore := Rect2()
var _title: Label
var _bar: PanelContainer
var _max_btn: Button
var _drag := false
var _resize := Vector2i.ZERO
var _body := MarginContainer.new()


func setup(p_app: OsApp) -> void:
	app = p_app
	mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	add_child(col)
	_title = UiKit.label(app.title(), 14, UiKit.TEXT, "medium")
	_title.clip_text = true
	UiKit.expand(_title)
	var mini := UiKit.flat(UiKit.button("", minimize, "minus", "Minimise"))
	_max_btn = UiKit.flat(UiKit.button("", toggle_max, "maximize", "Maximise"))
	var cl := UiKit.flat(UiKit.button("", close, "close", "Close"))
	_bar = UiKit.panel(UiKit.hbox([UiKit.icon_rect(app.icon(), 16, UiKit.CYAN), _title, mini, _max_btn, cl], 6), UiKit.PANEL2, Vector2(10, 3), 0)
	_bar.gui_input.connect(_bar_input)
	col.add_child(_bar)
	for m in ["left", "right", "bottom"]:
		_body.add_theme_constant_override("margin_" + m, 8)
	_body.add_theme_constant_override("margin_top", 8)
	UiKit.expand(_body, true, true)
	_body.add_child(app)
	UiKit.expand(app, true, true)
	col.add_child(_body)
	set_active(true)


func set_active(on: bool) -> void:
	var s := UiKit.style(UiKit.PANEL, 6, UiKit.CYAN.darkened(0.25) if on else UiKit.LINE, Vector2(1, 1))
	s.shadow_color = Color(0, 0, 0, 0.45 if on else 0.25)
	s.shadow_size = 14 if on else 7
	add_theme_stylebox_override("panel", s)
	_title.add_theme_color_override("font_color", UiKit.TEXT if on else UiKit.MUTED)


func refresh_title() -> void:
	_title.text = app.title()


func minimize() -> void:
	visible = false
	activated.emit()


func toggle_max() -> void:
	maximized = not maximized
	if maximized:
		_restore = Rect2(position, size)
		fit()
	else:
		position = _restore.position
		size = _restore.size
	_max_btn.icon = UiKit.icon("restore" if maximized else "maximize")


func fit() -> void:
	if maximized:
		position = Vector2.ZERO
		size = (get_parent() as Control).size
	else:
		var area := (get_parent() as Control).size
		size = size.min(area)
		position = position.clamp(Vector2(-size.x + 90, 0), area - Vector2(90, 30))


func close() -> void:
	if app.can_close():
		force_close()


func force_close() -> void:
	app.on_close()
	closed.emit()
	queue_free()


func _bar_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.double_click:
			toggle_max()
			_drag = false
		else:
			_drag = ev.pressed and not maximized
		activated.emit()
	elif ev is InputEventMouseMotion and _drag:
		position += ev.relative
		fit()


func _edge(p: Vector2) -> Vector2i:
	if maximized:
		return Vector2i.ZERO
	return Vector2i(-1 if p.x < GRIP else (1 if p.x > size.x - GRIP else 0), 1 if p.y > size.y - GRIP else 0)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_resize = _edge(ev.position) if ev.pressed else Vector2i.ZERO
	elif ev is InputEventMouseMotion:
		if _resize != Vector2i.ZERO:
			var r := Rect2(position, size)
			if _resize.x > 0:
				r.size.x += ev.relative.x
			elif _resize.x < 0:
				var w := maxf(r.size.x - ev.relative.x, MIN_SIZE.x)
				r.position.x += r.size.x - w
				r.size.x = w
			if _resize.y > 0:
				r.size.y += ev.relative.y
			r.size = r.size.max(MIN_SIZE)
			position = r.position
			size = r.size
		else:
			var e := _edge(ev.position)
			mouse_default_cursor_shape = Control.CURSOR_ARROW if e == Vector2i.ZERO else (Control.CURSOR_VSIZE if e.x == 0 else (Control.CURSOR_HSIZE if e.y == 0 else (Control.CURSOR_FDIAGSIZE if e.x > 0 else Control.CURSOR_BDIAGSIZE)))


## Any click inside raises the window, also clicks consumed by child controls.
func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and is_visible_in_tree() and get_global_rect().has_point(ev.global_position):
		var os_ui := app.os
		if os_ui and os_ui.top_window_at(ev.global_position) == self:
			activated.emit()
