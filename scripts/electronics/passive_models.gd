class_name PassiveModels
extends RefCounted
## Resistors, capacitors, inductors, fuses and manual switches.


class ResistorModel:
	extends ComponentModel
	var el: CircuitElement
	var _p := 0.0
	var _t := 0.0

	func setup() -> void:
		wants_steps = true

	## Real value inside the tolerance band, fixed per part.
	func actual_ohms() -> float:
		if not inst.state.has("dev"):
			inst.state["dev"] = (posmod(hash(inst.id + inst.def.id), 2001) - 1000) / 1000.0
		return inst.num("ohms", 1000.0) * (1.0 + float(inst.state.dev) * 0.4 * inst.num("tolerance") / 100.0)

	func build(b: NetBuilder) -> void:
		el = b.any_resistor(b.node("1"), b.node("2"), actual_ohms())
		if inst.is_failed():
			el.enabled = false

	func on_step(h: float) -> void:
		_p += absf(el.p) * h
		_t += h

	func on_tick(dt: float) -> void:
		var p := _p / _t if _t > 0.0 else absf(el.p)
		p += el.i_rms * el.i_rms * el.value
		_p = 0.0
		_t = 0.0
		var rated := inst.num("power", 0.25)
		var temp := heat(dt, p, 105.0 / rated, 3.5)
		if temp > 250.0:
			fail("burnt", "Resistor burnt open: it dissipated %s but is rated for %s." % [fmt(p, "W"), fmt(rated, "W")])
		elif p > rated:
			warn("overheat", "%s dissipates %s, above its %s rating (%.0f °C)." % [inst.id, fmt(p, "W"), fmt(rated, "W"), temp])
		else:
			clear_warning()

	func readouts() -> Array:
		if el == null:
			return []
		return [["Resistance", fmt(el.value, "Ω")], ["Voltage", fmt(el.v, "V")], ["Current", fmt(el.i, "A")],
			["Power", fmt(absf(el.p), "W")], ["Temperature", "%.0f °C" % inst.state.get("temp", AMBIENT)]]

	func visual() -> Dictionary:
		return {"temp": inst.state.get("temp", AMBIENT), "ohms": inst.num("ohms")}


class RheostatModel:
	extends ResistorModel

	func build(b: NetBuilder) -> void:
		el = b.resistor(b.node("1"), b.node("2"), _ohms())
		if inst.is_failed():
			el.enabled = false

	func _ohms() -> float:
		return maxf(inst.num("ohms", 1000.0) * float(inst.state.get("pos", 0.5)), 1.0)

	func set_control(_cname: String, value: Variant) -> void:
		inst.state["pos"] = clampf(float(value), 0.0, 1.0)
		if el:
			el.set_value(_ohms())

	func get_control(_cname: String) -> Variant:
		return inst.state.get("pos", 0.5)

	func visual() -> Dictionary:
		return {"knob": inst.state.get("pos", 0.5)}


class PotentiometerModel:
	extends ComponentModel
	var e1: CircuitElement
	var e2: CircuitElement

	func _parts() -> Vector2:
		var r := inst.num("ohms", 10000.0)
		var pos: float = inst.state.get("pos", 0.5)
		return Vector2(maxf(r * pos, 1.0), maxf(r * (1.0 - pos), 1.0))

	func build(b: NetBuilder) -> void:
		var q := _parts()
		e1 = b.resistor(b.node("1"), b.node("W"), q.x)
		e2 = b.resistor(b.node("W"), b.node("3"), q.y)
		if inst.is_failed():
			e1.enabled = false
			e2.enabled = false

	func set_control(_cname: String, value: Variant) -> void:
		inst.state["pos"] = clampf(float(value), 0.0, 1.0)
		if e1:
			var q := _parts()
			e1.set_value(q.x)
			e2.set_value(q.y)

	func get_control(_cname: String) -> Variant:
		return inst.state.get("pos", 0.5)

	func on_tick(dt: float) -> void:
		var p := absf(e1.p) + absf(e2.p)
		if heat(dt, p, 400.0, 3.0) > 200.0:
			fail("burnt", "Potentiometer track burnt out by excessive current.")
		elif p > 0.2:
			warn("overheat", "%s dissipates %s, above its 200 mW rating." % [inst.id, fmt(p, "W")])
		else:
			clear_warning()

	func readouts() -> Array:
		return [["Position", "%d %%" % roundi(float(inst.state.get("pos", 0.5)) * 100.0)],
			["1 - W", fmt(e1.value, "Ω") if e1 else "-"], ["W - 3", fmt(e2.value, "Ω") if e2 else "-"]]

	func visual() -> Dictionary:
		return {"knob": inst.state.get("pos", 0.5)}


