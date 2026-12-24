class_name UiKit
extends RefCounted
## Colours, fonts, the shared Theme and small builders used by every screen.

const BG := Color("0b1220")            ## dark navy
const BG2 := Color("111a2b")
const PANEL := Color("1a2436")
const PANEL2 := Color("222e43")
const LINE := Color("34425b")
const TEXT := Color("e6ecf5")
const MUTED := Color("9aa8bf")
const CYAN := Color("35c4e8")
const GREEN := Color("4cc77a")
const ORANGE := Color("f0a03a")
const RED := Color("ef5a52")

static var _theme: Theme
static var _fonts := {}
static var _icons := {}


static func font(kind := "regular") -> Font:
	if not _fonts.has(kind):
		var f := SystemFont.new()
		if kind == "mono":
			f.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "DejaVu Sans Mono", "Liberation Mono", "Menlo", "monospace"])
		else:
			f.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "Ubuntu", "Helvetica Neue", "sans-serif"])
			f.font_weight = {"regular": 400, "medium": 500, "bold": 650}.get(kind, 400)
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		f.generate_mipmaps = true
		_fonts[kind] = f
	return _fonts[kind]


static func style(bg: Color, radius := 6, border := Color.TRANSPARENT, pad := Vector2(10, 6), bw := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(bw)
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 15
	t.set_color("font_color", "Label", TEXT)
	for c: String in ["Button", "OptionButton", "MenuButton", "CheckBox", "CheckButton"]:
		t.set_color("font_color", c, TEXT)
		t.set_color("font_hover_color", c, Color.WHITE)
		t.set_color("font_pressed_color", c, Color.WHITE)
		t.set_color("font_hover_pressed_color", c, Color.WHITE)
		t.set_color("font_focus_color", c, TEXT)
		t.set_color("font_disabled_color", c, Color(MUTED, 0.5))
		t.set_color("icon_normal_color", c, TEXT)
		t.set_color("icon_disabled_color", c, Color(MUTED, 0.45))
	var focus := style(Color.TRANSPARENT, 6, CYAN, Vector2(10, 6))
	focus.draw_center = false
	for c: String in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", c, style(PANEL2, 6, LINE, Vector2(12, 6)))
		t.set_stylebox("hover", c, style(PANEL2.lightened(0.08), 6, LINE.lightened(0.2), Vector2(12, 6)))
		t.set_stylebox("pressed", c, style(Color("1f5870"), 6, CYAN, Vector2(12, 6)))
		t.set_stylebox("hover_pressed", c, style(Color("266a86"), 6, CYAN, Vector2(12, 6)))
		t.set_stylebox("disabled", c, style(Color(PANEL2, 0.5), 6, Color(LINE, 0.5), Vector2(12, 6)))
		t.set_stylebox("focus", c, focus)
	for c: String in ["CheckBox", "CheckButton"]:
		for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			t.set_stylebox(st, c, style(Color.TRANSPARENT, 4, Color.TRANSPARENT, Vector2(4, 4)))
		t.set_stylebox("focus", c, focus)
	t.set_stylebox("panel", "PanelContainer", style(PANEL, 8, LINE, Vector2(12, 10)))
	t.set_stylebox("panel", "Panel", style(PANEL, 8, LINE))
	t.set_stylebox("panel", "PopupMenu", style(PANEL, 6, LINE, Vector2(6, 6)))
	t.set_stylebox("hover", "PopupMenu", style(Color("1f5870"), 4))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_disabled_color", "PopupMenu", Color(MUTED, 0.6))
	t.set_constant("v_separation", "PopupMenu", 7)
	t.set_stylebox("panel", "TooltipPanel", style(Color("0d1524"), 5, LINE, Vector2(9, 6)))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 13)
	for c: String in ["LineEdit", "TextEdit", "CodeEdit"]:
		t.set_stylebox("normal", c, style(BG, 5, LINE, Vector2(8, 5)))
		t.set_stylebox("read_only", c, style(BG, 5, Color(LINE, 0.6), Vector2(8, 5)))
		t.set_stylebox("focus", c, style(Color.TRANSPARENT, 5, CYAN, Vector2(8, 5)))
		t.set_color("font_color", c, TEXT)
		t.set_color("font_readonly_color", c, MUTED)
		t.set_color("caret_color", c, CYAN)
		t.set_color("selection_color", c, Color(CYAN, 0.28))
		t.set_color("font_placeholder_color", c, Color(MUTED, 0.7))
	(t.get_stylebox("focus", "TextEdit") as StyleBoxFlat).draw_center = false
	(t.get_stylebox("focus", "LineEdit") as StyleBoxFlat).draw_center = false
	(t.get_stylebox("focus", "CodeEdit") as StyleBoxFlat).draw_center = false
	for c: String in ["Tree", "ItemList", "RichTextLabel"]:
		t.set_stylebox("panel" if c != "RichTextLabel" else "normal", c, style(BG if c != "RichTextLabel" else Color.TRANSPARENT, 5, LINE if c != "RichTextLabel" else Color.TRANSPARENT, Vector2(6, 6)))
		t.set_stylebox("focus", c, StyleBoxEmpty.new())
		t.set_color("font_color" if c != "RichTextLabel" else "default_color", c, TEXT)
		if c != "RichTextLabel":
			for st: String in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
				t.set_stylebox(st, c, style(Color("1f5870"), 4, Color.TRANSPARENT, Vector2(6, 3)))
			t.set_stylebox("hovered", c, style(Color(PANEL2, 0.8), 4, Color.TRANSPARENT, Vector2(6, 3)))
			t.set_color("font_selected_color", c, Color.WHITE)
			t.set_color("font_hovered_color", c, Color.WHITE)
	t.set_font("bold_font", "RichTextLabel", font("bold"))
	t.set_font("mono_font", "RichTextLabel", font("mono"))
	t.set_font_size("mono_font_size", "RichTextLabel", 14)
	t.set_constant("line_separation", "RichTextLabel", 3)
	t.set_color("guide_color", "Tree", Color(LINE, 0.5))
	t.set_stylebox("cursor", "Tree", StyleBoxEmpty.new())
	t.set_stylebox("cursor_unfocused", "Tree", StyleBoxEmpty.new())
	t.set_stylebox("title_button_normal", "Tree", style(PANEL2, 0, LINE, Vector2(8, 4)))
	t.set_stylebox("title_button_hover", "Tree", style(PANEL2, 0, LINE, Vector2(8, 4)))
	t.set_stylebox("title_button_pressed", "Tree", style(PANEL2, 0, LINE, Vector2(8, 4)))
	for c: String in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", c, style(Color(BG, 0.4), 4, Color.TRANSPARENT, Vector2(4, 4)))
		t.set_stylebox("grabber", c, style(LINE, 4, Color.TRANSPARENT, Vector2(4, 4)))
		t.set_stylebox("grabber_highlight", c, style(LINE.lightened(0.2), 4, Color.TRANSPARENT, Vector2(4, 4)))
		t.set_stylebox("grabber_pressed", c, style(CYAN.darkened(0.2), 4, Color.TRANSPARENT, Vector2(4, 4)))
	t.set_stylebox("slider", "HSlider", style(BG, 3, LINE, Vector2(2, 2)))
	t.set_stylebox("grabber_area", "HSlider", style(CYAN.darkened(0.35), 3, Color.TRANSPARENT, Vector2(2, 2)))
	t.set_stylebox("grabber_area_highlight", "HSlider", style(CYAN.darkened(0.15), 3, Color.TRANSPARENT, Vector2(2, 2)))
	t.set_stylebox("background", "ProgressBar", style(BG, 4, LINE, Vector2(2, 2)))
	t.set_stylebox("fill", "ProgressBar", style(CYAN.darkened(0.25), 4, Color.TRANSPARENT, Vector2(2, 2)))
	t.set_stylebox("panel", "TabContainer", style(PANEL, 6, LINE, Vector2(10, 10)))
	t.set_stylebox("tab_selected", "TabContainer", style(PANEL, 5, LINE, Vector2(14, 6)))
	t.set_stylebox("tab_unselected", "TabContainer", style(BG2, 5, Color(LINE, 0.4), Vector2(14, 6)))
	t.set_stylebox("tab_hovered", "TabContainer", style(PANEL2, 5, LINE, Vector2(14, 6)))
	t.set_stylebox("tab_focus", "TabContainer", StyleBoxEmpty.new())
	t.set_color("font_selected_color", "TabContainer", Color.WHITE)
	t.set_color("font_unselected_color", "TabContainer", MUTED)
	var sep := StyleBoxLine.new()
	sep.color = LINE
	t.set_stylebox("separator", "HSeparator", sep)
	var vs := StyleBoxLine.new()
	vs.color = LINE
	vs.vertical = true
	t.set_stylebox("separator", "VSeparator", vs)
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("separation", "HBoxContainer", 8)
	_theme = t
	return t


