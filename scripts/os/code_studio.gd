class_name CodeStudio
extends OsApp
## Source editor, compiler front end and uploader for the simulated boards.

const NEW_INO := "const int ledPin = 13;\n\nvoid setup() {\n  pinMode(ledPin, OUTPUT);\n  Serial.begin(9600);\n}\n\nvoid loop() {\n  digitalWrite(ledPin, HIGH);\n  delay(500);\n  digitalWrite(ledPin, LOW);\n  delay(500);\n}\n"
const NEW_PY := "from machine import Pin\nimport time\n\nled = Pin(2, Pin.OUT)\n\nwhile True:\n    led.value(1)\n    time.sleep(0.5)\n    led.value(0)\n    time.sleep(0.5)\n"

var picker := BoardPicker.new()
var edit := CodeEdit.new()
var _tabs := TabBar.new()
var _files := Tree.new()
var _out := RichTextLabel.new()
var _state := UiKit.label("", 12, UiKit.MUTED)
var _pos := UiKit.label("", 12, UiKit.MUTED, "mono")
var _paths: Array[String] = []
var _docs := {}                      ## path -> {text, saved, line}
var _cur := ""
var _marks := {}                     ## path -> [{line, msg, sev}]
var _loading := false
var _t := 0.0
var _live := 0.0
var _hint := PopupPanel.new()


func app_id() -> String:
	return "code"


func start_size() -> Vector2:
	return Vector2(1120, 720)


func title() -> String:
	return "Code Studio" + ("  %s%s" % [_cur.get_file(), " •" if is_dirty(_cur) else ""] if _cur != "" else "")


func build() -> void:
	var verify := UiKit.button("Verify", func() -> void: do_compile(), "check", "Compile without uploading (Ctrl+R)")
	var up := UiKit.primary(UiKit.button("Upload", func() -> void: do_upload(), "upload", "Compile and flash the board (Ctrl+U)"))
	add_child(UiKit.hbox([UiKit.button("New", func() -> void: _new_menu(), "plus"), UiKit.button("Save", func() -> void: save(), "save", "Ctrl+S"),
		VSeparator.new(), verify, up, UiKit.expand(picker), UiKit.button("Reset", func() -> void: _reset_board(), "refresh", "Press the reset button of the board"),
		UiKit.button("Serial Monitor", func() -> void: os.launch("serial"), "serial")]))
	var split := HSplitContainer.new()
	UiKit.expand(split, true, true)
	add_child(split)
	_files.hide_root = true
	_files.custom_minimum_size.x = 190
	_files.item_activated.connect(_open_selected)
	_files.item_selected.connect(_open_selected)
	split.add_child(_files)
	var v := VSplitContainer.new()
	UiKit.expand(v, true, true)
	split.add_child(v)
	var top := VBoxContainer.new()
	UiKit.expand(top, true, true)
	_tabs.tab_close_display_policy = TabBar.CLOSE_BUTTON_SHOW_ACTIVE_ONLY
	_tabs.tab_changed.connect(func(i: int) -> void:
		if not _loading and i >= 0:
			_show(_paths[i]))
	_tabs.tab_close_pressed.connect(_close_tab)
	top.add_child(_tabs)
	_setup_edit()
	top.add_child(edit)
	v.add_child(top)
	_out.bbcode_enabled = true
	_out.selection_enabled = true
	_out.scroll_following = true
	_out.custom_minimum_size.y = 120
	_out.add_theme_stylebox_override("normal", UiKit.style(UiKit.BG, 5, UiKit.LINE, Vector2(10, 8)))
	_out.add_theme_font_override("normal_font", UiKit.font("mono"))
	_out.add_theme_font_size_override("normal_font_size", 13)
	_out.meta_clicked.connect(func(m: Variant) -> void: _goto(str(m)))
	v.add_child(_out)
	add_child(UiKit.hbox([UiKit.expand(_state), _pos]))
	Game.disk.changed.connect(func(_p: String) -> void: _list_files())
	_list_files()
	var st: Dictionary = Game.os_state.get("code", {})
	for p: String in st.get("open", []):
		if Game.disk.files.has(p) or st.get("drafts", {}).has(p):
			_open(p, st.get("drafts", {}).get(p, Game.disk.read(p)))
	if _paths.is_empty():
		if Game.disk.files.has("/Projects/blink.ino"):
			open_path("/Projects/blink.ino")
		else:
			new_file("blink.ino")
	elif st.get("current", "") in _paths:
		_show(st.current)
	print_line("ELECTRO toolchain ready. Arduino C++ subset and MicroPython subset, see Documentation.", "9aa8bf")