class CapacitorModel:
	extends ComponentModel
	var el: CircuitElement
	var esr: CircuitElement

	func build(b: NetBuilder) -> void:
		var farads := inst.num("uf", 100.0) * 1e-6
		var mid := b.internal("esr")
		esr = b.resistor(b.node("+"), mid, 0.3 if inst.def.extra.get("polar", false) else 0.05)
		el = b.capacitor(mid, b.node("-"), farads, float(inst.state.get("v0", inst.num("v_init"))))
		el.tag = "c"
		if inst.is_failed():
			el.enabled = false

	func before_save() -> void:
		if el:
			inst.state["v0"] = el.v_prev

	func on_tick(dt: float) -> void:
		var vmax := inst.num("vmax", 25.0)
		var dmg: float = inst.state.get("damage", 0.0)
		if el.v > vmax:
			dmg += dt * (el.v / vmax - 1.0) * 1.5
			warn("overvoltage", "%s is at %s, above its %s rating." % [inst.id, fmt(el.v, "V"), fmt(vmax, "V")])
		elif inst.def.extra.get("polar", false) and el.v < -1.0:
			dmg += dt * minf(absf(el.v), 10.0) * 0.12
			warn("reverse", "%s is an electrolytic capacitor connected backwards (%s)." % [inst.id, fmt(el.v, "V")])
		else:
			clear_warning()
			return
		inst.state["damage"] = dmg
		if dmg >= 1.0:
			fail("vented", "Capacitor vented: reverse polarity or voltage above its rating.")

	func readouts() -> Array:
		if el == null:
			return []
		return [["Capacitance", fmt(el.value, "F")], ["Voltage", fmt(el.v, "V")], ["Current", fmt(el.i, "A")],
			["Stored energy", fmt(0.5 * el.value * el.v * el.v, "J")]]

	func visual() -> Dictionary:
		return {"charge": el.v / maxf(inst.num("vmax", 25.0), 0.1) if el else 0.0}


class InductorModel:
	extends ComponentModel
	var el: CircuitElement
	var dcr: CircuitElement

	func build(b: NetBuilder) -> void:
		var mid := b.internal("dcr")
		dcr = b.resistor(b.node("1"), mid, inst.num("dcr", 0.5))
		el = b.inductor(mid, b.node("2"), inst.num("mh", 10.0) * 1e-3)
		el.tag = "l"

	func on_tick(_dt: float) -> void:
		var isat := inst.num("isat", 1.0)
		if absf(el.i) > isat:
			warn("saturation", "%s carries %s, above its %s saturation current." % [inst.id, fmt(el.i, "A"), fmt(isat, "A")])
		else:
			clear_warning()

	func readouts() -> Array:
		if el == null:
			return []
		return [["Inductance", fmt(el.value, "H")], ["Current", fmt(el.i, "A")], ["DC resistance", fmt(dcr.value, "Ω")]]


