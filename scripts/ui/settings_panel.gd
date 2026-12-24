class_name SettingsPanel
extends TabContainer
## All preferences. Used by the main menu, the pause menu and ELECTRO OS.

var _wait_action := ""
var _bind_btns := {}
var _note := UiKit.para("", 13, UiKit.ORANGE)


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page("Display", [
		_option("Resolution", "resolution", Settings.RESOLUTIONS, true), _check("Fullscreen", "fullscreen"), _check("VSync", "vsync"),
		_option("Frame limit", "max_fps", ["Unlimited", "30", "60", "120", "144"], false, [0, 30, 60, 120, 144]),
		_option("Graphics quality", "quality", Settings.QUALITY), _option("Shadow quality", "shadows", ["Off", "Medium", "High", "Ultra"]),
		_slider("UI scale", "ui_scale", 0.7, 1.6, 0.05, "%d %%", 100.0), _slider("Field of view", "fov", 55, 100, 1, "%d°"), _check("Show frame rate", "show_fps")])
	_page("Controls", [_slider("Mouse sensitivity", "sensitivity", 0.03, 0.8, 0.01, "%.2f"), _check("Invert vertical look", "invert_y"), _check("Head movement", "head_bob")] + _bindings())
	_page("Sound", [_slider("Master volume", "vol_master", 0, 1, 0.01, "%d %%", 100.0), _slider("Equipment and effects", "vol_sfx", 0, 1, 0.01, "%d %%", 100.0),
		_slider("Room ambience", "vol_ambience", 0, 1, 0.01, "%d %%", 100.0), _slider("Interface", "vol_ui", 0, 1, 0.01, "%d %%", 100.0)])
	_page("Learning", [_check("Show live values in the bench inspector", "wire_values"),
		UiKit.para("Switch this off in career mode to rely on the multimeter and the oscilloscope alone."), UiKit.button("Restore all defaults", _reset, "refresh")])


func _page(nm: String, rows: Array) -> void:
	var v := UiKit.vbox(rows, 9)
	var s := UiKit.scroll(v)
	s.name = nm
	add_child(s)


func _row(text: String, c: Control) -> Control:
	var l := UiKit.label(text, 14)
	l.custom_minimum_size.x = 230
	return UiKit.hbox([l, c], 14)


func _check(text: String, key: String) -> Control:
	var c := CheckButton.new()
	c.button_pressed = Settings.get_value(key)
	c.toggled.connect(func(on: bool) -> void: Settings.set_value(key, on))
	return _row(text, c)


func _option(text: String, key: String, names: Array, by_text := false, vals: Array = []) -> Control:
	var o := OptionButton.new()
	o.custom_minimum_size.x = 200
	for k in names.size():
		o.add_item(names[k])
		var v: Variant = names[k] if by_text else (vals[k] if not vals.is_empty() else k)
		o.set_item_metadata(k, v)
		if v == Settings.get_value(key):
			o.select(k)
	o.item_selected.connect(func(i: int) -> void: Settings.set_value(key, o.get_item_metadata(i)))
	return _row(text, o)


func _slider(text: String, key: String, lo: float, hi: float, step: float, f: String, mul := 1.0) -> Control:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = Settings.get_value(key)
	s.custom_minimum_size = Vector2(220, 24)
	var l := UiKit.label(f % (s.value * mul), 14, UiKit.MUTED)
	s.value_changed.connect(func(v: float) -> void:
		l.text = f % (v * mul)
		if key != "ui_scale":
			Settings.set_value(key, v))
	s.drag_ended.connect(func(_c: bool) -> void: Settings.set_value(key, s.value))
	return _row(text, UiKit.hbox([s, l], 12))


func _bindings() -> Array:
	var out: Array = [UiKit.label("Key bindings", 15, UiKit.CYAN, "medium"), _note]
	for a: String in Settings.ACTIONS:
		var b := Button.new()
		b.custom_minimum_size.x = 170
		b.text = Settings.key_name(a)
		b.pressed.connect(func() -> void:
			_wait_action = a
			b.text = "Press a key ..."
			b.release_focus())
		_bind_btns[a] = b
		out.append(_row(Settings.ACTIONS[a][0], b))
	return out


func _input(ev: InputEvent) -> void:
	if _wait_action == "" or not is_visible_in_tree():
		return
	var code := 0
	if ev is InputEventKey and ev.pressed:
		code = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
	elif ev is InputEventMouseButton and ev.pressed:
		code = -int(ev.button_index)
	else:
		return
	get_viewport().set_input_as_handled()
	if code != KEY_ESCAPE or _wait_action == "pause":
		_note.text = Settings.rebind(_wait_action, code)
	_wait_action = ""
	for a: String in _bind_btns:
		_bind_btns[a].text = Settings.key_name(a)


func _reset() -> void:
	Settings.reset()
	for c in get_children():
		c.queue_free()
		remove_child(c)
	_bind_btns.clear()
	_note = UiKit.para("", 13, UiKit.ORANGE)
	_ready()
