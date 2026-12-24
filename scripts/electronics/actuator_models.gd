class_name ActuatorModels
extends RefCounted
## Parts that move, sound, shine or switch.


class BuzzerModel:
	extends ComponentModel
	var el: CircuitElement
	var _q := 0.0
	var _t := 0.0
	var freq := 0.0

	func setup() -> void:
		wants_steps = true

	func build(b: NetBuilder) -> void:
		el = b.resistor(b.node("+"), b.node("-"), 160.0 if inst.params.get("type") == "Active" else 42.0)
		el.enabled = not inst.is_failed()

	func on_step(h: float) -> void:
		_q += el.v * h
		_t += h

	func on_tick(dt: float) -> void:
		var v := _q / _t if _t > 0.0 else 0.0
		_q = 0.0
		_t = 0.0
		freq = 0.0
		if inst.params.get("type") == "Active":
			if v > 2.6:
				freq = 2300.0
			elif v < -1.0:
				warn("reverse", "%s is connected with reversed polarity." % inst.id)
				return
		else:
			var w := sim.wave_on_net(inst.key("+"))
			if w.is_empty():
				w = sim.wave_on_net(inst.key("-"))
			if not w.is_empty() and float(w.freq) > 30.0 and absf(v) > 0.2:
				freq = float(w.freq)
		if heat(dt, absf(el.p), 60.0, 4.0) > 180.0 or v > 14.0:
			fail("burnt", "Buzzer destroyed by overvoltage (%s)." % fmt(v, "V"))
		else:
			clear_warning()

	func readouts() -> Array:
		return [["Voltage", fmt(el.v, "V")], ["Current", fmt(el.i, "A")], ["Sound", "%d Hz" % roundi(freq) if freq > 0.0 else "silent"]] if el else []

	func visual() -> Dictionary:
		return {"freq": freq}


class DcMotorModel:
	extends ComponentModel
	## Permanent magnet motor: V = Ra*i + Ke*w, J*dw/dt = Kt*i - T_load.
	var el: CircuitElement
	var omega := 0.0
	var _q := 0.0
	var _t := 0.0
	var amps := 0.0

	func setup() -> void:
		wants_steps = true

	func build(b: NetBuilder) -> void:
		el = b.source(b.node("+"), b.node("-"), inst.num("ke", 0.019) * omega, inst.num("ra", 4.0))
		el.enabled = not inst.is_failed()

	func on_step(h: float) -> void:
		_q += el.i * h
		_t += h

	func on_tick(dt: float) -> void:
		amps = _q / _t if _t > 0.0 else 0.0
		_q = 0.0
		_t = 0.0
		var ke := inst.num("ke", 0.019)
		var ra := inst.num("ra", 4.0)
		var jm := inst.num("inertia", 4e-6)
		var load_f := inst.num("load", 0.1)
		var t_rated := inst.num("torque", 0.012)
		var quad: bool = inst.def.extra.get("fan", false)
		var tl := t_rated * (0.06 + load_f)
		var w_nom := inst.num("vnom", 6.0) / ke
		if quad:
			tl = t_rated * (0.03 + load_f * pow(omega / w_nom, 2.0))
		if inst.state.get("jam", false):
			omega = 0.0
		else:
			var drive := ke * amps
			var damp := ke * ke / ra if absf(el.v) > 0.01 or absf(amps) > 1e-5 else 1e-6
			var sgn := signf(omega) if absf(omega) > 1.0 else signf(drive)
			var net := drive - sgn * tl
			if absf(omega) <= 1.0 and absf(drive) < tl:
				net = 0.0
				omega = 0.0
			var before := omega
			omega += dt * net / (jm + dt * damp)
			if before != 0.0 and signf(before) != signf(omega) and absf(drive) < tl:
				omega = 0.0
		if absf(ke * omega - el.value) > 1e-4:
			el.set_value(ke * omega)
		var i_stall := inst.num("vnom", 6.0) / ra
		var temp := heat(dt, amps * amps * ra, 14.0, 9.0)
		if temp > 160.0:
			fail("burnt", "Motor winding burnt out: %s for too long." % fmt(amps, "A"))
		elif absf(omega) < 1.0 and absf(amps) > i_stall * 0.35:
			warn("stall", "%s is stalled and draws %s." % [inst.id, fmt(amps, "A")])
		elif absf(el.v) > inst.num("vnom", 6.0) * 1.6:
			warn("overvoltage", "%s runs at %s, rated %s." % [inst.id, fmt(el.v, "V"), fmt(inst.num("vnom", 6.0), "V")])
		else:
			clear_warning()
		var pump: bool = inst.def.extra.get("pump", false)
		if pump and omega > 20.0:
			sim.env.set_value("soil", sim.env.get_value("soil") + dt * 5.0 * omega / w_nom)

	func rpm() -> float:
		return omega * 60.0 / TAU

	func set_control(_cname: String, value: Variant) -> void:
		inst.state["jam"] = bool(value)

	func get_control(_cname: String) -> Variant:
		return inst.state.get("jam", false)

	func readouts() -> Array:
		return [["Speed", "%d rpm" % roundi(rpm())], ["Voltage", fmt(el.v, "V")], ["Current", fmt(amps, "A")],
			["Back EMF", fmt(el.value, "V")], ["Winding", "%.0f °C" % inst.state.get("temp", AMBIENT)]] if el else []

	func visual() -> Dictionary:
		return {"rpm": rpm()}