# --- icons (assets/icons/*.svg, tinted by the control) --------------------------

static func icon(n: String) -> Texture2D:
	if not _icons.has(n):
		var p := "res://assets/icons/%s.svg" % n
		_icons[n] = load(p) if ResourceLoader.exists(p) else null
		if _icons[n] == null:
			push_error("Missing icon '%s'" % n)
	return _icons[n]


## Icon scaled to a fixed size, for controls that show textures unscaled.
static func icon_px(n: String, px: int) -> Texture2D:
	var k := "%s@%d" % [n, px]
	if not _icons.has(k):
		var img := icon(n).get_image()
		if img.is_compressed():
			img.decompress()
		img.resize(px, px, Image.INTERPOLATE_LANCZOS)
		_icons[k] = ImageTexture.create_from_image(img)
	return _icons[k]


static func icon_rect(n: String, size := 18, color := TEXT) -> TextureRect:
	var r := TextureRect.new()
	r.texture = icon(n)
	r.modulate = color
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# --- builders ---------------------------------------------------------------------

static func label(text: String, size := 15, color := TEXT, kind := "regular") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if kind != "regular":
		l.add_theme_font_override("font", font(kind))
	return l


static func para(text: String, size := 15, color := MUTED) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func rich(bb: String, size := 15) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = bb
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k: String in ["normal_font_size", "bold_font_size"]:
		r.add_theme_font_size_override(k, size)
	return r


