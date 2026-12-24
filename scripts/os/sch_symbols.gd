class_name SchSymbols
extends RefCounted
## Schematic symbols: pin layout (units, 10 per grid step) and drawing.

const TWO := {"1": Vector2(-40, 0), "2": Vector2(40, 0)}
const NO_VALUE := ["usb", "imax", "tolerance", "rint"]

static var _cache := {}


## {pins: {name: Vector2}, size: Rect2, box: bool}
static func layout(def: ComponentDef) -> Dictionary:
	if _cache.has(def.id):
		return _cache[def.id]
	var p := {}
	var box := false
	var n := def.pin_names()
	match def.symbol:
		"potentiometer":
			p = {"1": Vector2(-40, 0), "W": Vector2(0, -40), "3": Vector2(40, 0)}
		"npn", "pnp":
			p = {"B": Vector2(-40, 0), "C": Vector2(20, -40), "E": Vector2(20, 40)}
		"nmos":
			p = {"G": Vector2(-40, 0), "D": Vector2(20, -40), "S": Vector2(20, 40)}
		"spdt":
			p = {n[1] if def.id == "toggle_switch" else "COM": Vector2(-40, 0), n[0] if def.id == "toggle_switch" else "L1": Vector2(40, -20), n[2]: Vector2(40, 20)}
		"button":
			p = {"A1": Vector2(-40, -10), "A2": Vector2(-40, 10), "B1": Vector2(40, -10), "B2": Vector2(40, 10)}
		"ground":
			p = {"GND": Vector2(0, -20)}
		_:
			if n.size() == 2 and def.symbol in ["resistor", "rheostat", "led", "diode", "zener", "capacitor", "capacitor_pol", "inductor", "fuse", "buzzer", "ldr", "battery", "vsource", "isource", "motor", "lamp", "breaker", "button_no", "button_nc", "switch"]:
				p = {n[0]: TWO["1"], n[1]: TWO["2"]}
			else:
				box = true
	var r := Rect2(-30, -20, 60, 40)
	if box:
		var left: Array[String] = []
		var right: Array[String] = []
		var half := ceili(n.size() / 2.0)
		for k in n.size():
			if k < half:
				left.append(n[k])
			else:
				right.append(n[k])
		var rows := maxi(half, 1)
		var w := 60.0
		for x: String in n:
			w = maxf(w, 40.0 + x.length() * 12.0)
		w = ceilf(w / 20.0) * 20.0
		var h := rows * 20.0 + 20.0
		r = Rect2(-w / 2, -floorf(h / 40.0) * 20.0, w, h)
		for k in left.size():
			p[left[k]] = Vector2(-w / 2 - 20, r.position.y + 20 + k * 20)
		for k in right.size():
			p[right[k]] = Vector2(w / 2 + 20, r.position.y + 20 + k * 20)
	var o := {"pins": p, "rect": r, "box": box}
	_cache[def.id] = o
	return o


## Main value shown under the symbol, for example "220 Ω".
static func value_text(inst: ComponentInstance) -> String:
	for k: String in inst.def.params:
		var spec: Dictionary = inst.def.params[k]
		if k in NO_VALUE or spec.v is bool:
			continue
		if spec.v is String:
			return str(inst.params.get(k, ""))
		return Eng.fmt(float(inst.params.get(k, spec.v)), spec.get("unit", ""))
	return ""


