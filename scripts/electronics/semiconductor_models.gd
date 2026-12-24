class_name SemiconductorModels
extends RefCounted
## Diodes, LEDs, transistors and LED displays.

const LED_VF := {"red": 1.9, "orange": 2.0, "yellow": 2.05, "green": 2.2, "blue": 3.1, "white": 3.1}
const LED_COLOR := {
	"red": Color(1.0, 0.08, 0.04), "orange": Color(1.0, 0.35, 0.02), "yellow": Color(1.0, 0.75, 0.05),
	"green": Color(0.1, 1.0, 0.2), "blue": Color(0.08, 0.25, 1.0), "white": Color(0.95, 0.97, 1.0),
}
const LED_RS := 6.0


class LedModel:
	extends ComponentModel
	var el: CircuitElement
	var _q := 0.0
	var _t := 0.0
	var i_avg := 0.0
	var i_peak := 0.0
	var _pk := 0.0

	func setup() -> void:
		wants_steps = true

	func build(b: NetBuilder) -> void:
		var vf: float = LED_VF.get(inst.params.get("color", "red"), 1.9)
		var mid := b.internal("j")
		b.resistor(b.node("A"), mid, LED_RS)
		el = b.diode(mid, b.node("K"), vf - 0.02 * LED_RS, 0.02, 2.0)
		if inst.is_failed():
			el.enabled = false

	func on_step(h: float) -> void:
		_q += maxf(el.i, 0.0) * h
		_pk = maxf(_pk, el.i)
		_t += h

	func on_tick(dt: float) -> void:
		if _t > 0.0:
			i_avg = _q / _t
		i_peak = _pk
		_q = 0.0
		_t = 0.0
		_pk = 0.0
		var imax := inst.num("imax", 0.03)
		if i_avg > imax:
			var d: float = inst.state.get("damage", 0.0) + dt * (pow(i_avg / imax, 2.0) - 1.0) * 0.15
			inst.state["damage"] = d
			if d >= 1.0:
				fail("burnt", "LED destroyed by %s. Its absolute maximum is %s - a series resistor is missing or too small." % [fmt(i_avg, "A"), fmt(imax, "A")])
				i_avg = 0.0
			else:
				warn("overcurrent", "%s carries %s, above its %s maximum." % [inst.id, fmt(i_avg, "A"), fmt(imax, "A")])
		elif el.v < -5.0 and el.enabled:
			warn("reverse", "%s is reverse biased with %s (limit 5 V). Check its polarity." % [inst.id, fmt(-el.v, "V")])
		else:
			clear_warning()

	func readouts() -> Array:
		if el == null:
			return []
		return [["Forward voltage", fmt(el.v + el.i * LED_RS, "V")], ["Current (avg)", fmt(i_avg, "A")],
			["Power", fmt(absf(el.p), "W")], ["State", inst.health_msg if inst.is_failed() else ("Lit" if i_avg > 2e-4 else "Dark")]]

	func visual() -> Dictionary:
		return {"brightness": clampf(i_avg / 0.02, 0.0, 1.6), "color": LED_COLOR.get(inst.params.get("color", "red"), Color.RED),
			"failed": inst.is_failed()}


