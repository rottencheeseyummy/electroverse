class_name CareerUi
extends OverlayDialog
## Assignment journal: levels, missions, requirements, hints and results.

const KINDS := {"guided": "Guided lesson", "graded": "Graded assignment", "trouble": "Troubleshooting", "project": "Engineering project"}
const KIND_ICON := {"guided": "book", "graded": "target", "trouble": "search", "project": "project"}

var _list := Tree.new()
var _detail := VBoxContainer.new()
var _sel := ""


func _ready() -> void:
	setup("Career and assignments", "trophy", Vector2(1120, 720))
	var c := Game.career
	var pb := ProgressBar.new()
	pb.max_value = 1.0
	pb.value = c.level_progress()
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(240, 12)
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var next := "highest level" if c.level() >= Career.THRESHOLDS.size() else "%d XP to level %d" % [Career.THRESHOLDS[c.level()] - c.xp, c.level() + 1]
	body.add_child(UiKit.hbox([UiKit.label("Level %d  %s" % [c.level(), c.level_name()], 17, UiKit.CYAN, "medium"), pb, UiKit.label("%d XP, %s" % [c.xp, next], 13, UiKit.MUTED), UiKit.spacer(),
		UiKit.label("%d credits   %d of %d assignments" % [c.credits, c.results.size(), MissionRunner.order().size()], 13, UiKit.MUTED)], 14))
	var row := UiKit.hbox([], 14)
	UiKit.expand(row, true, true)
	body.add_child(row)
	_list.hide_root = true
	_list.columns = 2
	_list.set_column_expand(1, false)
	_list.set_column_custom_minimum_width(1, 54)
	_list.custom_minimum_size.x = 400
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func() -> void:
		var it := _list.get_selected()
		if it and it.get_metadata(0) != null:
			_sel = it.get_metadata(0)
			_show())
	row.add_child(_list)
	var sc := UiKit.scroll(_detail)
	UiKit.expand(sc, true, true)
	row.add_child(sc)
	_sel = Game.missions.active.get("id", "")
	if _sel == "":
		for id in MissionRunner.order():
			if not c.results.has(id) and Game.missions.is_unlocked(MissionRunner.get_mission(id)):
				_sel = id
				break
	_fill()
	_show()


func _fill() -> void:
	_list.clear()
	var root := _list.create_item()
	for l in range(1, Career.LEVELS.size() + 1):
		var h := _list.create_item(root)
		h.set_text(0, "Level %d  %s" % [l, Career.LEVELS[l - 1]])
		h.set_selectable(0, false)
		h.set_selectable(1, false)
		h.set_custom_color(0, UiKit.CYAN)
		var open := Game.mode == Game.Mode.FREE or l <= Game.career.level()
		h.collapsed = not open
		for m in MissionRunner.of_level(l):
			var i := _list.create_item(h)
			i.set_text(0, m.title)
			i.set_icon(0, UiKit.icon(KIND_ICON.get(m.kind, "target") if open else "lock"))
			i.set_icon_max_width(0, 15)
			i.set_metadata(0, m.id)
			i.set_selectable(1, false)
			var r: Dictionary = Game.career.results.get(m.id, {})
			i.set_text(1, MissionRunner.grade(r.score) if not r.is_empty() else "")
			i.set_custom_color(1, UiKit.GREEN)
			i.set_text_alignment(1, HORIZONTAL_ALIGNMENT_CENTER)
			if Game.missions.active.get("id", "") == m.id:
				i.set_custom_color(0, UiKit.ORANGE)
			elif not open:
				i.set_custom_color(0, UiKit.MUTED)
			if m.id == _sel:
				i.select(0)
				_list.scroll_to_item.call_deferred(i)


