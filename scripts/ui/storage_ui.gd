class_name StorageUi
extends OverlayDialog
## Inventory and parts store. Shows stock, data and lets the player buy parts.

var _list := ItemList.new()
var _ids: Array[String] = []
var _detail := VBoxContainer.new()
var _cat := OptionButton.new()
var _head_l := UiKit.label("", 14, UiKit.MUTED)


func _ready() -> void:
	setup("Inventory and parts store", "package", Vector2(980, 640))
	_cat.add_item("All categories")
	for c in ComponentLibrary.categories():
		_cat.add_item(c)
	_cat.item_selected.connect(func(_i: int) -> void: _fill())
	body.add_child(UiKit.hbox([_cat, UiKit.spacer(), _head_l]))
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.size_flags_stretch_ratio = 1.2
	_list.max_columns = 1
	_list.item_selected.connect(_show)
	var sc := UiKit.scroll(_detail)
	UiKit.expand(sc, true, true)
	body.add_child(UiKit.expand(UiKit.hbox([_list, sc], 16), true, true))
	_fill()
	if not _ids.is_empty():
		_list.select(0)
		_show(0)


func _fill() -> void:
	_list.clear()
	_ids.clear()
	_head_l.text = "Unlimited parts in free practice" if Game.unlimited() else "%d credits" % Game.career.credits
	var c := _cat.get_item_text(_cat.selected)
	for id in ComponentLibrary.order():
		var d := ComponentLibrary.get_def(id)
		if d.hidden or d.category == "Theory" or (_cat.selected > 0 and d.category != c):
			continue
		_ids.append(id)
		var open := Game.is_unlocked(d)
		var i := _list.add_item(d.display_name + ("" if Game.unlimited() else ("   ×%d" % int(Game.stock.get(id, 0)) if open else "   level %d" % d.level)), null if open else UiKit.icon("lock"))
		if not open:
			_list.set_item_custom_fg_color(i, UiKit.MUTED)


func _show(i: int) -> void:
	UiKit.clear(_detail)
	var id := _ids[i]
	var d := ComponentLibrary.get_def(id)
	_detail.add_child(PartPreview.create(d))
	_detail.add_child(UiKit.label(d.display_name, 20, UiKit.TEXT, "bold"))
	_detail.add_child(UiKit.para(d.description, 14))
	for k: String in d.params:
		var s: Dictionary = d.params[k]
		if s.v is float or s.v is int:
			_detail.add_child(UiKit.label("%s: %s" % [s.get("label", k), Eng.fmt(float(s.v), s.get("unit", ""))], 13))
	if not Game.unlimited():
		var p := Career.price(d)
		var b := UiKit.primary(UiKit.button("Buy one for %d credits" % p, func() -> void:
			var why := Game.buy(id)
			if why != "":
				Game.notify.emit(why, 1)
			else:
				Sfx.ui("pickup")
			var keep := _list.get_v_scroll_bar().value
			_fill()
			_list.select(i)
			_list.get_v_scroll_bar().set_value.call_deferred(keep)
			_show(i), "plus"))
		b.disabled = not Game.is_unlocked(d) or Game.career.credits < p
		_detail.add_child(UiKit.hbox([b, UiKit.spacer()]))
