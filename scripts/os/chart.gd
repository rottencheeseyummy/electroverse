class_name TimeChart
extends Control
## Line chart of received samples over time.

var series := PackedVector2Array()
var now := 0.0
var unit := ""
var limits: Array = []               ## horizontal alarm lines
var span := 60.0
var color := UiKit.CYAN


func _init() -> void:
	custom_minimum_size = Vector2(200, 130)
	clip_contents = true


func _draw() -> void:
	var f := UiKit.font()
	var r := Rect2(46, 8, size.x - 56, size.y - 30)
	draw_rect(r, UiKit.BG)
	if series.is_empty():
		draw_string(f, r.get_center() + Vector2(-r.size.x * 0.5, 4), "Waiting for messages", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, UiKit.MUTED)
		return
	var t0 := maxf(now - span, 0.0)
	var lo := INF
	var hi := -INF
	for p in series:
		if p.x >= t0 - 5.0:
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
	if lo == INF:
		lo = series[-1].y
		hi = lo
	for l: float in limits:
		lo = minf(lo, l)
		hi = maxf(hi, l)
	var pad := maxf((hi - lo) * 0.12, 0.5)
	lo -= pad
	hi += pad
	var st := _nice((hi - lo) / 4.0)
	var y := ceilf(lo / st) * st
	while y <= hi:
		var py := r.end.y - (y - lo) / (hi - lo) * r.size.y
		draw_line(Vector2(r.position.x, py), Vector2(r.end.x, py), Color(UiKit.LINE, 0.55))
		draw_string(f, Vector2(0, py + 4), String.num(y, 2 if st < 0.1 else (1 if st < 1.0 else 0)), HORIZONTAL_ALIGNMENT_RIGHT, 41, 11, UiKit.MUTED)
		y += st
	for k in 4:
		var px := r.position.x + r.size.x * k / 3.0
		draw_string(f, Vector2(clampf(px - 30, 0, size.x - 60), size.y - 6), "now" if k == 3 else "-%d s" % roundi(span * (3 - k) / 3.0), HORIZONTAL_ALIGNMENT_CENTER, 60, 11, UiKit.MUTED)
	for l: float in limits:
		var py := r.end.y - (l - lo) / (hi - lo) * r.size.y
		draw_dashed_line(Vector2(r.position.x, py), Vector2(r.end.x, py), UiKit.ORANGE, 1.5, 6.0)
	var pts := PackedVector2Array()
	for p in series:
		if p.x >= t0 - 5.0:
			pts.append(Vector2(r.position.x + (p.x - t0) / span * r.size.x, r.end.y - (p.y - lo) / (hi - lo) * r.size.y))
	if pts.size() > 1:
		draw_polyline(pts, color, 2.0, true)
	if not pts.is_empty():
		draw_circle(pts[-1], 3.5, color)


static func _nice(x: float) -> float:
	var e := pow(10.0, floorf(log(x) / log(10.0)))
	var m := x / e
	return (1.0 if m <= 1.0 else (2.0 if m <= 2.0 else (5.0 if m <= 5.0 else 10.0))) * e
