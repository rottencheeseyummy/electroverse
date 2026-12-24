class_name BoardPicker
extends OptionButton
## Drop-down with every board that is connected by USB. The choice is shared by
## Code Studio and the Serial Monitor.

signal board_changed(board: Dictionary)

var _keys: Array[String] = []
var _t := 1.0


func _init() -> void:
	custom_minimum_size.x = 250
	fit_to_longest_item = false
	item_selected.connect(func(i: int) -> void:
		Game.os_state["port"] = _keys[i] if i < _keys.size() else ""
		board_changed.emit(board()))


func _process(dt: float) -> void:
	_t += dt
	if _t > 0.6 and is_visible_in_tree():
		_t = 0.0
		refresh()


func refresh() -> void:
	var list := Game.boards()
	var keys: Array[String] = []
	var names := PackedStringArray()
	for b in list:
		if b.inst.params.get("usb", true):
			keys.append(b.key)
			names.append("%s  %s, %s %s" % [b.port, b.inst.def.display_name, b.bench.title, b.inst.id])
	if keys == _keys and item_count > 0:
		if _keys.is_empty() or selected == _keys.find(Game.os_state.get("port", "")):
			return
	_keys = keys
	clear()
	if keys.is_empty():
		add_item("No board connected")
		disabled = true
		board_changed.emit({})
		return
	disabled = false
	for n in names:
		add_item(n)
	var k := maxi(keys.find(Game.os_state.get("port", "")), 0)
	select(k)
	Game.os_state["port"] = keys[k]
	board_changed.emit(board())


func board() -> Dictionary:
	return Game.board_by_key(Game.os_state.get("port", ""))
