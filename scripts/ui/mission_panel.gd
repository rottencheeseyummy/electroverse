class_name MissionPanel
extends PanelContainer
## Objective list of the running assignment with hints and answer fields.

var allowed := true
var _body := VBoxContainer.new()
var _sig := ""


func _init() -> void:
	add_theme_stylebox_override("panel", UiKit.style(Color(0.04, 0.07, 0.12, 0.86), 8, UiKit.LINE, Vector2(14, 10)))
	custom_minimum_size.x = 330
	add_child(_body)
	visible = false


func _ready() -> void:
	Game.missions.started.connect(func(_id: String) -> void: refresh())
	Game.missions.progress_changed.connect(refresh)
	Game.missions.aborted.connect(refresh)
	Game.missions.completed.connect(func(_r: Dictionary) -> void: refresh())
	Game.state_loaded.connect(refresh)
	refresh()


func refresh() -> void:
	var r := Game.missions
	visible = allowed and not r.active.is_empty()
	if not visible:
		return
	UiKit.clear(_body)
	var m := r.active
	_body.add_child(UiKit.hbox([UiKit.icon_rect("target", 18, UiKit.CYAN), UiKit.expand(UiKit.label(m.title, 16, UiKit.TEXT, "bold"))]))
	_body.add_child(UiKit.label(r.bench.title, 12, UiKit.MUTED))
	for k in r.state.size():
		var ok: bool = r.state[k].ok
		var t := UiKit.para(m.checks[k].text, 14, UiKit.MUTED if ok else UiKit.TEXT)
		t.custom_minimum_size.x = 270
		_body.add_child(UiKit.hbox([UiKit.icon_rect("check" if ok else "minus", 15, UiKit.GREEN if ok else Color(UiKit.MUTED, 0.7)), t]))
		var ask: Dictionary = m.checks[k].get("ask", {})
		if not ask.is_empty() and not ok:
			var le := LineEdit.new()
			le.placeholder_text = ask.get("unit", "value")
			le.custom_minimum_size.x = 120
			le.text_submitted.connect(func(s: String) -> void:
				var v := Eng.parse(s)
				if is_nan(v):
					Game.notify.emit("'%s' is not a number. Examples: 4.98, 1k5, 12m" % s, 1)
				else:
					r.submit_answer(ask.id, v)
					Game.notify.emit("Answer recorded: %s %s" % [Eng.fmt(v), ask.get("unit", "")], 0))
			_body.add_child(UiKit.hbox([UiKit.label("Your result", 13, UiKit.MUTED), le, UiKit.label("Enter to submit", 12, UiKit.MUTED)]))
	for h: String in r.shown_hints():
		var hl := UiKit.para(h, 13, Color("ffd9a0"))
		hl.custom_minimum_size.x = 280
		_body.add_child(UiKit.hbox([UiKit.icon_rect("bulb", 15, UiKit.ORANGE), hl]))
	if r.hints_used < r.hints_total():
		_body.add_child(UiKit.label("Journal [%s] has %d more hint%s" % [Settings.key_name("journal"), r.hints_total() - r.hints_used, "" if r.hints_total() - r.hints_used == 1 else "s"], 12, UiKit.MUTED))
	reset_size()