func _setup_edit() -> void:
	UiKit.expand(edit, true, true)
	edit.add_theme_font_override("font", UiKit.font("mono"))
	edit.add_theme_font_size_override("font_size", 15)
	edit.gutters_draw_line_numbers = true
	edit.gutters_draw_breakpoints_gutter = false
	edit.draw_tabs = true
	edit.highlight_current_line = true
	edit.highlight_all_occurrences = true
	edit.auto_brace_completion_enabled = true
	edit.auto_brace_completion_highlight_matching = true
	edit.indent_size = 2
	edit.indent_use_spaces = true
	edit.indent_automatic = true
	edit.minimap_draw = false
	edit.scroll_past_end_of_file = true
	edit.code_completion_enabled = true
	edit.add_theme_color_override("line_number_color", Color(UiKit.MUTED, 0.6))
	edit.add_theme_color_override("current_line_color", Color(1, 1, 1, 0.035))
	edit.add_theme_color_override("completion_background_color", UiKit.PANEL2)
	edit.add_theme_color_override("completion_selected_color", Color("1f5870"))
	edit.add_theme_color_override("word_highlighted_color", Color(UiKit.CYAN, 0.14))
	edit.add_theme_color_override("brace_mismatch_color", UiKit.RED)
	edit.text_changed.connect(_on_text)
	edit.caret_changed.connect(func() -> void: _pos.text = "Ln %d, Col %d" % [edit.get_caret_line() + 1, edit.get_caret_column() + 1])
	edit.code_completion_requested.connect(_complete)
	var pre := []
	for c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_.":
		pre.append(c)
	edit.code_completion_prefixes = pre
	edit.gui_input.connect(_edit_keys)


static func highlighter(py: bool) -> CodeHighlighter:
	var h := CodeHighlighter.new()
	h.number_color = Color("e5b567")
	h.symbol_color = Color("a9b7c9")
	h.function_color = Color("7fb8ff")
	h.member_variable_color = Color("b9c7da")
	h.add_color_region("\"", "\"", Color("9ccc7e"))
	h.add_color_region("'", "'", Color("9ccc7e"))
	if py:
		h.add_color_region("#", "", Color("6f7f97"), true)
		for k: String in PyCompiler.KEYWORDS:
			h.add_keyword_color(k, Color("d08bdc"))
		for k: String in PyCompiler.BUILTINS:
			h.add_keyword_color(k, Color("5fc7c7"))
	else:
		h.add_color_region("//", "", Color("6f7f97"), true)
		h.add_color_region("/*", "*/", Color("6f7f97"))
		h.add_color_region("#", "", Color("d08bdc"), true)
		for k: String in ["if", "else", "for", "while", "do", "switch", "case", "default", "break", "continue", "return"]:
			h.add_keyword_color(k, Color("d08bdc"))
		for k: String in ["void", "int", "long", "float", "double", "char", "bool", "boolean", "byte", "word", "unsigned", "const", "static", "volatile", "String",
				"uint8_t", "uint16_t", "uint32_t", "int8_t", "int16_t", "int32_t", "size_t"] + ArduinoLib.CLASS_NAMES:
			h.add_keyword_color(k, Color("5fc7c7"))
		for k: String in ArduinoLib.CONSTS:
			h.add_keyword_color(k, Color("e5b567"))
		for k: String in ArduinoLib.GLOBAL_OBJECTS:
			h.add_keyword_color(k, Color("f0a03a"))
	return h


# --- files ---------------------------------------------------------------------------

