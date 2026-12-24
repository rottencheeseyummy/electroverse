class_name DocsApp
extends OsApp
## Reference manual: guides from data/docs plus data sheets generated from the
## component library, so they always match the simulation.

const DIR := "res://data/docs"

var _tree := Tree.new()
var _text := RichTextLabel.new()
var _search := LineEdit.new()


func app_id() -> String:
	return "docs"


func start_size() -> Vector2:
	return Vector2(1000, 680)


func build() -> void:
	var s := HSplitContainer.new()
	UiKit.expand(s, true, true)
	add_child(s)
	_search.placeholder_text = "Search the manual"
	_search.text_changed.connect(func(_t: String) -> void: _fill())
	_tree.hide_root = true
	UiKit.expand(_tree, true, true)
	_tree.item_selected.connect(func() -> void:
		var it := _tree.get_selected()
		if it.get_metadata(0) != null:
			show_page(it.get_metadata(0)))
	var l := UiKit.vbox([_search, _tree])
	l.custom_minimum_size.x = 250
	s.add_child(l)
	_text.bbcode_enabled = true
	_text.selection_enabled = true
	_text.add_theme_stylebox_override("normal", UiKit.style(UiKit.BG2, 5, UiKit.LINE, Vector2(22, 14)))
	UiKit.expand(_text, true, true)
	s.add_child(_text)
	_fill()
	show_page("guide:01_start.md")


func open_arg(arg: Variant) -> void:
	show_page(str(arg))


static func guides() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var files := Array(DirAccess.get_files_at(DIR))
	files.sort()
	for f: String in files:
		if f.ends_with(".md"):
			var t := FileAccess.get_file_as_string(DIR + "/" + f)
			out.append({"file": f, "title": t.get_slice("\n", 0).trim_prefix("# ").strip_edges(), "text": t})
	return out


func _fill() -> void:
	_tree.clear()
	var q := _search.text.to_lower().strip_edges()
	var root := _tree.create_item()
	var g := _head(root, "Guides", "book")
	for d in guides():
		if q == "" or d.text.to_lower().contains(q):
			_item(g, d.title, "guide:" + d.file)
	for c in ComponentLibrary.categories():
		var h: TreeItem = null
		for id in ComponentLibrary.order():
			var d := ComponentLibrary.get_def(id)
			if d.category == c and not d.hidden and (q == "" or (d.display_name + d.description).to_lower().contains(q)):
				if h == null:
					h = _head(root, c, "chip")
					h.collapsed = q == ""
				_item(h, d.display_name, "part:" + id)


func _head(root: TreeItem, t: String, ic: String) -> TreeItem:
	var g := _tree.create_item(root)
	g.set_text(0, t)
	g.set_icon(0, UiKit.icon(ic))
	g.set_icon_max_width(0, 15)
	g.set_selectable(0, false)
	return g


func _item(g: TreeItem, t: String, meta: String) -> void:
	var i := _tree.create_item(g)
	i.set_text(0, t)
	i.set_metadata(0, meta)


func show_page(p: String) -> void:
	_text.clear()
	if p.begins_with("part:"):
		_text.append_text(Markdown.to_bbcode(data_sheet(p.substr(5))))
	else:
		var f := DIR + "/" + p.trim_prefix("guide:")
		if FileAccess.file_exists(f):
			_text.append_text(Markdown.to_bbcode(FileAccess.get_file_as_string(f)))
	_text.scroll_to_line(0)


static func data_sheet(id: String) -> String:
	var d := ComponentLibrary.get_def(id)
	var t := "# %s\n\n%s\n\nCategory: %s. Available from level %d. Mounting: %s.\n" % [d.display_name, d.description, d.category, d.level, {"breadboard": "breadboard", "bench": "on the bench", "panel": "control cabinet or wall"}.get(d.mount, d.mount)]
	if not d.params.is_empty():
		t += "\n## Parameters\n| Name | Default | Range |\n|---|---|---|\n"
		for k: String in d.params:
			var s: Dictionary = d.params[k]
			var u: String = s.get("unit", "")
			var v := Eng.fmt(float(s.v), u) if s.v is float or s.v is int else str(s.v)
			var r := "%s to %s" % [Eng.fmt(float(s.min), u), Eng.fmt(float(s.max), u)] if s.has("min") and s.has("max") else (", ".join((s.choices as Array).map(func(x: Variant) -> String: return str(x))) if s.has("choices") and s.choices[0] is String else "-")
			t += "| %s | %s | %s |\n" % [s.get("label", k), v, r]
	if not d.pins.is_empty():
		var pins := PackedStringArray()
		for p in d.pins:
			pins.append("`%s`" % p.n if p.n == p.label else "`%s` (%s)" % [p.n, p.label])
		t += "\n## Terminals\n%s\n" % ", ".join(pins)
	if not d.controls.is_empty():
		var c := PackedStringArray()
		for x: Dictionary in d.controls:
			c.append(str(x.get("label", x.name)))
		t += "\n## Controls\n%s\n" % ", ".join(c)
	if d.mount == "breadboard" and not d.footprint.is_empty():
		t += "\nFits the 2.54 mm grid of the breadboard with %d legs.\n" % d.footprint.size()
	return t