class ServoModel:
	extends PoweredModel
	var angle := 90.0
	var target := 90.0
	var sig: CircuitElement
	var moving := false

	func build_module(b: NetBuilder) -> void:
		sig = b.resistor(b.node("SIG"), b.node("GND"), 1e5)
		angle = inst.state.get("angle", 90.0)
		target = angle

	func module_tick(dt: float) -> void:
		moving = false
		if powered:
			var w := sim.wave_on_net(inst.key("SIG"))
			var good := false
			if not w.is_empty() and w.type == "pwm" and float(w.freq) > 30.0 and float(w.freq) < 400.0:
				# level check includes a missing common ground
				var hi_ok := absf(sig.v) > 2.0 or float(w.duty) < 0.5
				var pulse := float(w.duty) / float(w.freq) * 1e6
				if hi_ok and sim.solver.voltages.size() > 0 and _common_ground() and pulse > 400.0 and pulse < 2600.0:
					target = clampf((pulse - 544.0) / (2400.0 - 544.0) * 180.0, 0.0, 180.0)
					good = true
			if good or absf(angle - target) > 0.5:
				var step := 500.0 * dt * clampf(vcc / 5.0, 0.4, 1.2)
				moving = absf(angle - target) > 0.5
				angle = move_toward(angle, target, step)
		supply.set_value(5.0 / (0.22 if moving else 0.01))
		inst.state["angle"] = angle

	func _common_ground() -> bool:
		var n1 := sim.node_index(inst.key("SIG"))
		var n2 := sim.node_index(inst.key("GND"))
		for e in sim.builder.elements:
			if e.a == n1 and not e.wave.is_empty() and e.b == n2:
				return true
		return false

	func readouts() -> Array:
		return supply_readout() + [["Angle", "%.0f°" % angle], ["Commanded", "%.0f°" % target]]

	func visual() -> Dictionary:
		return {"angle": angle, "moving": moving}


class RelayModel:
	extends ComponentModel
	## Bare PCB relay. The coil is a plain load; contacts follow coil voltage
	## with pull-in at 75 % and drop-out at 15 % of the nominal voltage.
	var coil: CircuitElement
	var no: CircuitElement
	var nc: CircuitElement
	var on := false

	func build(b: NetBuilder) -> void:
		coil = b.resistor(b.node("COIL+"), b.node("COIL-"), inst.num("coil_ohms", 70.0))
		no = b.contact(b.node("COM"), b.node("NO"), on)
		nc = b.contact(b.node("COM"), b.node("NC"), not on)
		if inst.is_failed():
			coil.enabled = false

	func on_tick(dt: float) -> void:
		var vn := inst.num("coil_v", 5.0)
		var v := absf(coil.v) if coil.enabled else 0.0
		var want := on
		if v > vn * 0.75:
			want = true
		elif v < vn * 0.15:
			want = false
		if want != on:
			on = want
			no.set_enabled(on)
			nc.set_enabled(not on)
			sim.event.emit(inst.id, "relay")
		if heat(dt, coil.p, 95.0, 10.0) > 160.0:
			fail("burnt", "Relay coil burnt out by overvoltage.")
		elif v > vn * 1.5:
			warn("overvoltage", "%s coil sees %s, rated %s." % [inst.id, fmt(v, "V"), fmt(vn, "V")])
		elif v > vn * 0.2 and not on:
			warn("undervoltage", "%s coil has only %s: too low to pull in." % [inst.id, fmt(v, "V")])
		else:
			clear_warning()

	func readouts() -> Array:
		return [["Coil voltage", fmt(coil.v, "V")], ["Coil current", fmt(coil.i, "A")],
			["Contacts", "COM-NO closed" if on else "COM-NC closed"], ["Contact current", fmt(maxf(absf(no.i), absf(nc.i)), "A")]] if coil else []

	func visual() -> Dictionary:
		return {"on": on}


