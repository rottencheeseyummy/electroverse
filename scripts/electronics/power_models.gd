class_name PowerModels
extends RefCounted
## Batteries, supplies, regulators, converters and the function generator.


class IdealSourceModel:
	extends ComponentModel
	## Textbook source without internal resistance (Circuit Designer, tests).
	var el: CircuitElement

	func build(b: NetBuilder) -> void:
		if inst.def.extra.get("current", false):
			el = b.current_source(b.node("-"), b.node("+"), inst.num("amps", 0.01))
		else:
			el = b.ideal_source(b.node("+"), b.node("-"), inst.num("volts", 5.0))
		b.mark_ground("-")

	func on_tick(_dt: float) -> void:
		if absf(el.i) > 50.0:
			warn("short", "Short circuit: the ideal source delivers %s." % fmt(absf(el.i), "A"))
		else:
			clear_warning()

	func readouts() -> Array:
		return [["Voltage", fmt(el.v, "V")], ["Current", fmt(absf(el.i), "A")]] if el else []


class BatteryModel:
	extends ComponentModel
	var el: CircuitElement

	func soc() -> float:
		return float(inst.state.get("soc", 1.0))

	func _emf() -> float:
		# flat plateau with a knee at the end of discharge
		var s := soc()
		return inst.num("volts", 9.0) * (0.78 + 0.27 * s - 0.05 * s * s) if s > 0.001 else inst.num("volts", 9.0) * 0.35

	func build(b: NetBuilder) -> void:
		el = b.source(b.node("+"), b.node("-"), _emf(), inst.num("rint", 1.5))
		el.enabled = not inst.is_failed() and bool(inst.state.get("on", true))
		b.mark_ground("-")

	func set_control(cname: String, value: Variant) -> void:
		if cname == "power":
			inst.state["on"] = bool(value)
			if el:
				el.set_enabled(bool(value) and not inst.is_failed())
			if sim:
				sim.event.emit(inst.id, "switch")

	func get_control(_cname: String) -> Variant:
		return inst.state.get("on", true)

	func on_tick(dt: float) -> void:
		var amps := -el.i
		if amps > 1e-6:
			inst.state["soc"] = maxf(soc() - amps * dt / (inst.num("mah", 500.0) * 3.6), 0.0)
			var e := _emf()
			if absf(e - el.value) > 0.004:
				el.set_value(e)
		var isc := inst.num("volts", 9.0) / inst.num("rint", 1.5)
		var t := heat(dt, amps * amps * inst.num("rint", 1.5), 4.0, 8.0)
		if amps > isc * 0.6:
			warn("short", "Short circuit across %s: %s. The battery is at %.0f °C." % [inst.id, fmt(amps, "A"), t])
			if t > 90.0:
				fail("vented", "Battery overheated in a short circuit and vented.")
		elif soc() < 0.05:
			warn("empty", "%s is almost empty." % inst.id)
		else:
			clear_warning()

	func readouts() -> Array:
		if el == null:
			return []
		return [["Terminal voltage", fmt(el.v, "V")], ["Current", fmt(-el.i, "A")], ["Charge", "%d %%" % roundi(soc() * 100.0)]]

	func visual() -> Dictionary:
		return {"on": inst.state.get("on", true)}