## Draws in local units; the caller has set the transform.
static func draw(c: CanvasItem, inst: ComponentInstance, col: Color, w: float) -> void:
	var d := inst.def
	var l := layout(d)
	var vis: Dictionary = inst.model.visual() if inst.model else {}
	if l.box:
		c.draw_rect(l.rect, Color(UiKit.PANEL2, 0.9))
		c.draw_rect(l.rect, col, false, w)
		for n: String in l.pins:
			var p: Vector2 = l.pins[n]
			c.draw_line(p, Vector2(l.rect.position.x if p.x < 0 else l.rect.end.x, p.y), col, w)
		return
	var ln := func(a: Vector2, b: Vector2) -> void: c.draw_line(a, b, col, w, true)
	var pl := func(pts: Array) -> void: c.draw_polyline(PackedVector2Array(pts), col, w, true)
	var lead := func(x: float) -> void:
		ln.call(Vector2(-40, 0), Vector2(-x, 0))
		ln.call(Vector2(x, 0), Vector2(40, 0))
	match d.symbol:
		"resistor", "rheostat", "ldr", "potentiometer":
			lead.call(22)
			c.draw_rect(Rect2(-22, -8, 44, 16), col, false, w)
			if d.symbol == "rheostat":
				ln.call(Vector2(-18, 16), Vector2(18, -16))
				pl.call([Vector2(10, -16), Vector2(18, -16), Vector2(16, -8)])
			elif d.symbol == "ldr":
				for x: float in [-10.0, 4.0]:
					ln.call(Vector2(x - 8, -26), Vector2(x, -13))
					pl.call([Vector2(x - 6, -15), Vector2(x, -13), Vector2(x, -19)])
			elif d.symbol == "potentiometer":
				ln.call(Vector2(0, -40), Vector2(0, -9))
				pl.call([Vector2(-5, -16), Vector2(0, -9), Vector2(5, -16)])
		"led", "diode", "zener":
			lead.call(11)
			var tri := PackedVector2Array([Vector2(-11, -12), Vector2(-11, 12), Vector2(11, 0)])
			if d.symbol == "led" and float(vis.get("brightness", 0.0)) > 0.02:
				var lc: Color = vis.get("color", Color.RED) if vis.get("color") is Color else Color(1, 0.35, 0.3)
				c.draw_circle(Vector2.ZERO, 24, Color(lc, 0.25 * clampf(float(vis.brightness) * 1.5, 0.3, 1.0)))
				c.draw_colored_polygon(tri, lc)
			c.draw_polyline(tri + PackedVector2Array([tri[0]]), col, w, true)
			ln.call(Vector2(11, -12), Vector2(11, 12))
			if d.symbol == "zener":
				ln.call(Vector2(11, -12), Vector2(6, -15))
				ln.call(Vector2(11, 12), Vector2(16, 15))
			if d.symbol == "led":
				for x: float in [0.0, 9.0]:
					ln.call(Vector2(x, -15), Vector2(x + 8, -25))
					pl.call([Vector2(x + 3, -24), Vector2(x + 8, -25), Vector2(x + 8, -20)])
		"capacitor", "capacitor_pol":
			lead.call(5)
			ln.call(Vector2(-5, -15), Vector2(-5, 15))
			ln.call(Vector2(5, -15), Vector2(5, 15))
			if d.symbol == "capacitor_pol":
				ln.call(Vector2(-18, -11), Vector2(-10, -11))
				ln.call(Vector2(-14, -15), Vector2(-14, -7))
		"inductor":
			lead.call(24)
			for k in 4:
				c.draw_arc(Vector2(-18 + k * 12, 0), 6, PI, TAU, 12, col, w, true)
		"npn", "pnp":
			ln.call(Vector2(-40, 0), Vector2(-6, 0))
			ln.call(Vector2(-6, -16), Vector2(-6, 16))
			c.draw_arc(Vector2(4, 0), 26, 0, TAU, 40, Color(col, 0.6), w, true)
			pl.call([Vector2(-6, -7), Vector2(20, -22), Vector2(20, -40)])
			pl.call([Vector2(-6, 7), Vector2(20, 22), Vector2(20, 40)])
			if d.symbol == "npn":
				pl.call([Vector2(7, 20), Vector2(15, 19), Vector2(11, 11)])
			else:
				pl.call([Vector2(6, 9), Vector2(-1, 10), Vector2(3, 17)])
		"nmos":
			pl.call([Vector2(-40, 0), Vector2(-10, 0), Vector2(-10, -14), Vector2(-10, 14)])
			for y: float in [-14.0, 0.0, 14.0]:
				ln.call(Vector2(-3, y - 5), Vector2(-3, y + 5))
			pl.call([Vector2(-3, -14), Vector2(20, -14), Vector2(20, -40)])
			pl.call([Vector2(-3, 14), Vector2(20, 14), Vector2(20, 40)])
			pl.call([Vector2(-3, 0), Vector2(20, 0), Vector2(20, 14)])
			pl.call([Vector2(5, -4), Vector2(-2, 0), Vector2(5, 4)])
		"button", "button_no", "button_nc", "switch", "spdt", "breaker":
			_switch(c, inst, vis, col, w)
		"fuse":
			lead.call(20)
			c.draw_rect(Rect2(-20, -7, 40, 14), col, false, w)
			if not inst.is_failed():
				ln.call(Vector2(-20, 0), Vector2(20, 0))
		"buzzer":
			lead.call(16)
			c.draw_arc(Vector2(0, 0), 16, PI, TAU, 24, col, w, true)
			ln.call(Vector2(-16, 0), Vector2(16, 0))
			if float(vis.get("freq", 0.0)) > 0.0:
				for r: float in [22.0, 28.0]:
					c.draw_arc(Vector2.ZERO, r, PI * 1.25, PI * 1.75, 14, UiKit.CYAN, w, true)
		"battery":
			lead.call(8)
			for k in 2:
				ln.call(Vector2(-8 + k * 11, -15), Vector2(-8 + k * 11, 15))
				ln.call(Vector2(-3 + k * 11, -7), Vector2(-3 + k * 11, 7))
			ln.call(Vector2(-22, -10), Vector2(-14, -10))
			ln.call(Vector2(-18, -14), Vector2(-18, -6))
		"vsource", "isource":
			lead.call(18)
			c.draw_arc(Vector2.ZERO, 18, 0, TAU, 36, col, w, true)
			if d.symbol == "vsource":
				ln.call(Vector2(-12, 0), Vector2(-4, 0))
				ln.call(Vector2(-8, -4), Vector2(-8, 4))
				ln.call(Vector2(5, 0), Vector2(12, 0))
			else:
				ln.call(Vector2(11, 0), Vector2(-9, 0))
				pl.call([Vector2(-3, -5), Vector2(-10, 0), Vector2(-3, 5)])
		"motor", "lamp":
			lead.call(18)
			var b := float(vis.get("brightness", 0.0))
			if b > 0.02:
				c.draw_circle(Vector2.ZERO, 18, Color(1.0, 0.85, 0.4, clampf(b, 0.25, 0.9)))
			c.draw_arc(Vector2.ZERO, 18, 0, TAU, 36, col, w, true)
			if d.symbol == "lamp":
				ln.call(Vector2(-12.7, -12.7), Vector2(12.7, 12.7))
				ln.call(Vector2(-12.7, 12.7), Vector2(12.7, -12.7))
			else:
				var a := float(vis.get("rpm", 0.0))
				c.draw_string(UiKit.font("bold"), Vector2(-9, 7), "M", HORIZONTAL_ALIGNMENT_CENTER, 18, 18, UiKit.GREEN if absf(a) > 1.0 else col)
		"ground":
			ln.call(Vector2(0, -20), Vector2(0, 0))
			for k in 3:
				ln.call(Vector2(-14 + k * 5, k * 6), Vector2(14 - k * 5, k * 6))