class RelayModuleModel:
	extends PoweredModel
	## Opto-isolated 5 V relay board. Active-low boards light the opto LED from
	## VCC into IN, active-high boards from IN into GND.
	var opto: CircuitElement
	var coil: CircuitElement
	var no: CircuitElement
	var nc: CircuitElement
	var on := false

	func build_module(b: NetBuilder) -> void:
		var low: bool = inst.params.get("active", "LOW") == "LOW"
		var mid := b.internal("opto")
		if low:
			b.resistor(b.node("VCC"), mid, 1000.0)
			# optocoupler and indicator LED in series: 3.3 V boards can switch it
			# off, and an open input stays below 3.3 V
			opto = b.diode(mid, b.node("IN"), 3.0, 0.005, 3.6)
		else:
			b.resistor(b.node("IN"), mid, 1000.0)
			opto = b.diode(mid, b.node("GND"), 1.15, 0.005, 1.8)
		opto.enabled = b.wired("IN") and not inst.is_failed()
		coil = b.resistor(b.node("VCC"), b.node("GND"), 72.0)
		coil.enabled = on
		no = b.contact(b.node("COM"), b.node("NO"), on)
		nc = b.contact(b.node("COM"), b.node("NC"), not on)

	func module_tick(_dt: float) -> void:
		var want := powered and opto.enabled and opto.i > 0.0012
		coil.set_enabled(want)
		if want and vcc < 3.7:
			want = false
			warn("undervoltage", "%s relay cannot pull in at %s." % [inst.id, fmt(vcc, "V")])
		if want != on:
			on = want
			no.set_enabled(on)
			nc.set_enabled(not on)
			sim.event.emit(inst.id, "relay")

	func readouts() -> Array:
		return supply_readout() + [["Input current", fmt(opto.i, "A") if opto else "-"], ["Relay", "energised, COM-NO closed" if on else "released, COM-NC closed"],
			["Contact current", fmt(maxf(maxf(absf(no.i), no.i_rms), maxf(absf(nc.i), nc.i_rms)), "A") if no else "-"]]

	func visual() -> Dictionary:
		return {"on": on, "power": powered}


class LampModel:
	extends ComponentModel
	## Filament lamp for DC or mains; cold resistance is 1/10 of hot.
	var el: CircuitElement
	var level := 0.0
	var _q := 0.0
	var _t := 0.0

	func setup() -> void:
		wants_steps = true

	func _hot() -> float:
		var v := inst.num("volts", 12.0)
		return v * v / inst.num("watts", 5.0)

	func build(b: NetBuilder) -> void:
		el = b.any_resistor(b.node("1"), b.node("2"), _hot() * lerpf(0.12, 1.0, clampf(level, 0.0, 1.0)))
		el.enabled = not inst.is_failed()

	func on_step(h: float) -> void:
		_q += absf(el.p) * h
		_t += h

	func on_tick(dt: float) -> void:
		var p := _q / _t if _t > 0.0 else 0.0
		_q = 0.0
		_t = 0.0
		p += el.i_rms * el.i_rms * el.value
		var target := pow(clampf(p / inst.num("watts", 5.0), 0.0, 4.0), 0.6)
		level = lerpf(level, target, 1.0 - exp(-dt / 0.06))
		if level < 0.001:
			level = 0.0
		var r := _hot() * lerpf(0.12, 1.0, clampf(level, 0.0, 1.0))
		if absf(r - el.value) > el.value * 0.01:
			el.set_value(r)
		var v := maxf(absf(el.v), el.v_rms)
		if v > inst.num("volts", 12.0) * 1.5:
			var d: float = inst.state.get("damage", 0.0) + dt
			inst.state["damage"] = d
			warn("overvoltage", "%s sees %s, rated %s." % [inst.id, fmt(v, "V"), fmt(inst.num("volts", 12.0), "V")])
			if d > 0.8:
				fail("burnt", "Filament burnt out by overvoltage.")
				level = 0.0
		else:
			clear_warning()

	func readouts() -> Array:
		if el == null:
			return []
		var v := maxf(absf(el.v), el.v_rms)
		return [["Voltage", fmt(v, "V")], ["Current", fmt(maxf(absf(el.i), el.i_rms), "A")], ["Brightness", "%d %%" % roundi(minf(level, 1.0) * 100.0)]]

	func visual() -> Dictionary:
		return {"brightness": level, "color": Color(1.0, 0.82, 0.55), "failed": inst.is_failed()}


class TextDisplayModel:
	extends PoweredModel
	## I2C character LCD / OLED. The controller content is written by the MCU
	## library after the bus connection has been verified.
	var lines: PackedStringArray = []
	var backlight := false
	var inited := false

	func setup() -> void:
		clear()

	func clear() -> void:
		lines = PackedStringArray()
		for k in rows():
			lines.append("".rpad(cols()))

	func rows() -> int:
		return int(inst.def.extra.get("rows", 2)) if inst else 2

	func cols() -> int:
		return int(inst.def.extra.get("cols", 16)) if inst else 16

	func write_at(row: int, col: int, text: String) -> void:
		if row < 0 or row >= rows():
			return
		var s := lines[row]
		for k in text.length():
			if col + k >= 0 and col + k < cols():
				s = s.substr(0, col + k) + text[k] + s.substr(col + k + 1)
		lines[row] = s

	func module_tick(_dt: float) -> void:
		if not powered and inited:
			inited = false
			backlight = false
			clear()

	func readouts() -> Array:
		var out := supply_readout()
		out.append(["Controller", "initialised" if inited else "waiting for init"])
		return out

	func visual() -> Dictionary:
		return {"on": powered, "backlight": powered and (backlight or inst.def.extra.get("oled", false)), "text": "\n".join(lines) if powered and inited else ""}