class BenchPsuModel:
	extends ComponentModel
	var el: CircuitElement
	var _q := 0.0
	var _vq := 0.0
	var _t := 0.0
	var amps := 0.0
	var volts := 0.0
	var _short := 0.0

	func setup() -> void:
		wants_steps = true

	func build(b: NetBuilder) -> void:
		el = b.limited_source(b.node("+"), b.node("-"), float(get_control("volts")), float(get_control("limit")))
		el.enabled = get_control("output")
		b.resistor(b.node("+"), b.node("-"), 1e5)     # bleeder and sense divider
		b.mark_ground("GND" if b.wired("GND") else "-")

	func get_control(cname: String) -> Variant:
		match cname:
			"volts": return inst.state.get("volts", 5.0)
			"limit": return inst.state.get("limit", 0.5)
			"output": return inst.state.get("output", false)
		return null

	func set_control(cname: String, value: Variant) -> void:
		match cname:
			"volts":
				inst.state["volts"] = clampf(snappedf(float(value), 0.01), 0.0, inst.num("vmax", 30.0))
				if el:
					el.set_value(inst.state.volts)
			"limit":
				inst.state["limit"] = clampf(snappedf(float(value), 0.01), 0.01, inst.num("imax", 5.0))
				if el:
					el.i_limit = inst.state.limit
					el.changed = true
			"output":
				inst.state["output"] = bool(value)
				if el:
					el.set_enabled(bool(value))
				if sim:
					sim.event.emit(inst.id, "switch")

	func on_step(h: float) -> void:
		_q -= el.i * h
		_vq += el.v * h
		_t += h

	func on_tick(dt: float) -> void:
		if _t > 0.0:
			amps = _q / _t
			volts = _vq / _t
		_q = 0.0
		_vq = 0.0
		_t = 0.0
		if el.enabled and el.cc_mode:
			_short += dt
			if volts < 0.3:
				warn("short", "Short circuit: %s limits at %s with only %s at its terminals." % [inst.id, fmt(amps, "A"), fmt(volts, "V")])
			else:
				warn("current_limit", "%s is in current limit (%s)." % [inst.id, fmt(amps, "A")])
		else:
			_short = 0.0
			clear_warning()

	func readouts() -> Array:
		return [["Output", "ON" if get_control("output") else "OFF"], ["Voltage", "%.2f V" % volts], ["Current", "%.3f A" % amps],
			["Mode", "CC (limiting)" if el and el.cc_mode and el.enabled else "CV"]]

	func visual() -> Dictionary:
		var on: bool = get_control("output")
		return {"on": on, "volts": volts if on else float(get_control("volts")), "amps": amps if on else 0.0,
			"cc": el != null and el.cc_mode and on, "set_v": get_control("volts"), "set_i": get_control("limit")}


class UsbPowerModel:
	extends ComponentModel
	var el: CircuitElement

	func build(b: NetBuilder) -> void:
		el = b.limited_source(b.node("5V"), b.node("GND"), 5.05, inst.num("imax", 1.0), 0.08)
		b.mark_ground("GND")

	func on_tick(_dt: float) -> void:
		if el.cc_mode:
			warn("short" if el.v < 0.5 else "current_limit", "%s is overloaded and limits at %s." % [inst.id, fmt(-el.i, "A")])
		else:
			clear_warning()

	func readouts() -> Array:
		return [["Voltage", fmt(el.v, "V")], ["Current", fmt(-el.i, "A")]] if el else []


class GroundModel:
	extends ComponentModel

	func build(b: NetBuilder) -> void:
		b.mark_ground("GND")
		b.resistor(b.node("GND"), b.internal("earth"), 1.0)


class RegulatorModel:
	extends ComponentModel
	var el: CircuitElement

	func build(b: NetBuilder) -> void:
		el = b.regulator(b.node("IN"), b.node("OUT"), b.node("GND"), inst.num("volts", 5.0),
			CircuitElement.RegMode.LINEAR, inst.num("dropout", 2.0), inst.num("imax", 1.0))
		el.enabled = not inst.is_failed() and not inst.state.get("shutdown", false)

	func on_tick(dt: float) -> void:
		var vin := sim.voltage_between(inst.key("IN"), inst.key("GND"))
		var t := heat(dt, el.p, inst.num("rth", 55.0), 6.0)
		if vin > inst.num("vin_max", 35.0):
			fail("overvoltage", "Regulator destroyed: input %s exceeds %s." % [fmt(vin, "V"), fmt(inst.num("vin_max", 35.0), "V")])
		elif inst.state.get("shutdown", false):
			warn("thermal", "%s is in thermal shutdown (%.0f °C)." % [inst.id, t])
			if t < 110.0:
				inst.state.erase("shutdown")
				el.set_enabled(true)
		elif t > 150.0:
			inst.state["shutdown"] = true
			el.set_enabled(false)
		elif vin > 0.5 and el.v < inst.num("volts", 5.0) * 0.95 and el.i > 1e-4 and vin < inst.num("volts", 5.0) + inst.num("dropout", 2.0):
			warn("dropout", "%s is in dropout: the input %s is too low for a %s output." % [inst.id, fmt(vin, "V"), fmt(inst.num("volts", 5.0), "V")])
		else:
			clear_warning()

	func readouts() -> Array:
		if el == null:
			return []
		return [["Output", fmt(el.v, "V")], ["Load current", fmt(el.i, "A")], ["Loss", fmt(el.p, "W")], ["Temperature", "%.0f °C" % inst.state.get("temp", AMBIENT)]]