static func _switch(c: CanvasItem, inst: ComponentInstance, vis: Dictionary, col: Color, w: float) -> void:
	var d := inst.def
	var ln := func(a: Vector2, b: Vector2) -> void: c.draw_line(a, b, col, w, true)
	if d.symbol == "spdt":
		ln.call(Vector2(-40, 0), Vector2(-16, 0))
		ln.call(Vector2(16, -20), Vector2(40, -20))
		ln.call(Vector2(16, 20), Vector2(40, 20))
		var on := bool(inst.model.get_control("on"))
		ln.call(Vector2(-16, 0), Vector2(15, 18 if on else -18))
		c.draw_circle(Vector2(-16, 0), 2.6, col)
		return
	var y := 0.0
	if d.symbol == "button":
		y = -10.0
		ln.call(Vector2(-40, -10), Vector2(-40, 10))
		ln.call(Vector2(40, -10), Vector2(40, 10))
		ln.call(Vector2(-40, 0), Vector2(-16, 0))
		ln.call(Vector2(16, 0), Vector2(40, 0))
		y = 0.0
	else:
		ln.call(Vector2(-40, 0), Vector2(-16, 0))
		ln.call(Vector2(16, 0), Vector2(40, 0))
	c.draw_circle(Vector2(-16, y), 2.6, col)
	c.draw_circle(Vector2(16, y), 2.6, col)
	var act := false
	for k: String in ["press", "on", "latched"]:
		for ct: Dictionary in d.controls:
			if ct.name == k:
				act = bool(inst.model.get_control(k))
	var closed := act != (d.symbol == "button_nc")
	if d.symbol in ["switch", "breaker"]:
		ln.call(Vector2(-16, 0), Vector2(16, 0) if closed else Vector2(12, -15))
		if d.symbol == "breaker":
			ln.call(Vector2(12, -4), Vector2(20, 4))
			ln.call(Vector2(12, 4), Vector2(20, -4))
	else:
		var h := 0.0 if closed else -9.0
		if d.symbol == "button_nc":
			h = 3.0 if closed else 9.0
		ln.call(Vector2(-18, y + h), Vector2(18, y + h))
		ln.call(Vector2(0, y + h), Vector2(0, y - 18))
		ln.call(Vector2(-7, y - 18), Vector2(7, y - 18))
