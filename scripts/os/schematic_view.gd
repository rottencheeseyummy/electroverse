class_name SchematicView
extends Control
## Interactive drawing of a CircuitGraph. It stores nothing electrical itself:
## positions live in ComponentInstance.sch, everything else is read from the
## simulation that also drives the 3D bench.

signal selection_changed(id: String, wire: int)
signal message(text: String)
signal request_add(type: String, at: Vector2, rot: int)
signal request_connect(a: String, b: String)
signal request_remove(id: String)
signal request_unwire(uid: int)
signal request_undo_point
signal context_requested(at: Vector2)

const GRID := 10.0
const PIN_R := 9.0

var sim: CircuitSimulation
var view := Vector2.ZERO             ## world position at the control centre
var zoom := 1.0
var selected := ""
var wire := -1
var show_v := true
var show_i := true
var placing := ""
var place_rot := 0
var _links: Array[Dictionary] = []   ## {a, b, uid (-1 = joined on the breadboard), root}
var _dirty := true
var _mouse := Vector2.ZERO
var _from := ""
var _hover_pin := ""
var _drag := {}
var _t := 0.0
var _amps := {}


func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP


func show_circuit(s: CircuitSimulation) -> void:
	if sim:
		sim.graph.topology_changed.disconnect(_mark)
		sim.graph.component_added.disconnect(_mark1)
	sim = s
	selected = ""
	wire = -1
	_from = ""
	if sim:
		sim.graph.topology_changed.connect(_mark)
		sim.graph.component_added.connect(_mark1)
		arrange(false)
		fit()
	_mark()


func _mark() -> void:
	_dirty = true
	queue_redraw()


func _mark1(_id: String) -> void:
	_mark()


# --- geometry -----------------------------------------------------------------------

func parts() -> Array[ComponentInstance]:
	var out: Array[ComponentInstance] = []
	if sim:
		for c: ComponentInstance in sim.graph.components.values():
			if c.def.model != "breadboard":
				out.append(c)
	return out


func to_screen(p: Vector2) -> Vector2:
	return (p - view) * zoom + size * 0.5


func to_world(p: Vector2) -> Vector2:
	return (p - size * 0.5) / zoom + view


static func pos_of(c: ComponentInstance) -> Vector2:
	return Vector2(c.sch.get("x", 0.0), c.sch.get("y", 0.0))


func pin_world(key: String) -> Vector2:
	var c := sim.graph.get_component(CircuitGraph.key_component(key))
	var l := SchSymbols.layout(c.def)
	return pos_of(c) + (l.pins.get(CircuitGraph.key_pin(key), Vector2.ZERO) as Vector2).rotated(int(c.sch.get("rot", 0)) * PI / 2.0).round()


func _bounds(c: ComponentInstance) -> Rect2:
	var l := SchSymbols.layout(c.def)
	var r: Rect2 = l.rect
	for p: Vector2 in l.pins.values():
		r = r.expand(p)
	var o := Rect2(r.position.rotated(int(c.sch.get("rot", 0)) * PI / 2.0), Vector2.ZERO)
	for p: Vector2 in [r.end, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y)]:
		o = o.expand(p.rotated(int(c.sch.get("rot", 0)) * PI / 2.0))
	o.position += pos_of(c)
	return o


## Gives parts without a schematic position a place. all = redo everything.
func arrange(all: bool) -> void:
	var todo: Array[ComponentInstance] = []
	var used: Array[Rect2] = []
	for c in parts():
		if all or not c.sch.has("x"):
			todo.append(c)
		else:
			used.append(_bounds(c).grow(24))
	if todo.is_empty():
		return
	# breadth-first from the supplies, so that signal flow runs left to right
	var column := {}
	var queue: Array[ComponentInstance] = []
	for c in todo:
		if c.def.symbol in ["supply", "battery", "vsource", "isource", "mcu", "supply_ac"] or c.def.category == "Power":
			column[c.id] = 0
			queue.append(c)
	if queue.is_empty():
		column[todo[0].id] = 0
		queue.append(todo[0])
	var pending := todo.duplicate()
	while not queue.is_empty() or pending.any(func(x: ComponentInstance) -> bool: return not column.has(x.id)):
		if queue.is_empty():
			for x: ComponentInstance in pending:
				if not column.has(x.id):
					column[x.id] = 0
					queue.append(x)
					break
		var c: ComponentInstance = queue.pop_front()
		for p in c.def.pins:
			for k in sim.graph.terminals_on_net(c.key(p.n)):
				var o := CircuitGraph.key_component(k)
				if not column.has(o) and pending.has(sim.graph.get_component(o)):
					column[o] = mini(column[c.id] + 1, 5)
					queue.append(sim.graph.get_component(o))
	todo.sort_custom(func(a: ComponentInstance, b: ComponentInstance) -> bool: return column[a.id] < column[b.id])
	var x := 0.0
	var y := 0.0
	var col := -1
	var wide := 0.0
	for c in todo:
		c.sch = {"x": 0.0, "y": 0.0, "rot": 0}
		var b := _bounds(c)
		if column[c.id] != col or y + b.size.y > 760.0:
			col = column[c.id]
			x += wide + (90.0 if wide > 0.0 else 0.0)
			y = 0.0
			wide = 0.0
		var at := Vector2(x - b.position.x, y - b.position.y).snapped(Vector2(20, 20))
		c.sch.x = at.x
		c.sch.y = at.y
		var r := _bounds(c).grow(20)
		while used.any(func(u: Rect2) -> bool: return u.intersects(r)):
			c.sch.y += 40.0
			r = _bounds(c).grow(20)
		used.append(r)
		y = c.sch.y + b.end.y + 60.0
		wide = maxf(wide, b.size.x)
	queue_redraw()