class ConverterModel:
	extends ComponentModel
	var el: CircuitElement

	func build(b: NetBuilder) -> void:
		var boost: bool = inst.def.extra.get("boost", false)
		b.resistor(b.node("IN-"), b.node("OUT-"), 0.005)
		el = b.regulator(b.node("IN+"), b.node("OUT+"), b.node("OUT-"), inst.num("volts", 5.0),
			CircuitElement.RegMode.BOOST if boost else CircuitElement.RegMode.BUCK, 3.0 if boost else 1.0, inst.num("imax", 2.0))
		el.efficiency = 0.9
		el.enabled = not inst.is_failed()

	func set_control(_cname: String, value: Variant) -> void:
		inst.params["volts"] = snappedf(float(value), 0.05)
		if el:
			el.set_value(inst.params.volts)

	func get_control(_cname: String) -> Variant:
		return inst.num("volts", 5.0)

	func on_tick(_dt: float) -> void:
		var vin := sim.voltage_between(inst.key("IN+"), inst.key("IN-"))
		var boost: bool = inst.def.extra.get("boost", false)
		if vin < -0.7:
			fail("reverse", "Converter destroyed by reversed input polarity.")
		elif el.cc_mode:
			warn("current_limit", "%s output is overloaded." % inst.id)
		elif boost and vin > 1.0 and vin > inst.num("volts", 12.0) + 0.3:
			warn("dropout", "%s cannot lower the voltage: a boost converter only steps up." % inst.id)
		else:
			clear_warning()

	func readouts() -> Array:
		if el == null:
			return []
		return [["Output", fmt(el.v, "V")], ["Output current", fmt(el.i, "A")], ["Input current", fmt(el.ib, "A")]]


class IsolatedConverterModel:
	extends ComponentModel
	var out: CircuitElement
	var load_el: CircuitElement

	func build(b: NetBuilder) -> void:
		load_el = b.resistor(b.node("IN+"), b.node("IN-"), 10000.0)
		out = b.limited_source(b.node("OUT+"), b.node("OUT-"), inst.num("volts", 5.0), inst.num("imax", 1.0), 0.05)
		out.enabled = inst.state.get("run", false)
		b.mark_ground("OUT-")

	func on_tick(_dt: float) -> void:
		var vin := load_el.v
		var run := vin > inst.num("vin_min", 9.0) and vin < inst.num("vin_max", 36.0)
		inst.state["run"] = run
		out.set_enabled(run)
		var pout := maxf(-out.i * out.v, 0.0)
		load_el.set_value(clampf(vin * vin / maxf(pout / 0.85 + 0.12, 1e-3), 0.5, 1e5) if run else 1e4)
		if vin > 1.0 and not run:
			warn("input_range", "%s needs %.0f-%.0f V at its input, it has %s." % [inst.id, inst.num("vin_min", 9.0), inst.num("vin_max", 36.0), fmt(vin, "V")])
		else:
			clear_warning()

	func readouts() -> Array:
		return [["Input", fmt(load_el.v, "V")], ["Output", fmt(out.v, "V")], ["Output current", fmt(-out.i, "A")]] if out else []


class FunctionGeneratorModel:
	extends ComponentModel
	var el: CircuitElement

	func build(b: NetBuilder) -> void:
		el = b.source(b.node("OUT"), b.node("GND"), 0.0, 50.0)
		b.mark_ground("GND")
		_apply()

	func _apply() -> void:
		if el == null:
			return
		if get_control("output"):
			el.set_wave({"type": inst.params.get("wave", "sine"), "freq": maxf(inst.num("freq", 1000.0), 0.01),
				"amp": inst.num("vpp", 2.0) * 0.5, "offset": inst.num("offset"), "duty": 0.5})
		else:
			el.set_wave({})
			el.set_value(0.0)

	func on_params_changed(_pname: String) -> void:
		_apply()

	func set_control(cname: String, value: Variant) -> void:
		if cname == "output":
			inst.state["output"] = bool(value)
		else:
			inst.params[cname] = value
		_apply()

	func get_control(cname: String) -> Variant:
		return inst.state.get("output", false) if cname == "output" else inst.params.get(cname)

	func readouts() -> Array:
		return [["Output", "ON" if get_control("output") else "OFF"], ["Waveform", str(inst.params.get("wave"))],
			["Frequency", fmt(inst.num("freq"), "Hz")], ["Amplitude", fmt(inst.num("vpp"), "Vpp")]]

	func visual() -> Dictionary:
		return {"on": get_control("output"), "text": "%s  %s" % [fmt(inst.num("freq"), "Hz"), fmt(inst.num("vpp"), "Vpp")]}
