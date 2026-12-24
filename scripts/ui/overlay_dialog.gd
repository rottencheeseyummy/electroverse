class_name OverlayDialog
extends Control
## Centred window over the dimmed world. Subclasses fill [member body].

signal closed

var main: Node
var body := VBoxContainer.new()
var _head: HBoxContainer


func setup(heading: String, icon: String, wanted: Vector2) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.08, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_head = UiKit.hbox([UiKit.icon_rect(icon, 22, UiKit.CYAN), UiKit.expand(UiKit.label(heading, 21, UiKit.TEXT, "bold")), UiKit.button("Close", func() -> void: closed.emit(), "close", "Escape")], 10)
	UiKit.expand(body, true, true)
	var p := UiKit.panel(UiKit.vbox([_head, HSeparator.new(), body], 10), UiKit.PANEL, Vector2(20, 14), 10)
	var mid := CenterContainer.new()
	mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(p)
	add_child(mid)
	var fit := func() -> void: p.custom_minimum_size = wanted.min(size - Vector2(40, 40))
	resized.connect(fit)
	fit.call_deferred()


func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		closed.emit()