class FuseModel:
	extends ComponentModel
	var el: CircuitElement

	func build(b: NetBuilder) -> void:
		el = b.contact(b.node("1"), b.node("2"), not inst.is_failed(), 0.05)

	func on_tick(dt: float) -> void:
		var amps := maxf(absf(el.i), el.i_rms)
		var rated := inst.num("amps", 0.5)
		var d: float = inst.state.get("damage", 0.0)
		if amps > rated * 1.1:
			d += dt * (pow(amps / rated, 2.0) - 1.0) * 0.6
			warn("fuse_stress", "%s carries %s, above its %s rating." % [inst.id, fmt(amps, "A"), fmt(rated, "A")])
		else:
			d = maxf(d - dt * 0.2, 0.0)
			clear_warning()
		inst.state["damage"] = d
		if d >= 1.0 and not inst.is_failed():
			fail("blown", "Fuse blown: %s flowed through a %s fuse." % [fmt(amps, "A"), fmt(rated, "A")])

	func readouts() -> Array:
		return [["Rating", fmt(inst.num("amps", 0.5), "A")], ["Current", fmt(el.i if el else 0.0, "A")],
			["State", "Blown" if inst.is_failed() else "Intact"]]

	func visual() -> Dictionary:
		return {"blown": inst.is_failed()}


class ButtonModel:
	extends ComponentModel
	var el: CircuitElement
	var pressed := false

	func build(b: NetBuilder) -> void:
		b.resistor(b.node("A1"), b.node("A2"), 0.01)
		b.resistor(b.node("B1"), b.node("B2"), 0.01)
		el = b.contact(b.node("A1"), b.node("B1"), pressed, 0.05)

	func set_control(_cname: String, value: Variant) -> void:
		var on := bool(value)
		if on != pressed:
			pressed = on
			if el:
				el.set_enabled(on)
			if sim:
				sim.event.emit(inst.id, "button")

	func get_control(_cname: String) -> Variant:
		return pressed

	func readouts() -> Array:
		return [["State", "Pressed" if pressed else "Released"], ["Current", fmt(el.i if el else 0.0, "A")]]

	func visual() -> Dictionary:
		return {"pressed": pressed}


class ToggleModel:
	extends ComponentModel
	var e1: CircuitElement
	var e2: CircuitElement

	func build(b: NetBuilder) -> void:
		var on: bool = inst.state.get("on", false)
		e1 = b.contact(b.node("1"), b.node("C"), not on)
		e2 = b.contact(b.node("C"), b.node("2"), on)

	func set_control(_cname: String, value: Variant) -> void:
		var on := bool(value)
		if on == inst.state.get("on", false):
			return
		inst.state["on"] = on
		if e1:
			e1.set_enabled(not on)
			e2.set_enabled(on)
		if sim:
			sim.event.emit(inst.id, "switch")

	func get_control(_cname: String) -> Variant:
		return inst.state.get("on", false)

	func readouts() -> Array:
		return [["Contact", "C - 2 closed" if inst.state.get("on", false) else "C - 1 closed"]]

	func visual() -> Dictionary:
		return {"on": inst.state.get("on", false)}


class DipSwitchModel:
	extends ComponentModel
	var els: Array[CircuitElement] = []

	func build(b: NetBuilder) -> void:
		els.clear()
		for k in 4:
			els.append(b.contact(b.node("%dA" % (k + 1)), b.node("%dB" % (k + 1)), _on(k)))

	func _on(k: int) -> bool:
		return (int(inst.state.get("bits", 0)) >> k) & 1 == 1

	func set_control(cname: String, value: Variant) -> void:
		var k := int(cname) - 1
		var bits := int(inst.state.get("bits", 0))
		bits = (bits | (1 << k)) if value else (bits & ~(1 << k))
		inst.state["bits"] = bits
		if not els.is_empty():
			els[k].set_enabled(bool(value))
		if sim:
			sim.event.emit(inst.id, "switch")

	func get_control(cname: String) -> Variant:
		return _on(int(cname) - 1)

	func readouts() -> Array:
		var out := []
		for k in 4:
			out.append(["Switch %d" % (k + 1), "ON" if _on(k) else "OFF"])
		return out

	func visual() -> Dictionary:
		return {"bits": inst.state.get("bits", 0)}
