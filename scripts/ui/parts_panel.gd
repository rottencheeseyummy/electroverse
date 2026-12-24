class_name PartsPanel
extends VBoxContainer
## Searchable parts list with stock and lock state.

signal picked(type: String)

var filter_mount := ""               ## "" = all, "bench" hides panel parts
var show_theory := true
var show_boards := true             ## breadboards have no schematic symbol
var _search := LineEdit.new()
var _cat := OptionButton.new()
var _list := ItemList.new()
var _info := UiKit.para("", 13)
var _ids: Array[String] = []


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_search.placeholder_text = "Search parts"
	_search.right_icon = UiKit.icon_px("search", 16)
	_search.add_theme_constant_override("icon_max_width", 16)
	_search.text_changed.connect(func(_t: String) -> void: rebuild())
	_cat.add_item("All parts")
	for c in ComponentLibrary.categories():
		_cat.add_item(c)
	_cat.item_selected.connect(func(_i: int) -> void: rebuild())
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.fixed_icon_size = Vector2i(18, 18)
	_list.item_selected.connect(func(i: int) -> void: _pick(i))
	_info.custom_minimum_size.y = 58
	add_child(_search)
	add_child(_cat)
	add_child(_list)
	add_child(_info)


func _ready() -> void:
	Game.stock_changed.connect(rebuild)
	rebuild()


func rebuild() -> void:
	_list.clear()
	_ids.clear()
	var q := _search.text.to_lower().strip_edges()
	var cat := _cat.get_item_text(_cat.selected) if _cat.selected > 0 else ""
	var order := Array(ComponentLibrary.order())
	if filter_mount == "panel":            # cabinet devices first
		order = order.filter(func(i: String) -> bool: return ComponentLibrary.get_def(i).mount == "panel") + order.filter(func(i: String) -> bool: return ComponentLibrary.get_def(i).mount != "panel")
	for id: String in order:
		var d := ComponentLibrary.get_def(id)
		if d.hidden or (cat != "" and d.category != cat) or (not show_theory and d.category == "Theory"):
			continue
		if filter_mount == "panel" and d.mount == "breadboard":
			continue
		if filter_mount == "bench" and d.mount == "panel" or ((filter_mount == "panel" or not show_boards) and d.model == "breadboard"):
			continue
		if q != "" and not (d.display_name + " " + d.category + " " + d.description).to_lower().contains(q):
			continue
		var open := Game.is_unlocked(d)
		var n := int(Game.stock.get(id, 0))
		var t := d.display_name
		if not open:
			t += "   level %d" % d.level
		elif not Game.unlimited():
			t += "   ×%d" % n
		var i := _list.add_item(t, UiKit.icon("lock") if not open else null)
		_ids.append(id)
		_list.set_item_tooltip(i, d.description)
		_list.set_item_metadata(i, id)
		if not open or not Game.has_stock(id):
			_list.set_item_custom_fg_color(i, Color(UiKit.MUTED, 0.6))


func _pick(i: int) -> void:
	var id: String = _ids[i]
	var d := ComponentLibrary.get_def(id)
	_info.text = d.description
	if not Game.is_unlocked(d):
		Game.notify.emit("%s unlocks at career level %d." % [d.display_name, d.level], 1)
		return
	if not Game.has_stock(id):
		Game.notify.emit("No %s left. Get more in the equipment storage." % d.display_name, 1)
		return
	picked.emit(id)


func deselect() -> void:
	_list.deselect_all()