class RgbLedModel:
	extends ComponentModel
	var els: Array[CircuitElement] = []
	var _q := [0.0, 0.0, 0.0]
	var _t := 0.0
	var i_avg := [0.0, 0.0, 0.0]

	func setup() -> void:
		wants_steps = true

	func build(b: NetBuilder) -> void:
		els.clear()
		var vf := [1.9, 3.0, 3.1]
		var k := 0
		var anode: bool = inst.params.get("type", "Common cathode") == "Common anode"
		for pin in ["R", "G", "B"]:
			var mid := b.internal(pin)
			var hot := b.node("K") if anode else b.node(pin)
			var cold := b.node(pin) if anode else b.node("K")
			b.resistor(hot, mid, LED_RS)
			var e := b.diode(mid, cold, vf[k] - 0.02 * LED_RS, 0.02, 2.0)
			e.enabled = not inst.is_failed()
			els.append(e)
			k += 1

	func on_step(h: float) -> void:
		for k in 3:
			_q[k] += maxf(els[k].i, 0.0) * h
		_t += h

	func on_tick(dt: float) -> void:
		var worst := 0.0
		for k in 3:
			if _t > 0.0:
				i_avg[k] = _q[k] / _t
			_q[k] = 0.0
			worst = maxf(worst, i_avg[k])
		_t = 0.0
		if worst > 0.03:
			var d: float = inst.state.get("damage", 0.0) + dt * (pow(worst / 0.03, 2.0) - 1.0) * 0.15
			inst.state["damage"] = d
			if d >= 1.0:
				fail("burnt", "RGB LED destroyed by %s in one channel." % fmt(worst, "A"))
				i_avg = [0.0, 0.0, 0.0]
			else:
				warn("overcurrent", "%s carries %s in one channel, above 30 mA." % [inst.id, fmt(worst, "A")])
		else:
			clear_warning()

	func readouts() -> Array:
		return [["Red", fmt(i_avg[0], "A")], ["Green", fmt(i_avg[1], "A")], ["Blue", fmt(i_avg[2], "A")]]

	func visual() -> Dictionary:
		var c := Color(clampf(i_avg[0] / 0.02, 0, 1.5), clampf(i_avg[1] / 0.02, 0, 1.5), clampf(i_avg[2] / 0.02, 0, 1.5))
		var m := maxf(c.r, maxf(c.g, c.b))
		return {"brightness": m, "color": Color(c.r / m, c.g / m, c.b / m) if m > 0.001 else Color.WHITE, "failed": inst.is_failed()}


class DiodeModel:
	extends ComponentModel
	var el: CircuitElement

	func build(b: NetBuilder) -> void:
		var mid := b.internal("j")
		b.resistor(b.node("A"), mid, inst.num("rs", 0.05))
		var vz := inst.num("vz") if inst.def.extra.get("zener", false) else 0.0
		el = b.diode(mid, b.node("K"), inst.num("vf", 0.7), 0.01, 1.8, vz)
		if inst.is_failed():
			el.enabled = false

	func on_tick(dt: float) -> void:
		var pmax := inst.num("pmax", 1.0)
		var t := heat(dt, absf(el.p), 125.0 / pmax, 2.0)
		if t > 200.0:
			fail("burnt", "Diode destroyed by overheating (%s)." % fmt(absf(el.p), "W"))
		elif absf(el.p) > pmax:
			warn("overheat", "%s dissipates %s, rated %s." % [inst.id, fmt(absf(el.p), "W"), fmt(pmax, "W")])
		elif inst.def.extra.get("zener", false) == false and el.v < -inst.num("vr", 1000.0):
			fail("breakdown", "Reverse voltage exceeded the diode rating.")
		else:
			clear_warning()

	func readouts() -> Array:
		if el == null:
			return []
		return [["Voltage A-K", fmt(el.v, "V")], ["Current", fmt(el.i, "A")], ["Power", fmt(absf(el.p), "W")]]


class BjtModel:
	extends ComponentModel
	var el: CircuitElement

	func build(b: NetBuilder) -> void:
		el = b.bjt(b.node("C"), b.node("B"), b.node("E"), inst.def.extra.get("npn", true), inst.num("beta", 200.0))
		if inst.is_failed():
			el.enabled = false

	func region() -> String:
		var ic := absf(el.i)
		var ib := absf(el.ib)
		if ic < 1e-6 and ib < 1e-6:
			return "Cut-off"
		if absf(el.v) < 0.3:
			return "Saturation"
		return "Active"

	func on_tick(dt: float) -> void:
		var icmax := inst.num("icmax", 0.6)
		var t := heat(dt, el.p, 125.0 / inst.num("pmax", 0.5), 1.5)
		if t > 175.0:
			fail("burnt", "Transistor destroyed: it dissipated %s." % fmt(el.p, "W"))
		elif absf(el.i) > icmax or absf(el.ib) > 0.2:
			var d: float = inst.state.get("damage", 0.0) + dt * 0.8
			inst.state["damage"] = d
			warn("overcurrent", "%s: collector %s, base %s exceed the ratings." % [inst.id, fmt(el.i, "A"), fmt(el.ib, "A")])
			if d > 1.0:
				fail("burnt", "Transistor destroyed by excessive current. Is the base resistor missing?")
		else:
			clear_warning()

	func readouts() -> Array:
		if el == null:
			return []
		return [["Region", region()], ["Vce", fmt(el.v, "V")], ["Ic", fmt(el.i, "A")], ["Ib", fmt(el.ib, "A")], ["Power", fmt(el.p, "W")]]