func is_dirty(p: String) -> bool:
	return _docs.has(p) and _docs[p].text != _docs[p].saved


func _list_files() -> void:
	_files.clear()
	var root := _files.create_item()
	for dir: String in ["/Projects", "/Examples"]:
		var n := _files.create_item(root)
		n.set_text(0, dir.substr(1))
		n.set_icon(0, UiKit.icon("folder"))
		n.set_icon_max_width(0, 15)
		n.set_selectable(0, false)
		var todo: Array[String] = [dir]
		while not todo.is_empty():
			var d: String = todo.pop_front()
			for e in Game.disk.list(d):
				if e.dir:
					todo.append(e.path)
				elif String(e.path).get_extension() in ["ino", "py", "h", "cpp", "c"]:
					var it := _files.create_item(n)
					it.set_text(0, String(e.path).trim_prefix(dir + "/"))
					it.set_icon(0, UiKit.icon("file"))
					it.set_icon_max_width(0, 14)
					it.set_metadata(0, e.path)


func _open_selected() -> void:
	var it := _files.get_selected()
	if it and it.get_metadata(0) != null:
		open_path(it.get_metadata(0))


func _new_menu() -> void:
	os.context([["Arduino sketch (.ino)", func() -> void: new_file("sketch.ino")], ["MicroPython program (.py)", func() -> void: new_file("main.py")],
		["Header file (.h)", func() -> void: new_file("helpers.h", "// Shared code: include it with #include \"helpers.h\"\n")]], get_global_mouse_position())


func new_file(fname: String, text := "") -> void:
	var p := Game.disk.unique("/Projects/" + fname)
	if text == "":
		text = NEW_PY if fname.ends_with(".py") else NEW_INO
	Game.disk.write(p, text)
	open_path(p)


## Examples open as a copy so the originals stay intact.
func open_path(p: String) -> void:
	if not Game.disk.files.has(p):
		say("%s does not exist" % p, 2)
		return
	if p.begins_with("/Examples/"):
		var c := "/Projects/" + p.get_file()
		if not Game.disk.files.has(c):
			Game.disk.write(c, Game.disk.read(p))
		p = c
	_open(p, Game.disk.read(p))
	_show(p)


func _open(p: String, text: String) -> void:
	if not _docs.has(p):
		_docs[p] = {"text": text, "saved": Game.disk.read(p), "line": 0}
		_paths.append(p)
		_loading = true
		_tabs.add_tab(p.get_file())
		_loading = false


func _show(p: String) -> void:
	if _docs.has(_cur):
		_docs[_cur].line = edit.get_caret_line()
	_cur = p
	_loading = true
	edit.syntax_highlighter = highlighter(p.ends_with(".py"))
	edit.clear_comment_delimiters()
	edit.clear_string_delimiters()
	edit.add_string_delimiter("\"", "\"")
	edit.add_string_delimiter("'", "'")
	if p.ends_with(".py"):
		edit.add_comment_delimiter("#", "", true)
		edit.indent_size = 4
		edit.indent_automatic_prefixes = [":", "(", "[", "{"]
	else:
		edit.add_comment_delimiter("//", "", true)
		edit.add_comment_delimiter("/*", "*/")
		edit.indent_size = 2
		edit.indent_automatic_prefixes = ["{", "(", "["]
	edit.text = _docs[p].text
	edit.clear_undo_history()
	edit.set_caret_line(mini(_docs[p].line, edit.get_line_count() - 1))
	_tabs.current_tab = _paths.find(p)
	_loading = false
	_show_marks()
	_remember()
	window.refresh_title()


func _close_tab(i: int) -> void:
	var p := _paths[i]
	if is_dirty(p):
		os.ask("Close %s" % p.get_file(), "Save the changes in %s before closing?" % p.get_file(), "Save and close", func(_t: String) -> void:
			Game.disk.write(p, _docs[p].text)
			_docs[p].saved = _docs[p].text
			_drop(p))
	else:
		_drop(p)


