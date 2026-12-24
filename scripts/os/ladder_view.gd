class_name LadderView
extends Control
## Draws and edits the rungs of a ladder program. With a running PLC attached
## it shows the power flow computed by the last scan.

signal edited
signal cell_selected

const CW := 92.0
const RH := 58.0
const LEFT := 54.0
const HEAD := 30.0

var prog: LadderProgram
var live: LadderProgram              ## program running in the PLC, or null
var sel_rung := 0
var sel := Vector2i(0, 0)            ## row, column
var _tops: Array[float] = []
var _hover_link := {}


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(LEFT + CW * LadderProgram.COLS + 30, 300)


func set_program(p: LadderProgram) -> void:
	prog = p
	sel_rung = 0
	sel = Vector2i.ZERO
	relayout()


## Rows used by a rung (at least one, plus one free row while selected).
func rows_of(k: int) -> int:
	var n := 1
	for c: String in prog.rungs[k].cells:
		n = maxi(n, int(c.get_slice(",", 0)) + 1)
	if k == sel_rung:
		n = maxi(n + 1, sel.x + 1)
	return mini(n, LadderProgram.ROWS)


func relayout() -> void:
	_tops.clear()
	var y := 8.0
	for k in prog.rungs.size():
		_tops.append(y)
		y += HEAD + rows_of(k) * RH + 12.0
	custom_minimum_size.y = maxf(y + 20.0, 120.0)
	queue_redraw()


func current_cell() -> Dictionary:
	if sel_rung >= prog.rungs.size():
		return {}
	return prog.rungs[sel_rung].cells.get("%d,%d" % [sel.x, sel.y], {})


func _hit(p: Vector2) -> Dictionary:
	for k in prog.rungs.size():
		var top := _tops[k] + HEAD
		if p.y >= _tops[k] and p.y < top + rows_of(k) * RH:
			var col := clampi(int((p.x - LEFT) / CW), 0, LadderProgram.COLS - 1)
			return {"rung": k, "row": clampi(int((p.y - top) / RH), 0, LadderProgram.ROWS - 1), "col": col, "head": p.y < top}
	return {}


func _link_hit(p: Vector2) -> Dictionary:
	for k in prog.rungs.size():
		for r in rows_of(k) - 1:
			for c in range(1, LadderProgram.COLS):
				if Rect2(LEFT + c * CW - 7, _tops[k] + HEAD + r * RH + RH * 0.5 + 10, 14, RH - 20).has_point(p):
					return {"rung": k, "row": r, "col": c}
	return {}


func toggle_link(rung: int, row: int, col: int) -> void:
	var l: Dictionary = prog.rungs[rung].links
	var key := "%d,%d" % [row, col]
	if l.has(key):
		l.erase(key)
	else:
		l[key] = true
	edited.emit()
	queue_redraw()


func _gui_input(ev: InputEvent) -> void:
	if prog == null:
		return
	if ev is InputEventMouseMotion:
		var h := _link_hit(ev.position)
		if h != _hover_link:
			_hover_link = h
			queue_redraw()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		var l := _link_hit(ev.position)
		if not l.is_empty():
			toggle_link(l.rung, l.row, l.col)
			accept_event()
			return
		var h := _hit(ev.position)
		if not h.is_empty():
			sel_rung = h.rung
			sel = Vector2i(h.row, h.col)
			relayout()
			cell_selected.emit()
		accept_event()
	elif ev is InputEventKey and ev.pressed:
		var d: Vector2i = {KEY_LEFT: Vector2i(0, -1), KEY_RIGHT: Vector2i(0, 1), KEY_UP: Vector2i(-1, 0), KEY_DOWN: Vector2i(1, 0)}.get(ev.keycode, Vector2i.ZERO)
		if d != Vector2i.ZERO:
			sel = Vector2i(clampi(sel.x + d.x, 0, LadderProgram.ROWS - 1), clampi(sel.y + d.y, 0, LadderProgram.COLS - 1))
			relayout()
			cell_selected.emit()
			accept_event()
		elif ev.is_action("delete_item") or ev.keycode == KEY_BACKSPACE:
			put("")
			accept_event()