static func button(text: String, on_press: Callable, icon_name := "", tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	if icon_name != "":
		b.icon = icon(icon_name)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 18)
	if on_press.is_valid():
		b.pressed.connect(on_press)
	b.pressed.connect(func() -> void: Sfx.ui("click"))
	return b


static func primary(b: Button) -> Button:
	b.add_theme_stylebox_override("normal", style(Color("17708c"), 6, CYAN.darkened(0.2), Vector2(14, 7)))
	b.add_theme_stylebox_override("hover", style(Color("1d86a7"), 6, CYAN, Vector2(14, 7)))
	return b


static func flat(b: Button) -> Button:
	b.add_theme_stylebox_override("normal", style(Color.TRANSPARENT, 5, Color.TRANSPARENT, Vector2(8, 5)))
	b.add_theme_stylebox_override("hover", style(Color(PANEL2, 0.9), 5, Color.TRANSPARENT, Vector2(8, 5)))
	return b


static func hbox(items: Array, sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	for i: Node in items:
		h.add_child(i)
	return h


static func vbox(items: Array, sep := 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	for i: Node in items:
		v.add_child(i)
	return v


static func expand(c: Control, h := true, v := false) -> Control:
	if h:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if v:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func spacer() -> Control:
	return expand(Control.new())


static func panel(child: Control = null, bg := PANEL, pad := Vector2(12, 10), radius := 8) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(bg, radius, LINE, pad))
	if child:
		p.add_child(child)
	return p


static func scroll(child: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	expand(s, true, true)
	expand(child)
	s.add_child(child)
	return s


static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


static func sev_color(sev: int) -> Color:
	return [CYAN, ORANGE, RED][clampi(sev, 0, 2)]