func fit() -> void:
	var l := parts()
	if l.is_empty() or size.x < 10.0:
		view = Vector2.ZERO
		zoom = 1.0
		return
	var r := _bounds(l[0])
	for c in l:
		r = r.merge(_bounds(c))
	r = r.grow(50)
	view = r.get_center()
	zoom = clampf(minf(size.x / r.size.x, size.y / r.size.y), 0.25, 1.5)
	queue_redraw()


## Wires between component pins are drawn as they are. Pins that meet on a
## breadboard strip are joined by dashed links.
func _build_links() -> void:
	_dirty = false
	_links.clear()
	var nets := sim.graph.nets()
	for root: String in nets:
		var keys: Array = nets[root]
		if keys.size() < 2:
			continue
		var group := {}
		for k: String in keys:
			group[k] = k
		var find := func(k: String) -> String:
			while group[k] != k:
				k = group[k]
			return k
		for c in sim.graph.connections:
			if group.has(c.a) and group.has(c.b):
				_links.append({"a": c.a, "b": c.b, "uid": c.uid, "root": root, "color": CircuitGraph.WIRE_COLORS.get(c.color, UiKit.MUTED)})
				group[find.call(c.a)] = find.call(c.b)
		for k: String in keys:                 # commoned pins of one part (several GND)
			for o: String in keys:
				if k != o and CircuitGraph.key_component(k) == CircuitGraph.key_component(o):
					group[find.call(k)] = find.call(o)
		while true:
			var best := {}
			var bd := INF
			for i in keys.size():
				for j in range(i + 1, keys.size()):
					if find.call(keys[i]) != find.call(keys[j]):
						var d := pin_world(keys[i]).distance_to(pin_world(keys[j]))
						if d < bd:
							bd = d
							best = {"a": keys[i], "b": keys[j], "uid": -1, "root": root, "color": UiKit.MUTED}
			if best.is_empty():
				break
			_links.append(best)
			group[find.call(best.a)] = find.call(best.b)
	_lay_wires()


## Finds a tidy path for every link. While a part is dragged the quick
## two-bend route is used.
func _lay_wires() -> void:
	var r: WireRouter = null
	if not _drag.has("id") and _links.size() < 160:
		r = WireRouter.new()
		for c in parts():
			var l: Rect2 = SchSymbols.layout(c.def).rect
			var turn := int(c.sch.get("rot", 0)) * PI / 2.0
			var o := Rect2(l.position.rotated(turn).round(), Vector2.ZERO).expand(l.end.rotated(turn).round())
			o.position += pos_of(c)
			r.block(o)
			var b := _bounds(c)
			r.caption(Rect2(b.position + Vector2(0, -30), Vector2(maxf(70.0, b.size.x), 30)))
			r.caption(Rect2(Vector2(b.position.x, b.end.y), Vector2(60, 16)))
			for n: String in SchSymbols.layout(c.def).pins:
				r.pin(pin_world(c.key(n)), sim.graph.net_root(c.key(n)))
	for l in _links:
		var a := pin_world(l.a)
		var b := pin_world(l.b)
		l.pts = r.route(a, _pin_dir(l.a), b, _pin_dir(l.b), l.root) if r else PackedVector2Array()
		if l.pts.size() < 2:
			l.pts = _route(a, _pin_dir(l.a), b, _pin_dir(l.b))
		l.label = (a + b) * 0.5
		var best := -1.0
		for k in l.pts.size() - 1:
			var d: float = l.pts[k].distance_to(l.pts[k + 1])
			if d > best:
				best = d
				l.label = (l.pts[k] + l.pts[k + 1]) * 0.5