## Writes an instruction into the selected cell; "" clears it. Outputs go to
## the last column and the gap in front of them is wired.
func put(type: String, addr := "", preset := 0.0) -> void:
	if prog.rungs.is_empty():
		return
	var r := prog.rungs[sel_rung]
	if type == "":
		r.cells.erase("%d,%d" % [sel.x, sel.y])
	else:
		if type in LadderProgram.OUTPUTS and sel.y != LadderProgram.COLS - 1:
			for c in range(sel.y, LadderProgram.COLS - 1):
				if not r.cells.has("%d,%d" % [sel.x, c]):
					LadderProgram.put(r, sel.x, c, "WIRE")
			sel.y = LadderProgram.COLS - 1
		LadderProgram.put(r, sel.x, sel.y, type, addr, preset)
		if type in LadderProgram.CONTACTS or type == "WIRE":
			sel.y = mini(sel.y + 1, LadderProgram.COLS - 1)
	edited.emit()
	relayout()
	cell_selected.emit()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG)
	if prog == null:
		return
	var f := UiKit.font("mono")
	var x0 := LEFT
	var x1 := LEFT + CW * LadderProgram.COLS
	for k in prog.rungs.size():
		var rung := prog.rungs[k]
		var top := _tops[k] + HEAD
		var rows := rows_of(k)
		if k == sel_rung:
			draw_rect(Rect2(4, _tops[k], x1 + 14, HEAD + rows * RH + 4), Color(UiKit.PANEL2, 0.45))
		draw_string(UiKit.font("bold"), Vector2(12, _tops[k] + 20), "%03d" % (k + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.CYAN)
		draw_string(UiKit.font(), Vector2(x0, _tops[k] + 20), rung.comment, HORIZONTAL_ALIGNMENT_LEFT, x1 - x0, 13, UiKit.MUTED)
		draw_line(Vector2(x0, top + 4), Vector2(x0, top + rows * RH - 6), UiKit.GREEN if live else UiKit.TEXT, 3.0)
		draw_line(Vector2(x1, top + 4), Vector2(x1, top + rows * RH - 6), UiKit.TEXT, 3.0)
		for r in rows:
			var y := top + r * RH + RH * 0.5
			for c in LadderProgram.COLS:
				var key := "%d,%d" % [r, c]
				var x := x0 + c * CW
				var on: bool = live != null and live.power.get("%d:%s" % [k, key], false)
				var col := UiKit.GREEN if on else UiKit.TEXT
				if k == sel_rung and sel == Vector2i(r, c):
					draw_rect(Rect2(x + 2, y - RH * 0.5 + 2, CW - 4, RH - 4), Color(UiKit.CYAN, 0.16))
					draw_rect(Rect2(x + 2, y - RH * 0.5 + 2, CW - 4, RH - 4), UiKit.CYAN, false, 1.4)
				if rung.cells.has(key):
					_cell(rung.cells[key], x, y, col, f)
				if c > 0 and r < rows - 1:
					var a := Vector2(x, y)
					var b := Vector2(x, y + RH)
					if rung.links.has(key):
						draw_line(a, b, col, 2.0)
						draw_circle(a, 3.0, col)
						draw_circle(b, 3.0, col)
					elif _hover_link.get("rung", -1) == k and _hover_link.row == r and _hover_link.col == c:
						draw_dashed_line(a, b, UiKit.CYAN, 1.5, 5.0)


func _bit(a: String) -> bool:
	return live != null and live.bit(a)


func _cell(cell: Dictionary, x: float, y: float, col: Color, f: Font) -> void:
	var m := x + CW * 0.5
	if cell.t == "WIRE":
		draw_line(Vector2(x, y), Vector2(x + CW, y), col, 2.0)
		return
	var on := _bit(cell.a)
	var hot := UiKit.GREEN if on else UiKit.TEXT
	draw_string(f, Vector2(x, y - 15), cell.a, HORIZONTAL_ALIGNMENT_CENTER, CW, 13, hot if live else UiKit.TEXT)
	if cell.t in LadderProgram.CONTACTS:
		draw_line(Vector2(x, y), Vector2(m - 9, y), col, 2.0)
		var passes: bool = live != null and ((on and cell.t != "NC") or (not on and cell.t == "NC"))
		var pc := UiKit.GREEN if passes else UiKit.TEXT
		draw_line(Vector2(m + 9, y), Vector2(x + CW, y), UiKit.GREEN if passes and col == UiKit.GREEN else UiKit.TEXT, 2.0)
		draw_line(Vector2(m - 9, y - 11), Vector2(m - 9, y + 11), pc, 2.4)
		draw_line(Vector2(m + 9, y - 11), Vector2(m + 9, y + 11), pc, 2.4)
		if cell.t == "NC":
			draw_line(Vector2(m - 12, y + 11), Vector2(m + 12, y - 11), pc, 2.0)
		elif cell.t == "RISE":
			draw_string(f, Vector2(m - 8, y + 5), "↑", HORIZONTAL_ALIGNMENT_CENTER, 16, 14, pc)
		return
	draw_line(Vector2(x, y), Vector2(m - 14, y), col, 2.0)
	draw_line(Vector2(m + 14, y), Vector2(x + CW, y), col, 2.0)
	if cell.t in ["COIL", "SET", "RESET"]:
		draw_arc(Vector2(m, y), 13, 0, TAU, 28, hot if live else UiKit.TEXT, 2.0, true)
		if cell.t != "COIL":
			draw_string(f, Vector2(m - 12, y + 5), cell.t[0], HORIZONTAL_ALIGNMENT_CENTER, 24, 14, UiKit.TEXT)
		return
	draw_rect(Rect2(m - 24, y - 12, 48, 24), UiKit.BG)
	draw_rect(Rect2(m - 24, y - 12, 48, 24), hot if live else UiKit.TEXT, false, 2.0)
	draw_string(f, Vector2(m - 24, y + 5), cell.t, HORIZONTAL_ALIGNMENT_CENTER, 48, 13, UiKit.TEXT)
	if cell.t == "RES":
		return
	var note := ("%.1f s" % cell.p) if cell.t in ["TON", "TOF"] else str(int(cell.p))
	if live:
		var d: Dictionary = live.timers.get(cell.a, {}) if cell.t in ["TON", "TOF"] else live.counters.get(cell.a, {})
		var acc := float(d.get("acc", 0.0))
		note = ("%.1f/%.1f s" % [minf(acc, cell.p), cell.p]) if cell.t in ["TON", "TOF"] else "%d/%d" % [int(acc), int(cell.p)]
	draw_string(f, Vector2(x, y + 25), note, HORIZONTAL_ALIGNMENT_CENTER, CW, 11, UiKit.MUTED)