func _show() -> void:
	UiKit.clear(_detail)
	var m := MissionRunner.get_mission(_sel)
	if m.is_empty():
		_detail.add_child(UiKit.para("Choose an assignment on the left."))
		return
	var r := Game.missions
	var active: bool = r.active.get("id", "") == m.id
	_detail.add_child(UiKit.label(m.title, 23, UiKit.TEXT, "bold"))
	_detail.add_child(UiKit.label("%s   %s   %d XP, %d credits" % [KINDS.get(m.kind, m.kind), Game.benches[m.bench].title if Game.benches.has(m.bench) else m.bench, m.xp, m.get("credits", 0)], 13, UiKit.CYAN))
	_text("Engineering context", m.context)
	_text("Objective", m.objective)
	if not (m.get("needs", {}) as Dictionary).is_empty():
		var t := PackedStringArray()
		for k: String in m.needs:
			t.append("%d × %s" % [m.needs[k], ComponentLibrary.get_def(k).display_name])
		_text("Required components", ", ".join(t))
	_text("Expected behaviour", m.expected)
	_detail.add_child(UiKit.label("Completion conditions", 14, UiKit.CYAN, "medium"))
	for k in m.checks.size():
		var ok: bool = active and r.state[k].ok
		_detail.add_child(UiKit.hbox([UiKit.icon_rect("check" if ok else "minus", 14, UiKit.GREEN if ok else UiKit.MUTED), UiKit.para(m.checks[k].text, 14, UiKit.TEXT)]))
	if not (m.get("quality", []) as Array).is_empty():
		var q := PackedStringArray()
		for x: Dictionary in m.quality:
			q.append(x.text)
		_text("Technical evaluation", ", ".join(q))
	if active:
		_detail.add_child(UiKit.label("Hints (each costs 5 points)", 14, UiKit.CYAN, "medium"))
		for h: String in r.shown_hints():
			_detail.add_child(UiKit.hbox([UiKit.icon_rect("bulb", 15, UiKit.ORANGE), UiKit.para(h, 14, Color("ffd9a0"))]))
		if r.hints_used < r.hints_total():
			_detail.add_child(UiKit.hbox([UiKit.button("Show a hint", func() -> void:
				r.next_hint()
				_show(), "bulb"), UiKit.spacer()]))
		else:
			_detail.add_child(UiKit.para("All hints are shown."))
	var old: Dictionary = Game.career.results.get(m.id, {})
	if not old.is_empty():
		_text("Best result", "Grade %s, %d points, %d attempts" % [MissionRunner.grade(old.score), old.score, old.count])
	var row := UiKit.hbox([], 10)
	if active:
		row.add_child(UiKit.button("Give up assignment", func() -> void:
			r.abort()
			_fill()
			_show(), "close"))
	else:
		var b := UiKit.primary(UiKit.button("Start assignment", _start, "play"))
		b.disabled = not r.is_unlocked(m)
		if b.disabled:
			b.text = "Unlocks at level %d" % int(m.level)
		row.add_child(b)
	_detail.add_child(row)


func _text(h: String, t: String) -> void:
	_detail.add_child(UiKit.label(h, 14, UiKit.CYAN, "medium"))
	_detail.add_child(UiKit.para(t, 14, UiKit.TEXT))


func _start() -> void:
	var m := MissionRunner.get_mission(_sel)
	var go := func() -> void:
		var why := Game.missions.start(_sel)
		if why != "":
			Game.notify.emit(why, 1)
			return
		if m.bench == "" or not Game.benches.has(m.bench):
			return
		Game.notify.emit("Assignment started. Workplace: %s." % Game.benches[m.bench].title, 0)
		closed.emit()
	if m.has("setup") and not Game.benches[m.bench].sim.graph.components.is_empty():
		var d := ConfirmationDialog.new()
		d.title = "Prepare the workplace"
		d.dialog_text = "This assignment sets up its own circuit.\nEverything on %s goes back to the inventory first." % Game.benches[m.bench].title
		d.ok_button_text = "Clear and start"
		d.theme = theme
		d.confirmed.connect(go)
		add_child(d)
		d.popup_centered()
	else:
		go.call()
