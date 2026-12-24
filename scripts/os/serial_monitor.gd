class_name SerialMonitor
extends OsApp
## Shows the bytes a simulated board really sends. The baud rate must match the
## one given to Serial.begin(), otherwise the text arrives garbled, as on a
## real UART.

const BAUDS := [300, 1200, 9600, 19200, 38400, 57600, 74880, 115200]

var picker := BoardPicker.new()
var _text := TextEdit.new()
var _baud := OptionButton.new()
var _stamp := CheckBox.new()
var _scroll := CheckBox.new()
var _ending := OptionButton.new()
var _input := LineEdit.new()
var _state := UiKit.label("", 13, UiKit.MUTED)
var _model: McuModel
var _line_start := true
var _t := 0.0
var _pending := ""


func app_id() -> String:
	return "serial"


func start_size() -> Vector2:
	return Vector2(760, 500)


func build() -> void:
	for b: int in BAUDS:
		_baud.add_item("%d baud" % b)
	_baud.select(maxi(BAUDS.find(int(Game.os_state.get("baud", 9600))), 0))
	_baud.item_selected.connect(func(i: int) -> void:
		Game.os_state["baud"] = BAUDS[i]
		clear())
	_stamp.text = "Timestamps"
	_scroll.text = "Autoscroll"
	_scroll.button_pressed = true
	add_child(UiKit.hbox([UiKit.expand(picker), _baud, _stamp, _scroll, UiKit.button("Clear", clear, "trash")]))
	_text.editable = false
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.add_theme_font_override("font", UiKit.font("mono"))
	_text.add_theme_font_size_override("font_size", 14)
	_text.add_theme_color_override("font_readonly_color", UiKit.TEXT)
	UiKit.expand(_text, true, true)
	add_child(_text)
	for e in ["No line ending", "Newline", "Carriage return", "Both"]:
		_ending.add_item(e)
	_ending.select(1)
	_input.placeholder_text = "Send to the board"
	UiKit.expand(_input)
	_input.text_submitted.connect(func(_t2: String) -> void: send())
	add_child(UiKit.hbox([_input, _ending, UiKit.button("Send", send, "send")]))
	add_child(_state)
	picker.board_changed.connect(_attach)
	picker.refresh()
	_attach(picker.board())


func open_arg(arg: Variant) -> void:
	if arg is String:
		Game.os_state["port"] = arg
		picker.refresh()


func baud() -> int:
	return BAUDS[_baud.selected]


func text() -> String:
	return _text.text


func _attach(b: Dictionary) -> void:
	var m: McuModel = b.get("model")
	if m == _model:
		return
	if _model and _model.serial_output.is_connected(_on_output):
		_model.serial_output.disconnect(_on_output)
	_model = m
	clear()
	if m:
		m.serial_output.connect(_on_output)
		_on_output(m.serial_text.right(4000))


func clear() -> void:
	_text.text = ""
	_line_start = true


func _on_output(s: String) -> void:
	_pending += s
	if _pending.length() > 20000:
		_pending = _pending.right(8000)


func _flush() -> void:
	if _pending == "":
		return
	var s := _pending
	_pending = ""
	if _model and _model.serial_baud > 0 and _model.serial_baud != baud():
		s = garble(s, _model.serial_baud, baud())
	var out := ""
	if _stamp.button_pressed:
		for ch in s:
			if _line_start:
				out += "%s  " % _clock()
				_line_start = false
			out += ch
			if ch == "\n":
				_line_start = true
	else:
		out = s
		_line_start = s.ends_with("\n")
	var v := _text.scroll_vertical
	_text.text = (_text.text + out.replace("\r", "")).right(24000)
	if _scroll.button_pressed:
		_text.scroll_vertical = _text.get_line_count()
		_text.set_caret_line(_text.get_line_count() - 1)
	else:
		_text.scroll_vertical = v


func _clock() -> String:
	var t := _model.now() if _model else 0.0
	return "%02d:%02d:%06.3f" % [int(t / 3600.0), int(t / 60.0) % 60, fmod(t, 60.0)]


## What a receiver with a wrong bit time samples: every byte is re-read from
## the transmitted bit stream (8N1) at the other rate.
static func garble(s: String, tx: int, rx: int) -> String:
	var bits := PackedByteArray()
	for b in s.to_utf8_buffer():
		bits.append(0)
		for k in 8:
			bits.append((b >> k) & 1)
		bits.append(1)
	var out := ""
	var r := float(tx) / rx
	var pos := 0.0
	while pos < bits.size() and out.length() < 2000:
		if bits[int(pos)] == 1:
			pos += r * 0.5
			continue
		var v := 0
		for k in 8:
			var at := int(pos + r * (k + 1.5))
			if at >= bits.size() or bits[at] == 1:
				v |= 1 << k
		out += char(v) if v >= 32 and v < 127 else ("\n" if v == 10 else "\u25a1")
		pos += r * 9.5
	return out


func send() -> void:
	if _model == null:
		say("No board connected", 1)
		return
	if not _model.powered:
		say("The board has no power", 1)
		return
	_model.serial_send(_input.text + ["", "\n", "\r", "\r\n"][_ending.selected])
	_input.clear()


func _process(dt: float) -> void:
	_t += dt
	if _t < 0.05:
		return
	_t = 0.0
	_flush()
	var s := "No device"
	var c := UiKit.MUTED
	if _model:
		if not _model.powered:
			s = "Connected, board without power"
			c = UiKit.ORANGE
		elif _model.serial_baud == 0:
			s = "Connected, the program has not called Serial.begin()" if _model.program and _model.program.language == "arduino" else "Connected"
		elif _model.serial_baud != baud():
			s = "Connected, but the board sends at a different baud rate than selected"
			c = UiKit.ORANGE
		else:
			s = "Connected at %d baud" % _model.serial_baud
			c = UiKit.GREEN
	_state.text = s
	_state.add_theme_color_override("font_color", c)


func on_close() -> void:
	_attach({})
