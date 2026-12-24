class_name ScopeScreen
extends Control
## Draws the traces held by an oscilloscope model. Used on the instrument's
## glass in the 3D world and enlarged in the bench inspector.

const COL := [Color("ffd23f"), Color("3fd0ff")]

var inst: ComponentInstance


func setup(p: ComponentInstance) -> void:
	inst = p


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("040a10"))
	if inst == null:
		return
	var m := inst.model as InstrumentModels.OscilloscopeModel
	var f := UiKit.font("mono")
	var fs := maxi(11, int(size.y * 0.045))
	var top := fs * 1.7
	var g := Rect2(6, top, size.x - 12, size.y - top - fs * 3.2)
	for k in 11:
		var x := g.position.x + g.size.x * k / 10.0
		draw_line(Vector2(x, g.position.y), Vector2(x, g.end.y), Color(0.35, 0.5, 0.6, 0.6 if k == 5 else 0.25))
	for k in 9:
		var y := g.position.y + g.size.y * k / 8.0
		draw_line(Vector2(g.position.x, y), Vector2(g.end.x, y), Color(0.35, 0.5, 0.6, 0.6 if k == 4 else 0.25))
	for c in 2:
		var d := m.traces[c]
		if d.is_empty():
			continue
		var vdiv := float(m.setting("v%d" % (c + 1)))
		var off := float(m.setting("pos%d" % (c + 1)))
		var pts := PackedVector2Array()
		for k in d.size():
			if is_nan(d[k]):
				continue
			var y := g.get_center().y - (d[k] / vdiv + off) * g.size.y / 8.0
			pts.append(Vector2(g.position.x + g.size.x * k / maxf(d.size() - 1, 1), clampf(y, g.position.y, g.end.y)))
		if pts.size() > 1:
			draw_polyline(pts, COL[c], maxf(size.y / 220.0, 1.2), true)
		draw_string(f, Vector2(g.position.x + 2, clampf(g.get_center().y - off * g.size.y / 8.0, g.position.y + fs, g.end.y)), str(c + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COL[c])
	var tch := 0 if m.setting("tch") == "CH1" else 1
	var ty := g.get_center().y - (float(m.setting("trig")) / float(m.setting("v%d" % (tch + 1))) + float(m.setting("pos%d" % (tch + 1)))) * g.size.y / 8.0
	if ty > g.position.y and ty < g.end.y:
		draw_colored_polygon(PackedVector2Array([Vector2(g.end.x, ty), Vector2(g.end.x + 6, ty - 5), Vector2(g.end.x + 6, ty + 5)]), Color("ff9d3f"))
	draw_string(f, Vector2(8, fs * 1.2), m.mode_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("7dff9a") if m.mode_text != "STOP" else Color("ff6b5e"))
	draw_string(f, Vector2(0, fs * 1.2), "M %s   T %s %s" % [m.get_control("tdiv"), m.setting("tch"), ComponentModel.fmt(float(m.setting("trig")), "V")], HORIZONTAL_ALIGNMENT_RIGHT, size.x - 8, fs, Color("c8d6e5"))
	for c in 2:
		var s := m.stats[c]
		var t := "CH%d %s/div" % [c + 1, m.get_control("v%d" % (c + 1))]
		if not s.is_empty():
			t += "  Vpp %s  mean %s  f %s" % [ComponentModel.fmt(s.vpp, "V"), ComponentModel.fmt(s.mean, "V"), ComponentModel.fmt(s.freq, "Hz") if s.freq > 0.0 else "---"]
		draw_string(f, Vector2(8, size.y - fs * (1.75 - 1.3 * c)), t, HORIZONTAL_ALIGNMENT_LEFT, size.x - 12, fs, COL[c])
