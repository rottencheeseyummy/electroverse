class_name PresentationUi
extends OverlayDialog
## Project presentation: the review board examines a running bench.

var _bench := OptionButton.new()
var _out := VBoxContainer.new()
var _ids: Array[String] = []


func _ready() -> void:
	setup("Project presentation", "project", Vector2(860, 640))
	for b: Bench in Game.benches.values():
		_bench.add_item(b.title)
		_ids.append(b.id)
	body.add_child(UiKit.para("Choose a workplace and present it. The board reads the running simulation: outputs, faults, component stress, control program, networking and protection. An improved score earns credits.", 14))
	body.add_child(UiKit.hbox([_bench, UiKit.primary(UiKit.button("Present project", present, "play")), UiKit.spacer()]))
	body.add_child(UiKit.expand(UiKit.scroll(_out), true, true))


func present() -> void:
	UiKit.clear(_out)
	var id := _ids[_bench.selected]
	var b: Bench = Game.benches[id]
	if b.sim.graph.components.is_empty():
		_out.add_child(UiKit.para("%s is empty. Build something first." % b.title, 15, UiKit.ORANGE))
		return
	var items := ProjectReview.evaluate(b)
	var t := ProjectReview.total(items)
	_out.add_child(UiKit.hbox([UiKit.label(str(t), 58, UiKit.GREEN if t >= 70 else UiKit.ORANGE, "bold"), UiKit.label("of 100 points\n%s" % b.title, 16)], 16))
	for i in items:
		var pb := ProgressBar.new()
		pb.max_value = i.max
		pb.value = i.points
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(150, 12)
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var l := UiKit.label(i.text, 14, UiKit.TEXT, "medium")
		l.custom_minimum_size.x = 170
		_out.add_child(UiKit.hbox([l, pb, UiKit.label("%d/%d" % [i.points, i.max], 13, UiKit.MUTED, "mono"), UiKit.para(i.note, 13)], 12))
	var best: Dictionary = Game.career.stats.get_or_add("reviews", {})
	var gain := maxi(t - int(best.get(id, 0)), 0) / 2
	if gain > 0:
		best[id] = t
		Game.career.credits += gain
		_out.add_child(UiKit.label("New best result for this workplace: +%d credits" % gain, 15, UiKit.GREEN))
		Sfx.ui("success")
	if main and main.has_method("project_slide"):
		main.project_slide("presentation", "[font_size=34][b]%s[/b][/font_size]\n\n[font_size=56]%d / 100[/font_size]" % [b.title, t])