class MosfetModel:
	extends ComponentModel
	var el: CircuitElement

	func build(b: NetBuilder) -> void:
		var n: bool = inst.def.extra.get("nmos", true)
		el = b.mosfet(b.node("D"), b.node("G"), b.node("S"), n, inst.num("vth", 1.8), inst.num("k", 10.0))
		b.resistor(b.node("G"), b.node("S"), 5e7)
		if n:
			b.diode(b.node("S"), b.node("D"), 0.75, 0.1, 1.5)
		else:
			b.diode(b.node("D"), b.node("S"), 0.75, 0.1, 1.5)
		if inst.is_failed():
			el.enabled = false

	func on_tick(dt: float) -> void:
		var t := heat(dt, el.p, 60.0, 3.0)
		if t > 175.0:
			fail("burnt", "MOSFET destroyed: it dissipated %s." % fmt(el.p, "W"))
		elif t > 110.0:
			warn("overheat", "%s runs at %.0f °C (%s). Drive the gate harder or add a heat sink." % [inst.id, t, fmt(el.p, "W")])
		else:
			clear_warning()

	func readouts() -> Array:
		if el == null:
			return []
		return [["Vds", fmt(el.v, "V")], ["Id", fmt(el.i, "A")], ["Power", fmt(el.p, "W")], ["Temperature", "%.0f °C" % inst.state.get("temp", AMBIENT)]]


class SevenSegmentModel:
	extends ComponentModel
	const SEGS := ["a", "b", "c", "d", "e", "f", "g", "dp"]
	var els: Array[CircuitElement] = []
	var _q := PackedFloat64Array()
	var _t := 0.0
	var levels := PackedFloat32Array()

	func setup() -> void:
		wants_steps = true
		_q.resize(8)
		levels.resize(8)

	func build(b: NetBuilder) -> void:
		els.clear()
		b.resistor(b.node("COM1"), b.node("COM2"), 0.01)
		var anode: bool = inst.params.get("type", "Common cathode") == "Common anode"
		for s: String in SEGS:
			var mid := b.internal(s)
			var hot := b.node("COM1") if anode else b.node(s)
			var cold := b.node(s) if anode else b.node("COM1")
			b.resistor(hot, mid, 8.0)
			var e := b.diode(mid, cold, 1.8, 0.01, 2.0)
			e.enabled = b.wired(s) and not inst.is_failed()
			els.append(e)

	func on_step(h: float) -> void:
		for k in 8:
			_q[k] += maxf(els[k].i, 0.0) * h
		_t += h

	func on_tick(dt: float) -> void:
		var worst := 0.0
		for k in 8:
			var amps := _q[k] / _t if _t > 0.0 else 0.0
			_q[k] = 0.0
			levels[k] = clampf(amps / 0.01, 0.0, 1.3)
			worst = maxf(worst, amps)
		_t = 0.0
		if worst > 0.03:
			var d: float = inst.state.get("damage", 0.0) + dt * (pow(worst / 0.03, 2.0) - 1.0) * 0.15
			inst.state["damage"] = d
			warn("overcurrent", "%s: a segment carries %s, limit 30 mA." % [inst.id, fmt(worst, "A")])
			if d >= 1.0:
				fail("burnt", "Display segment destroyed by overcurrent.")
		else:
			clear_warning()

	func readouts() -> Array:
		var lit := PackedStringArray()
		for k in 8:
			if levels[k] > 0.05:
				lit.append(SEGS[k])
		return [["Lit segments", " ".join(lit) if not lit.is_empty() else "none"]]

	func visual() -> Dictionary:
		return {"segments": levels}