func _pin_dir(key: String) -> Vector2:
	var c := sim.graph.get_component(CircuitGraph.key_component(key))
	var p: Vector2 = SchSymbols.layout(c.def).pins.get(CircuitGraph.key_pin(key), Vector2.RIGHT)
	var d := Vector2(signf(p.x), 0) if absf(p.x) >= absf(p.y) or SchSymbols.layout(c.def).box else Vector2(0, signf(p.y))
	return d.rotated(int(c.sch.get("rot", 0)) * PI / 2.0).round()


func _route(a: Vector2, da: Vector2, b: Vector2, db: Vector2) -> PackedVector2Array:
	var p := a + da * GRID
	var q := b + db * GRID
	var pts := PackedVector2Array([a, p])
	if da.x != 0.0 and db.x != 0.0:
		if (q.x - p.x) * da.x >= 0.0 and (p.x - q.x) * db.x >= 0.0:
			var mx := snappedf((p.x + q.x) * 0.5, GRID)
			pts.append_array([Vector2(mx, p.y), Vector2(mx, q.y)])
		else:
			var my := snappedf((p.y + q.y) * 0.5, GRID)
			pts.append_array([Vector2(p.x, my), Vector2(q.x, my)])
	elif da.x != 0.0:
		pts.append(Vector2(q.x, p.y) if (q.x - p.x) * da.x >= 0.0 else Vector2(p.x, q.y))
	else:
		pts.append(Vector2(p.x, q.y) if (q.y - p.y) * da.y >= 0.0 else Vector2(q.x, p.y))
	pts.append_array([q, b])
	return pts


# --- picking -----------------------------------------------------------------------------

func pin_at(w: Vector2) -> String:
	var best := ""
	var bd := PIN_R
	for c in parts():
		if not _bounds(c).grow(PIN_R).has_point(w):
			continue
		for n: String in SchSymbols.layout(c.def).pins:
			var d := pin_world(c.key(n)).distance_to(w)
			if d < bd:
				bd = d
				best = c.key(n)
	return best


func part_at(w: Vector2) -> String:
	for c in parts():
		var l: Rect2 = SchSymbols.layout(c.def).rect
		if l.has_point((w - pos_of(c)).rotated(-int(c.sch.get("rot", 0)) * PI / 2.0)):
			return c.id
	return ""


func link_at(w: Vector2) -> Dictionary:
	for l in _links:
		var pts: PackedVector2Array = l.pts
		for k in pts.size() - 1:
			if Geometry2D.get_closest_point_to_segment(w, pts[k], pts[k + 1]).distance_to(w) < 5.0 / minf(zoom, 1.0):
				return l
	return {}


func select(id: String, w := -1) -> void:
	selected = id
	wire = w
	selection_changed.emit(id, w)
	queue_redraw()


func rotate_selected() -> void:
	if placing != "":
		place_rot = (place_rot + 1) % 4
	elif sim and sim.graph.get_component(selected):
		request_undo_point.emit()
		var c := sim.graph.get_component(selected)
		c.sch["rot"] = (int(c.sch.get("rot", 0)) + 1) % 4
		_dirty = true
	queue_redraw()


func delete_selected() -> void:
	if selected != "":
		request_remove.emit(selected)
		select("")
	elif wire >= 0:
		request_unwire.emit(wire)
		select("")


func start_place(type: String) -> void:
	placing = type
	place_rot = 0
	_from = ""
	grab_focus()


# --- input ----------------------------------------------------------------------------------

func _gui_input(ev: InputEvent) -> void:
	if sim == null:
		return
	if ev is InputEventMouseMotion:
		_mouse = ev.position
		var w := to_world(_mouse)
		if _drag.has("pan"):
			view -= ev.relative / zoom
		elif _drag.has("id"):
			var c := sim.graph.get_component(_drag.id)
			var p := (w - _drag.off).snapped(Vector2(GRID, GRID)) as Vector2
			if c and p != pos_of(c):
				if not _drag.moved:
					request_undo_point.emit()
				_drag.moved = true
				c.sch.x = p.x
				c.sch.y = p.y
				_dirty = true
		else:
			_hover_pin = pin_at(w)
			mouse_default_cursor_shape = Control.CURSOR_CROSS if _hover_pin != "" or _from != "" else Control.CURSOR_ARROW
		queue_redraw()
	elif ev is InputEventMouseButton:
		_mouse = ev.position
		_button(ev)
		queue_redraw()
		accept_event()
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.is_action("rotate"):
			rotate_selected()
		elif ev.is_action("delete_item") or ev.keycode == KEY_BACKSPACE:
			delete_selected()
		elif ev.keycode == KEY_ESCAPE and (placing != "" or _from != ""):
			placing = ""
			_from = ""
		elif ev.keycode == KEY_F:
			fit()
		else:
			return
		queue_redraw()
		accept_event()


