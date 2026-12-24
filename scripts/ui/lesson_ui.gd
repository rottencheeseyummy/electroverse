class_name LessonUi
extends OverlayDialog
## Guided theory lessons with questions. Finishing one gives experience.

const DIR := "res://data/lessons"
const XP := 25

static var _lessons: Array[Dictionary] = []

var _list := Tree.new()
var _text := UiKit.rich("", 16)
var _quiz := VBoxContainer.new()
var _nav := HBoxContainer.new()
var _cur := {}
var _page := 0
var _right := {}


static func all() -> Array[Dictionary]:
	if _lessons.is_empty():
		var files := Array(DirAccess.get_files_at(DIR))
		files.sort()
		for f: String in files:
			if f.ends_with(".json"):
				var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/" + f))
				if j is Array:
					for l: Dictionary in j:
						_lessons.append(l)
				else:
					push_error("Lesson file %s is not valid" % f)
	return _lessons


func _ready() -> void:
	setup("Classroom lessons", "book", Vector2(1120, 720))
	var row := UiKit.hbox([], 16)
	UiKit.expand(row, true, true)
	body.add_child(row)
	_list.hide_root = true
	_list.custom_minimum_size.x = 290
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func() -> void:
		var m: Variant = _list.get_selected().get_metadata(0)
		if m != null:
			_open(m))
	row.add_child(_list)
	_text.fit_content = true
	var sc := UiKit.scroll(UiKit.vbox([_text, _quiz], 14))
	UiKit.expand(sc, true, true)
	row.add_child(UiKit.expand(UiKit.vbox([sc, _nav], 10), true, true))
	var first := {}
	for l in all():
		if not Game.career.lessons.has(l.id) and _open_for(l) and first.is_empty():
			first = l
	_fill()
	if first.is_empty() and not all().is_empty():
		first = all()[0]
	if not first.is_empty():
		_open(first)


static func _open_for(l: Dictionary) -> bool:
	return Game.mode == Game.Mode.FREE or int(l.level) <= Game.career.level()


func _fill() -> void:
	_list.clear()
	var root := _list.create_item()
	var heads := {}
	for l in all():
		if not heads.has(l.level):
			var h := _list.create_item(root)
			h.set_text(0, "Level %d  %s" % [l.level, Career.LEVELS[int(l.level) - 1]])
			h.set_selectable(0, false)
			h.set_custom_color(0, UiKit.CYAN)
			heads[l.level] = h
		var i := _list.create_item(heads[l.level])
		i.set_text(0, l.title)
		i.set_icon(0, UiKit.icon("check" if Game.career.lessons.has(l.id) else ("book" if _open_for(l) else "lock")))
		i.set_icon_max_width(0, 15)
		if Game.career.lessons.has(l.id):
			i.set_icon_modulate(0, UiKit.GREEN)
		if _open_for(l):
			i.set_metadata(0, l)
		else:
			i.set_selectable(0, false)
			i.set_custom_color(0, UiKit.MUTED)


func _open(l: Dictionary) -> void:
	_cur = l
	_page = 0
	_right.clear()
	_show()


func _show() -> void:
	var pages: Array = _cur.pages
	_text.text = Markdown.to_bbcode(pages[_page])
	if main and main.has_method("project_slide"):
		main.project_slide("lesson", _text.text)
	UiKit.clear(_quiz)
	var last := _page == pages.size() - 1
	if last:
		for k in (_cur.get("quiz", []) as Array).size():
			_quiz.add_child(_question(k, _cur.quiz[k]))
	UiKit.clear(_nav)
	var back := UiKit.button("Back", func() -> void:
		_page -= 1
		_show(), "left")
	back.disabled = _page == 0
	_nav.add_child(back)
	_nav.add_child(UiKit.label("Page %d of %d" % [_page + 1, pages.size()], 13, UiKit.MUTED))
	_nav.add_child(UiKit.spacer())
	if not last:
		_nav.add_child(UiKit.primary(UiKit.button("Next", func() -> void:
			_page += 1
			_show(), "right")))
	elif Game.career.lessons.has(_cur.id):
		_nav.add_child(UiKit.label("Lesson completed", 14, UiKit.GREEN))


func _question(k: int, q: Dictionary) -> Control:
	var v := UiKit.vbox([UiKit.para(q.q, 15, UiKit.TEXT)], 6)
	var out := UiKit.para("", 14)
	var g := ButtonGroup.new()
	for i in q.options.size():
		var b := CheckBox.new()
		b.text = q.options[i]
		b.button_group = g
		b.pressed.connect(func() -> void:
			var ok: bool = i == int(q.answer)
			out.text = ("Correct. " if ok else "Not quite. ") + (q.why if ok else "Read the page again and try once more.")
			out.add_theme_color_override("font_color", UiKit.GREEN if ok else UiKit.ORANGE)
			_right[k] = ok
			_check_done())
		v.add_child(b)
	v.add_child(out)
	return UiKit.panel(v, UiKit.PANEL2, Vector2(14, 10))


func _check_done() -> void:
	if Game.career.lessons.has(_cur.id) or _right.values().count(true) < (_cur.quiz as Array).size():
		return
	Game.career.lessons[_cur.id] = true
	Game.career.add_xp(XP)
	Sfx.ui("success")
	Game.notify.emit("Lesson completed: %s, +%d XP" % [_cur.title, XP], 3)
	_fill()
	UiKit.clear(_nav)
	_nav.add_child(UiKit.label("Lesson completed", 14, UiKit.GREEN))