func _drop(p: String) -> void:
	var i := _paths.find(p)
	_loading = true
	_paths.remove_at(i)
	_docs.erase(p)
	_tabs.remove_tab(i)
	_loading = false
	_cur = ""
	if _paths.is_empty():
		new_file("sketch.ino")
	else:
		_show(_paths[mini(i, _paths.size() - 1)])


func _on_text() -> void:
	if _loading or _cur == "":
		return
	Sfx.typing()
	_docs[_cur].text = edit.text
	_live = 0.9
	_refresh_tabs()
	_remember()
	edit.request_code_completion()


func _refresh_tabs() -> void:
	for k in _paths.size():
		_tabs.set_tab_title(k, _paths[k].get_file() + (" •" if is_dirty(_paths[k]) else ""))
	window.refresh_title()


## Unsaved text is part of the save game, so nothing typed is ever lost.
func _remember() -> void:
	var drafts := {}
	for p in _paths:
		if is_dirty(p):
			drafts[p] = _docs[p].text
	Game.os_state["code"] = {"open": _paths.duplicate(), "drafts": drafts, "current": _cur}


func save() -> bool:
	var e := Game.disk.write(_cur, _docs[_cur].text)
	if e != "":
		say(e, 2)
		return false
	_docs[_cur].saved = _docs[_cur].text
	_refresh_tabs()
	_remember()
	return true


func open_arg(arg: Variant) -> void:
	if arg is String:
		open_path(arg)
	elif arg is Dictionary and arg.has("new"):
		new_file("sketch." + String(arg.new))
	elif arg is Dictionary and arg.has("board"):
		Game.os_state["port"] = arg.board
		picker.refresh()
		var b := Game.board_by_key(arg.board)
		if not b.is_empty() and b.inst.state.get("source", "") != "":
			var p := "/Projects/" + String(b.inst.state.get("file", "sketch.ino"))
			if not Game.disk.files.has(p) or Game.disk.read(p) != b.inst.state.source:
				p = Game.disk.unique(p)
				Game.disk.write(p, b.inst.state.source)
			open_path(p)


func can_close() -> bool:
	_remember()
	return true


# --- compile and upload -------------------------------------------------------------------

## Other sources of the folder, so that #include "name.h" works.
func companions(p: String) -> Dictionary:
	var out := {}
	for e in Game.disk.list(VirtualDisk.dir_of(p)):
		if not e.dir and e.path != p and String(e.path).get_extension() in ["h", "cpp", "c", "ino"]:
			out[String(e.path).get_file()] = _docs[e.path].text if _docs.has(e.path) else Game.disk.read(e.path)
	return out


func _main_path() -> String:
	if _cur.get_extension() in ["ino", "py"]:
		return _cur
	for p in _paths:                        # a header is open: build its sketch
		if p.ends_with(".ino") and VirtualDisk.dir_of(p) == VirtualDisk.dir_of(_cur):
			return p
	return _cur


func compile_current() -> Dictionary:
	var p := _main_path()
	var b := picker.board()
	var src: String = _docs[p].text
	if not b.is_empty():
		return (b.model as McuModel).compile(src, p.get_file(), companions(p))
	if p.ends_with(".py"):
		return PyCompiler.build(src, p.get_file())
	return CCompiler.build(src, BoardProfiles.get_profile("uno"), p.get_file(), companions(p))


func do_compile() -> Dictionary:
	save()
	var t := Time.get_ticks_msec()
	print_line("Compiling %s ..." % _main_path().get_file(), "35c4e8")
	var r := compile_current()
	_report(r, Time.get_ticks_msec() - t)
	return r


