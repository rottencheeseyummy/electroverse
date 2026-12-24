class_name ReportUi
extends OverlayDialog
## Technical evaluation shown after an assignment.

var report := {}


func _ready() -> void:
	setup("Assignment complete", "trophy", Vector2(700, 580))
	var g := UiKit.label(report.grade, 72, UiKit.GREEN if report.score >= 78 else UiKit.ORANGE, "bold")
	body.add_child(UiKit.hbox([g, UiKit.vbox([UiKit.label(report.title, 21, UiKit.TEXT, "bold"), UiKit.label("%d of 100 points" % report.score, 16),
		UiKit.label("+%d XP   +%d credits   time %d:%02d" % [report.xp, report.credits, int(report.time / 60.0), int(report.time) % 60], 14, UiKit.CYAN)])], 22))
	var l := VBoxContainer.new()
	l.add_child(UiKit.label("Technical evaluation", 15, UiKit.CYAN, "medium"))
	l.add_child(_line(true, "All completion conditions met in the simulation", ""))
	for i: Dictionary in report.items:
		l.add_child(_line(i.ok, i.text, i.why))
	if report.hints > 0:
		l.add_child(_line(false, "%d hint%s used" % [report.hints, "" if report.hints == 1 else "s"], ""))
	if report.destroyed > 0:
		l.add_child(_line(false, "%d component%s destroyed on the way" % [report.destroyed, "" if report.destroyed == 1 else "s"], ""))
	if report.explain != "":
		l.add_child(UiKit.label("Why it works", 15, UiKit.CYAN, "medium"))
		l.add_child(UiKit.para(report.explain, 15, UiKit.TEXT))
	body.add_child(UiKit.expand(UiKit.scroll(l), true, true))
	body.add_child(UiKit.hbox([UiKit.spacer(), UiKit.primary(UiKit.button("Continue", func() -> void: closed.emit(), "check"))]))


func _line(ok: bool, t: String, why: String) -> Control:
	return UiKit.hbox([UiKit.icon_rect("check" if ok else "close", 16, UiKit.GREEN if ok else UiKit.ORANGE), UiKit.para(t + ("  " + why if why != "" and not ok else ""), 14, UiKit.TEXT)])