func _button(ev: InputEventMouseButton) -> void:
	var w := to_world(ev.position)
	match ev.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if ev.pressed:
				zoom = clampf(zoom * (1.12 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 0.89), 0.2, 3.0)
				view += w - to_world(ev.position)
		MOUSE_BUTTON_MIDDLE:
			_drag = {"pan": true} if ev.pressed else {}
		MOUSE_BUTTON_RIGHT:
			if ev.pressed:
				if placing != "" or _from != "":
					placing = ""
					_from = ""
				else:
					var id := part_at(w)
					var l := link_at(w) if id == "" else {}
					select(id, int(l.get("uid", -1)))
					context_requested.emit(get_global_mouse_position())
		MOUSE_BUTTON_LEFT:
			if not ev.pressed:
				if _from != "" and _hover_pin != "" and _hover_pin != _from and _drag.has("wire"):
					_finish_wire(_hover_pin)
				_dirty = _dirty or _drag.get("moved", false)
				_drag = {}
				return
			grab_focus()
			if placing != "":
				request_add.emit(placing, w.snapped(Vector2(GRID, GRID)), place_rot)
				if not ev.shift_pressed:
					placing = ""
				return
			var pin := pin_at(w)
			if pin != "":
				if _from == "":
					_from = pin
					_drag = {"wire": true}
				else:
					_finish_wire(pin)
				return
			if _from != "":
				_from = ""
				return
			var id := part_at(w)
			if id != "":
				select(id)
				if ev.double_click:
					_operate(id)
				else:
					_drag = {"id": id, "off": w - pos_of(sim.graph.get_component(id)), "moved": false}
				return
			var l := link_at(w)
			if not l.is_empty():
				select("", int(l.uid))
				if l.uid < 0:
					message.emit("%s and %s are joined on the breadboard" % [l.a, l.b])
				return
			select("")
			_drag = {"pan": true}


func _finish_wire(to: String) -> void:
	if to != _from:
		request_connect.emit(_from, to)
	_from = ""


## Double click operates switches and buttons.
func _operate(id: String) -> void:
	var c := sim.graph.get_component(id)
	for ct: Dictionary in c.def.controls:
		if ct.type == "toggle":
			c.model.set_control(ct.name, not bool(c.model.get_control(ct.name)))
			return
		if ct.type == "momentary":
			c.model.set_control(ct.name, true)
			get_tree().create_timer(0.35).timeout.connect(func() -> void:
				if sim.graph.get_component(id):
					c.model.set_control(ct.name, false))
			return


# --- drawing ----------------------------------------------------------------------------------