func _report(r: Dictionary, ms: int) -> void:
	_marks.clear()
	for list: Array in [[r.get("errors", []), 2], [r.get("warnings", []), 1]]:
		for e: Variant in list[0]:
			var d: Dictionary = e if e is Dictionary else {"file": "", "line": 0, "col": 0, "msg": str(e)}
			var where := "%s:%d:%d" % [d.get("file", ""), d.get("line", 0), d.get("col", 0)]
			var col := "ef5a52" if list[1] == 2 else "f0a03a"
			_append("[color=#%s][url=%s]%s[/url] %s: %s[/color]\n" % [col, where, where, "error" if list[1] == 2 else "warning", _esc(d.msg)])
			_marks.get_or_add(d.get("file", ""), []).append({"line": int(d.get("line", 1)) - 1, "msg": d.msg, "sev": list[1]})
	if r.ok:
		var p: VmProgram = r.program
		var b := picker.board()
		var prof: Dictionary = b.model.profile if not b.is_empty() else BoardProfiles.get_profile("uno")
		print_line("Done in %d ms. Program storage %d bytes (%d %%), global variables %d bytes (%d %%)." % [ms, p.flash_bytes, p.flash_bytes * 100 / int(prof.flash), p.ram_bytes, p.ram_bytes * 100 / int(prof.ram)], "4cc77a")
	else:
		print_line("Build failed: %d error%s." % [r.errors.size(), "" if r.errors.size() == 1 else "s"], "ef5a52")
	_show_marks()


func do_upload() -> bool:
	if not save():
		return false
	picker.refresh()
	var b := picker.board()
	if b.is_empty():
		print_line("Upload failed: no board is connected. Place an Arduino or ESP32 on a bench and connect its USB cable.", "ef5a52")
		say("No board connected", 1)
		return false
	var p := _main_path()
	print_line("Compiling %s for %s ..." % [p.get_file(), b.inst.def.display_name], "35c4e8")
	var t := Time.get_ticks_msec()
	var r: Dictionary = (b.model as McuModel).upload(_docs[p].text, p.get_file(), companions(p))
	_report(r, Time.get_ticks_msec() - t)
	if r.ok:
		Game.career.stats.uploads += 1
		print_line("Uploaded to %s on %s. The board restarted." % [b.inst.id, b.port], "4cc77a")
		if not b.model.powered:
			print_line("The board has no supply voltage, so the program is not running yet.", "f0a03a")
		Sfx.ui("notify", -8.0)
	return r.ok


func _reset_board() -> void:
	var b := picker.board()
	if b.is_empty():
		say("No board connected", 1)
	else:
		b.model.reset_board()
		print_line("%s was reset." % b.inst.id, "9aa8bf")


static func _esc(t: String) -> String:
	return t.replace("[", "[lb]")


func print_line(t: String, col := "e6ecf5") -> void:
	_append("[color=#%s]%s[/color]\n" % [col, _esc(t)])


func _append(bb: String) -> void:
	if _out.get_line_count() > 400:
		_out.clear()
	_out.append_text(bb)


func _goto(where: String) -> void:
	var p := where.split(":")
	for path in _paths:
		if path.get_file() == p[0]:
			_show(path)
			edit.set_caret_line(maxi(int(p[1]) - 1, 0))
			edit.set_caret_column(maxi(int(p[2]) - 1, 0))
			edit.center_viewport_to_caret()
			edit.grab_focus()


func _show_marks() -> void:
	for l in edit.get_line_count():
		edit.set_line_background_color(l, Color.TRANSPARENT)
	var first := ""
	for m: Dictionary in _marks.get(_cur.get_file(), []):
		if m.line >= 0 and m.line < edit.get_line_count():
			edit.set_line_background_color(m.line, Color(UiKit.RED if m.sev == 2 else UiKit.ORANGE, 0.17))
			if first == "" or m.sev == 2:
				first = "Line %d: %s" % [m.line + 1, m.msg]
	_state.text = first if first != "" else "No problems found"
	_state.add_theme_color_override("font_color", UiKit.MUTED if first == "" else UiKit.ORANGE)


func _process(dt: float) -> void:
	if _live > 0.0:
		_live -= dt
		if _live <= 0.0 and _cur.get_extension() in ["ino", "py"]:
			var r := compile_current()          # diagnostics while typing
			_marks.clear()
			for e: Dictionary in r.get("errors", []):
				_marks.get_or_add(e.get("file", ""), []).append({"line": int(e.get("line", 1)) - 1, "msg": e.msg, "sev": 2})
			_show_marks()


# --- keyboard and completion --------------------------------------------------------------

func _edit_keys(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and ev.ctrl_pressed:
		match ev.keycode:
			KEY_S: save()
			KEY_R: do_compile()
			KEY_U: do_upload()
			KEY_SLASH: _toggle_comment()
			_: return
		edit.accept_event()


func _toggle_comment() -> void:
	var c := "# " if _cur.ends_with(".py") else "// "
	var a := edit.get_selection_from_line() if edit.has_selection() else edit.get_caret_line()
	var b := edit.get_selection_to_line() if edit.has_selection() else a
	var on := not edit.get_line(a).strip_edges().begins_with(c.strip_edges())
	edit.begin_complex_operation()
	for l in range(a, b + 1):
		var t := edit.get_line(l)
		if on:
			edit.set_line(l, c + t)
		else:
			var k := t.find(c.strip_edges())
			if k >= 0:
				edit.set_line(l, t.substr(0, k) + t.substr(k + c.strip_edges().length()).trim_prefix(" "))
	edit.end_complex_operation()
	_on_text()


func _complete() -> void:
	var line := edit.get_line(edit.get_caret_line()).left(edit.get_caret_column())
	var word := ""
	var k := line.length() - 1
	while k >= 0 and (line[k].is_valid_identifier() or line[k].is_valid_int()):
		word = line[k] + word
		k -= 1
	var py := _cur.ends_with(".py")
	var member := k >= 0 and line[k] == "."
	var words := {}
	if member:
		var o := ""
		k -= 1
		while k >= 0 and (line[k].is_valid_identifier() or line[k].is_valid_int()):
			o = line[k] + o
			k -= 1
		words = _members(o, py)
	elif word.length() < 2:
		edit.update_code_completion_options(false)
		return
	else:
		for w: String in (PyCompiler.KEYWORDS + PyCompiler.BUILTINS.keys() if py else ArduinoLib.completion_words()):
			words[w] = CodeEdit.KIND_FUNCTION
		for w: String in _identifiers(edit.text):
			if w != word and w.length() > 2:
				words[w] = CodeEdit.KIND_VARIABLE
	var any := false
	for w: String in words:
		if word == "" or w.to_lower().begins_with(word.to_lower()):
			edit.add_code_completion_option(words[w], w, w, UiKit.CYAN if words[w] == CodeEdit.KIND_FUNCTION else UiKit.TEXT)
			any = true
	edit.update_code_completion_options(any)


static func _identifiers(t: String) -> Dictionary:
	var out := {}
	var w := ""
	for k in t.length() + 1:
		var ch := t[k] if k < t.length() else " "
		if ch == "_" or ch.is_valid_identifier() or (w != "" and ch.is_valid_int()):
			w += ch
		elif w != "":
			out[w] = true
			w = ""
	return out


func _members(o: String, py: bool) -> Dictionary:
	var out := {}
	if py:
		for group: Dictionary in [PyCompiler.MODULE_FUNCS, PyCompiler.MODULE_CLASSES, PyCompiler.MODULE_CONSTS]:
			for n: String in group:
				if n.begins_with(o + "."):
					out[n.substr(o.length() + 1)] = CodeEdit.KIND_FUNCTION
		if out.is_empty():
			for m: String in ["value", "on", "off", "read", "read_u16", "duty", "freq", "measure", "temperature", "humidity", "connect", "isconnected", "ifconfig", "publish", "subscribe", "check_msg", "set_callback"]:
				out[m] = CodeEdit.KIND_FUNCTION
		return out
	var cls: String = ArduinoLib.GLOBAL_OBJECTS.get(o, "")
	if cls == "":
		for l in edit.text.split("\n"):
			var p := l.strip_edges().split(" ", false)
			if p.size() >= 2 and p[1].trim_suffix(";").get_slice("(", 0) == o:
				cls = p[0]
	var table: Dictionary = ArduinoLib.STRING_METHODS if cls == "String" else ArduinoLib.METHODS.get(cls, {})
	for m: String in table:
		out[m] = CodeEdit.KIND_FUNCTION
	if cls == "HardwareSerial":
		for m: String in ArduinoLib.PRINTS:
			out[m] = CodeEdit.KIND_FUNCTION
	return out