func _process(dt: float) -> void:
	_t += dt
	if _t > 0.12 and sim and is_visible_in_tree():
		_t = 0.0
		_amps.clear()
		if show_i:
			for c in parts():
				if c.def.pins.size() == 2:
					for r: Array in c.model.readouts():
						if str(r[0]).to_lower().contains("current"):
							_amps[c.id] = str(r[1])
							break
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0a1322"))
	if zoom > 0.5:
		var a := to_world(Vector2.ZERO).snapped(Vector2(20, 20))
		var b := to_world(size)
		var y := a.y
		while y < b.y:
			var x := a.x
			while x < b.x:
				draw_rect(Rect2(to_screen(Vector2(x, y)), Vector2.ONE), Color(1, 1, 1, 0.12))
				x += 20.0
			y += 20.0
	if sim == null:
		return
	if _dirty:
		_build_links()
	var f := UiKit.font()
	var mono := UiKit.font("mono")
	draw_set_transform(size * 0.5 - view * zoom, 0, Vector2(zoom, zoom))
	var shown := {}
	var joints := {}
	for l in _links:
		var pts: PackedVector2Array = l.pts
		var col: Color = l.color.lightened(0.15) if l.color.get_luminance() > 0.06 else Color("77849b")
		if l.uid >= 0 and l.uid == wire:
			draw_polyline(pts, Color(UiKit.CYAN, 0.35), 7.0)
		if l.uid >= 0:
			draw_polyline(pts, col, 1.8, true)
		else:
			for k in pts.size() - 1:
				if pts[k] != pts[k + 1]:
					draw_dashed_line(pts[k], pts[k + 1], col, 1.4, 5.0)
		for k: String in [l.a, l.b]:
			joints[k] = int(joints.get(k, 0)) + 1
		if show_v and not shown.has(l.root):
			shown[l.root] = true
			var m: Vector2 = l.label
			var t := Eng.fmt(sim.voltage(l.a), "V")
			var w := mono.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_rect(Rect2(m + Vector2(-w / 2 - 3, -7), Vector2(w + 6, 14)), Color("0a1322", 0.85))
			draw_string(mono, m + Vector2(-w / 2, 4), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiKit.GREEN)
	for c in parts():
		var at := pos_of(c)
		var rot := int(c.sch.get("rot", 0)) * PI / 2.0
		var lay := SchSymbols.layout(c.def)
		var col := UiKit.TEXT
		if c.is_failed():
			col = UiKit.RED
		elif c.health == ComponentInstance.Health.WARNING:
			col = UiKit.ORANGE
		if c.id == selected:
			draw_rect(_bounds(c).grow(6), Color(UiKit.CYAN, 0.13))
			col = col.lerp(UiKit.CYAN, 0.6)
		draw_set_transform(size * 0.5 + (at - view) * zoom, rot, Vector2(zoom, zoom))
		SchSymbols.draw(self, c, col, 1.8)
		draw_set_transform(size * 0.5 - view * zoom, 0, Vector2(zoom, zoom))
		var bd := _bounds(c)
		if lay.box:
			for n: String in lay.pins:
				var p := pin_world(c.key(n))
				var inw := -_pin_dir(c.key(n))
				var t := _pin_label(c.def, n)
				var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
				if inw.x != 0.0:
					draw_string(f, p + Vector2(23 if inw.x > 0 else -23 - w, 4), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UiKit.MUTED)
				elif zoom > 0.7:
					draw_string(f, p + Vector2(-w / 2, 30 if inw.y > 0 else -23), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UiKit.MUTED)
		draw_string(UiKit.font("bold"), Vector2(bd.position.x, bd.position.y - 18), c.id, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
		var sub := SchSymbols.value_text(c) if not lay.box else c.def.display_name
		draw_string(f, Vector2(bd.position.x, bd.position.y - 5), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiKit.MUTED)
		if _amps.has(c.id):
			draw_string(mono, Vector2(bd.position.x, bd.end.y + 13), _amps[c.id], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiKit.ORANGE)
		for n: String in lay.pins:
			var k := c.key(n)
			var p := pin_world(k)
			var on := sim.graph.is_connected_key(k)
			draw_circle(p, 3.2 if on else 2.6, UiKit.CYAN if on else Color("55657f"))
			if int(joints.get(k, 0)) > 1:
				draw_circle(p, 4.0, UiKit.TEXT)
	if _hover_pin != "" and sim.graph.terminal_exists(_hover_pin):
		draw_arc(pin_world(_hover_pin), 7.5, 0, TAU, 24, UiKit.CYAN, 1.8, true)
		draw_string(mono, pin_world(_hover_pin) + Vector2(10, -9), "%s  %s" % [_hover_pin, Eng.fmt(sim.voltage(_hover_pin), "V")], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiKit.CYAN)
	if _from != "" and sim.graph.terminal_exists(_from):
		var b := pin_world(_hover_pin) if _hover_pin != "" else to_world(_mouse)
		draw_polyline(_route(pin_world(_from), _pin_dir(_from), b, _pin_dir(_hover_pin) if _hover_pin != "" else Vector2.ZERO), UiKit.CYAN, 1.8, true)
	if placing != "":
		var d := ComponentLibrary.get_def(placing)
		var l := SchSymbols.layout(d)
		var at := to_world(_mouse).snapped(Vector2(GRID, GRID))
		draw_set_transform(size * 0.5 + (at - view) * zoom, place_rot * PI / 2.0, Vector2(zoom, zoom))
		draw_rect(l.rect, Color(UiKit.CYAN, 0.15))
		draw_rect(l.rect, UiKit.CYAN, false, 1.5)
		for p: Vector2 in l.pins.values():
			draw_circle(p, 3.0, UiKit.CYAN)
	draw_set_transform(Vector2.ZERO)
	if parts().is_empty() and placing == "":
		draw_string(f, Vector2(0, size.y * 0.5), "Empty circuit. Choose a part on the left and click here to place it.", HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, UiKit.MUTED)


static func _pin_label(d: ComponentDef, n: String) -> String:
	for p in d.pins:
		if p.n == n:
			return p.label
	return n
