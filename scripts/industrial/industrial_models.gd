class_name IndustrialModels
extends RefCounted
## Switchgear, protection, motors and field devices. Control circuits (24 V DC)
## are solved by MNA, mains circuits by the phasor solver. Contacts exist in
## both networks, so the same contactor can switch either.


class MainsSupplyModel:
	extends ComponentModel
	## TN-S supply. Neutral and PE are bonded at the source.
	var srcs: Array[CircuitElement] = []

	func _phases() -> Array:
		return [["L1", 0.0], ["L2", -120.0], ["L3", 120.0]] if inst.def.extra.get("three_phase", false) else [["L", 0.0]]

	func build(b: NetBuilder) -> void:
		srcs.clear()
		for ph in _phases():
			var e := b.ac_source(b.node(ph[0]), b.node("N"), 230.0, ph[1], 0.08)
			e.enabled = inst.state.get("on", false)
			srcs.append(e)
		var bond := b.resistor(b.node("N"), b.node("PE"), 0.01)
		bond.domain = CircuitElement.Domain.AC

	func set_control(_cname: String, value: Variant) -> void:
		inst.state["on"] = bool(value)
		for e in srcs:
			e.set_enabled(bool(value))
		if sim:
			sim.event.emit(inst.id, "breaker")

	func get_control(_cname: String) -> Variant:
		return inst.state.get("on", false)

	func on_tick(dt: float) -> void:
		var worst := 0.0
		for e in srcs:
			worst = maxf(worst, e.i_rms)
		if worst > 63.0:
			inst.state["ot"] = float(inst.state.get("ot", 0.0)) + dt
			warn("short", "Short circuit on the mains supply: %s." % fmt(worst, "A"))
			if inst.state.ot > 0.3:
				inst.state["ot"] = 0.0
				set_control("power", false)
				sim.report(inst.id, 2, "main_trip", "The upstream protection has disconnected the supply.")
		else:
			inst.state["ot"] = 0.0
			clear_warning()

	func readouts() -> Array:
		var out := [["Isolator", "ON" if inst.state.get("on", false) else "OFF"]]
		var k := 0
		for ph in _phases():
			if k < srcs.size():
				out.append([ph[0], "%s  %s" % [fmt(srcs[k].v_rms, "V"), fmt(srcs[k].i_rms, "A")]])
			k += 1
		return out

	func visual() -> Dictionary:
		return {"on": inst.state.get("on", false)}


class Psu24Model:
	extends ComponentModel
	var out: CircuitElement
	var acin: CircuitElement

	func build(b: NetBuilder) -> void:
		acin = b.ac_load(b.node("L"), b.node("N"), 2000.0, 0.0)
		out = b.limited_source(b.node("+V"), b.node("-V"), inst.num("volts", 24.0), inst.num("imax", 5.0), 0.02)
		out.enabled = inst.state.get("run", false)
		b.mark_ground("-V")

	func on_tick(_dt: float) -> void:
		var run := acin.v_rms > 90.0 and acin.v_rms < 265.0
		if run != inst.state.get("run", false):
			inst.state["run"] = run
			out.set_enabled(run)
		var pw := maxf(-out.i * out.v, 0.0) / 0.88 + 3.0
		acin.set_impedance(clampf(acin.v_rms * acin.v_rms / pw, 50.0, 50000.0) if run else 20000.0, 0.0)
		if acin.v_rms > 300.0:
			fail("destroyed", "Power supply destroyed: %s between L and N (two phases connected?)." % fmt(acin.v_rms, "V"))
		elif out.cc_mode and run:
			warn("short" if out.v < 1.0 else "current_limit", "%s output is overloaded (%s)." % [inst.id, fmt(-out.i, "A")])
		else:
			clear_warning()

	func readouts() -> Array:
		return [["Mains input", fmt(acin.v_rms, "V")], ["Output", fmt(out.v, "V")], ["Load", fmt(-out.i, "A")]] if out else []

	func visual() -> Dictionary:
		return {"on": inst.state.get("run", false)}


class BreakerModel:
	extends ComponentModel
	## Thermal-magnetic breaker, curve C: instantaneous above 7 x In.
	var poles: Array[CircuitElement] = []

	func n_poles() -> int:
		return int(inst.def.extra.get("poles", 1))

	func is_on() -> bool:
		return inst.state.get("on", false)

	func build(b: NetBuilder) -> void:
		poles.clear()
		for k in n_poles():
			poles.append(b.contact(b.node(str(k * 2 + 1)), b.node(str(k * 2 + 2)), is_on(), 0.01))

	func set_control(_cname: String, value: Variant) -> void:
		inst.state["on"] = bool(value)
		inst.state["tripped"] = false
		for e in poles:
			e.set_enabled(bool(value))
		if sim:
			sim.event.emit(inst.id, "breaker")

	func get_control(_cname: String) -> Variant:
		return is_on()

	func amps() -> float:
		var m := 0.0
		for e in poles:
			m = maxf(m, maxf(absf(e.i), e.i_rms))
		return m

	func on_tick(dt: float) -> void:
		var rated := inst.num("amps", 10.0)
		var x := amps() / rated
		var th: float = inst.state.get("heat", 0.0)
		th = maxf(th + dt * ((x * x - 1.27) * 0.05 if x > 1.13 else -0.08), 0.0)
		inst.state["heat"] = th
		if is_on() and (x > 7.0 or th >= 1.0):
			for e in poles:
				e.set_enabled(false)
			inst.state["on"] = false
			inst.state["tripped"] = true
			inst.state["heat"] = 0.0
			inst.state["trip_reason"] = "short circuit (%s)" % fmt(x * rated, "A") if x > 7.0 else "overload (%s)" % fmt(x * rated, "A")
			sim.event.emit(inst.id, "breaker")
		if inst.state.get("tripped", false):
			warn("breaker_trip", "%s has tripped on %s." % [inst.id, inst.state.get("trip_reason", "overcurrent")])
		else:
			clear_warning()

	func readouts() -> Array:
		return [["Position", "TRIPPED" if inst.state.get("tripped", false) else ("ON" if is_on() else "OFF")],
			["Current", fmt(amps(), "A")], ["Rating", "C%d" % int(inst.num("amps", 10.0))]]

	func visual() -> Dictionary:
		return {"on": is_on(), "tripped": inst.state.get("tripped", false)}


class ContactorModel:
	extends ComponentModel
	var coil: CircuitElement
	var mains: Array[CircuitElement] = []
	var no: CircuitElement
	var nc: CircuitElement
	var on := false

	func _ac_coil() -> bool:
		return String(inst.params.get("coil", "24V DC")).contains("AC")

	func build(b: NetBuilder) -> void:
		if _ac_coil():
			coil = b.ac_load(b.node("A1"), b.node("A2"), 1500.0, 5200.0)
		else:
			coil = b.resistor(b.node("A1"), b.node("A2"), 192.0)
		coil.enabled = not inst.is_failed()
		mains.clear()
		for k in 3:
			mains.append(b.contact(b.node(str(k * 2 + 1)), b.node(str(k * 2 + 2)), on, 0.005))
		no = b.contact(b.node("13"), b.node("14"), on)
		nc = b.contact(b.node("21"), b.node("22"), not on)

	func coil_volts() -> float:
		return coil.v_rms if _ac_coil() else absf(coil.v)

	func on_tick(dt: float) -> void:
		var vn := 230.0 if _ac_coil() else 24.0
		var v := coil_volts() if coil.enabled else 0.0
		var want := on
		if v > vn * 0.8:
			want = true
		elif v < vn * 0.4:
			want = false
		if inst.state.get("welded", false):
			want = true
		if want != on:
			on = want
			for e in mains:
				e.set_enabled(on)
			no.set_enabled(on)
			nc.set_enabled(not on)
			sim.event.emit(inst.id, "contactor")
		if v > vn * 1.6:
			inst.state["damage"] = float(inst.state.get("damage", 0.0)) + dt
			warn("overvoltage", "%s coil sees %s, rated %s." % [inst.id, fmt(v, "V"), fmt(vn, "V")])
			if inst.state.damage > 1.5:
				fail("burnt", "Contactor coil burnt out by overvoltage.")
		elif v > vn * 0.3 and v < vn * 0.8 and not on:
			warn("undervoltage", "%s coil has only %s and cannot close." % [inst.id, fmt(v, "V")])
		else:
			clear_warning()

	func readouts() -> Array:
		if coil == null:
			return []
		var amps := 0.0
		for e in mains:
			amps = maxf(amps, maxf(e.i_rms, absf(e.i)))
		return [["Coil (%s)" % inst.params.get("coil"), fmt(coil_volts(), "V")], ["State", "CLOSED" if on else "OPEN"],
			["Main current", fmt(amps, "A")], ["13-14 / 21-22", "closed / open" if on else "open / closed"]]

	func visual() -> Dictionary:
		return {"on": on}


class AuxBlockModel:
	extends ComponentModel
	var no: CircuitElement
	var nc: CircuitElement
	var on := false

	func build(b: NetBuilder) -> void:
		no = b.contact(b.node("53"), b.node("54"), on)
		nc = b.contact(b.node("61"), b.node("62"), not on)

	func on_tick(_dt: float) -> void:
		var host: ComponentInstance = sim.graph.get_component(String(inst.params.get("contactor", "K1")))
		var want := false
		if host and host.model is ContactorModel:
			want = (host.model as ContactorModel).on
			clear_warning()
		else:
			warn("no_host", "%s is not mounted on a contactor (setting 'contactor')." % inst.id)
		if want != on:
			on = want
			no.set_enabled(on)
			nc.set_enabled(not on)

	func readouts() -> Array:
		return [["Mounted on", str(inst.params.get("contactor", ""))], ["53-54 / 61-62", "closed / open" if on else "open / closed"]]

	func visual() -> Dictionary:
		return {"on": on}


class OverloadModel:
	extends ComponentModel
	## Class 10 thermal overload relay with phase-loss sensitivity.
	var poles: Array[CircuitElement] = []
	var nc: CircuitElement
	var no: CircuitElement

	func tripped() -> bool:
		return inst.state.get("tripped", false)

	func build(b: NetBuilder) -> void:
		poles.clear()
		for k in 3:
			poles.append(b.contact(b.node(str(k * 2 + 1)), b.node(str(k * 2 + 2)), true, 0.02))
		nc = b.contact(b.node("95"), b.node("96"), not tripped())
		no = b.contact(b.node("97"), b.node("98"), tripped())

	func _set_trip(t: bool) -> void:
		if t == tripped():
			return
		inst.state["tripped"] = t
		if nc:
			nc.set_enabled(not t)
			no.set_enabled(t)
		if sim:
			sim.event.emit(inst.id, "relay")

	func set_control(cname: String, value: Variant) -> void:
		match cname:
			"reset":
				if value and float(inst.state.get("heat", 0.0)) < 0.7:
					_set_trip(false)
			"test":
				if value:
					_set_trip(true)
			"setting":
				inst.params["amps"] = float(value)

	func get_control(cname: String) -> Variant:
		return inst.num("amps", 4.0) if cname == "setting" else false

	func on_tick(dt: float) -> void:
		var hi := 0.0
		var lo := INF
		for e in poles:
			hi = maxf(hi, e.i_rms)
			lo = minf(lo, e.i_rms)
		var x := hi / inst.num("amps", 4.0)
		if hi > 0.3 and lo < hi * 0.3:
			x *= 1.3       # differential slide accelerates tripping on phase loss
		var th: float = inst.state.get("heat", 0.0)
		# normalised I2t: 1.2 x setting trips in about 7 min, 1.5 x in 2 min, 6 x in 4 s
		th += dt * ((x * x - 1.1) * 0.007 if x > 1.05 else -0.05)
		th = clampf(th, 0.0, 1.2)
		inst.state["heat"] = th
		if th >= 1.0:
			_set_trip(true)
		if tripped():
			warn("overload_trip", "%s has tripped: motor overload or phase loss. Remove the cause, let it cool and press RESET." % inst.id)
		elif x > 1.05:
			warn("overload", "%s: %s exceeds the %s setting." % [inst.id, fmt(hi, "A"), fmt(inst.num("amps", 4.0), "A")])
		else:
			clear_warning()

	func readouts() -> Array:
		var s := PackedStringArray()
		for e in poles:
			s.append(fmt(e.i_rms, "A"))
		return [["Setting", fmt(inst.num("amps", 4.0), "A")], ["Currents", " / ".join(s)], ["Thermal state", "%d %%" % roundi(float(inst.state.get("heat", 0.0)) * 100.0)],
			["State", "TRIPPED" if tripped() else "ready"]]

	func visual() -> Dictionary:
		return {"on": not tripped(), "tripped": tripped()}


class PanelButtonModel:
	extends ComponentModel
	var el: CircuitElement
	var pressed := false

	func _nc() -> bool:
		return inst.def.extra.get("nc", false)

	func build(b: NetBuilder) -> void:
		el = b.contact(b.node("11" if _nc() else "13"), b.node("12" if _nc() else "14"), pressed != _nc())

	func set_control(_cname: String, value: Variant) -> void:
		if bool(value) == pressed:
			return
		pressed = bool(value)
		if el:
			el.set_enabled(pressed != _nc())
		if sim:
			sim.event.emit(inst.id, "button")

	func get_control(_cname: String) -> Variant:
		return pressed

	func readouts() -> Array:
		return [["Button", "pressed" if pressed else "released"], ["Contact", "closed" if el and el.enabled else "open"]]

	func visual() -> Dictionary:
		return {"pressed": pressed}


class EstopModel:
	extends ComponentModel
	## Latching mushroom head with two positively driven NC contacts.
	var c1: CircuitElement
	var c2: CircuitElement

	func latched() -> bool:
		return inst.state.get("latched", false)

	func build(b: NetBuilder) -> void:
		c1 = b.contact(b.node("11"), b.node("12"), not latched())
		c2 = b.contact(b.node("21"), b.node("22"), not latched())

	func set_control(_cname: String, value: Variant) -> void:
		if bool(value) == latched():
			return
		inst.state["latched"] = bool(value)
		if c1:
			c1.set_enabled(not latched())
			c2.set_enabled(not latched())
		if sim:
			sim.event.emit(inst.id, "estop")

	func get_control(_cname: String) -> Variant:
		return latched()

	func readouts() -> Array:
		return [["Emergency stop", "ACTIVATED (twist to release)" if latched() else "released"], ["11-12, 21-22", "open" if latched() else "closed"]]

	func visual() -> Dictionary:
		return {"pressed": latched()}


class SelectorModel:
	extends ComponentModel
	var c1: CircuitElement
	var c2: CircuitElement

	func pos() -> int:
		return int(inst.state.get("pos", 1))

	func build(b: NetBuilder) -> void:
		c1 = b.contact(b.node("13"), b.node("14"), pos() == 0)
		c2 = b.contact(b.node("23"), b.node("24"), pos() == 2)

	func set_control(_cname: String, value: Variant) -> void:
		inst.state["pos"] = clampi(int(value), 0, 2)
		if c1:
			c1.set_enabled(pos() == 0)
			c2.set_enabled(pos() == 2)
		if sim:
			sim.event.emit(inst.id, "switch")

	func get_control(_cname: String) -> Variant:
		return pos()

	func readouts() -> Array:
		return [["Position", ["I (13-14)", "0", "II (23-24)"][pos()]]]

	func visual() -> Dictionary:
		return {"pos": pos()}


class PilotLampModel:
	extends ComponentModel
	var el: CircuitElement

	func build(b: NetBuilder) -> void:
		el = b.resistor(b.node("X1"), b.node("X2"), 1200.0)
		el.enabled = not inst.is_failed()

	func on_tick(dt: float) -> void:
		if absf(el.v) > 36.0:
			inst.state["damage"] = float(inst.state.get("damage", 0.0)) + dt
			warn("overvoltage", "%s sees %s, rated 24 V." % [inst.id, fmt(absf(el.v), "V")])
			if inst.state.damage > 1.0:
				fail("burnt", "Pilot lamp destroyed by overvoltage.")
		else:
			clear_warning()

	func readouts() -> Array:
		return [["Voltage", fmt(el.v, "V")], ["Current", fmt(el.i, "A")]] if el else []

	func visual() -> Dictionary:
		return {"brightness": clampf((absf(el.v) - 9.0) / 15.0, 0.0, 1.2) if el and el.enabled else 0.0,
			"color": SemiconductorModels.LED_COLOR.get(inst.params.get("color", "green"), Color.GREEN), "failed": inst.is_failed()}


class Relay24Model:
	extends ComponentModel
	var coil: CircuitElement
	var cs: Array[CircuitElement] = []
	var on := false

	func build(b: NetBuilder) -> void:
		coil = b.resistor(b.node("A1"), b.node("A2"), 900.0)
		cs.clear()
		for k in [1, 2]:
			cs.append(b.contact(b.node("%d1" % k), b.node("%d4" % k), on))
			cs.append(b.contact(b.node("%d1" % k), b.node("%d2" % k), not on))

	func on_tick(_dt: float) -> void:
		var v := absf(coil.v)
		var want := true if v > 17.0 else (false if v < 4.0 else on)
		if want != on:
			on = want
			for k in 2:
				cs[k * 2].set_enabled(on)
				cs[k * 2 + 1].set_enabled(not on)
			sim.event.emit(inst.id, "relay")

	func readouts() -> Array:
		return [["Coil", fmt(coil.v, "V")], ["State", "energised (x1-x4)" if on else "released (x1-x2)"]] if coil else []

	func visual() -> Dictionary:
		return {"on": on}


class Motor3Model:
	extends ComponentModel
	## Squirrel-cage induction motor, star connected, per-phase equivalent
	## circuit. Torque uses positive and negative sequence voltages, so phase
	## loss, unbalance and reversed rotation follow from the wiring.
	const R1 := 4.6
	const X1 := 5.2
	const R2 := 4.2
	const X2 := 5.2
	const XM := 125.0
	const WS := 157.08          ## synchronous speed, 4 poles at 50 Hz
	var ph: Array[CircuitElement] = []
	var omega := 0.0
	var torque := 0.0
	var v_pos := 0.0
	var v_neg := 0.0

	func _z(s: float) -> Array:
		# R1 + jX1 + (jXm || (R2/s + jX2)); returns [r, x]
		var ss := s if absf(s) > 0.0015 else 0.0015
		var a := R2 / ss
		var d := a * a + (X2 + XM) * (X2 + XM)
		var rr := XM * XM * a / d
		var xx := XM * (a * a + X2 * (X2 + XM)) / d
		return [R1 + rr, X1 + xx]

	func build(b: NetBuilder) -> void:
		ph.clear()
		var star := b.internal("star")
		var z := _z(1.0 - absf(omega) / WS)
		for p in ["U", "V", "W"]:
			var e := b.ac_load(b.node(p), star, z[0], z[1])
			e.enabled = not inst.is_failed()
			ph.append(e)

	func _torque(v: float, s: float) -> float:
		if v < 0.5 or absf(s) < 1e-5:
			return 0.0
		var d := R1 * R1 + (X1 + XM) * (X1 + XM)
		var vth := v * XM / sqrt(d)
		var rth := R1 * XM * XM / d
		var xth := XM * (R1 * R1 + X1 * (X1 + XM)) / d
		var a := R2 / s
		return 3.0 * vth * vth * a / ((rth + a) * (rth + a) + (xth + X2) * (xth + X2)) / WS

	func amps() -> float:
		var m := 0.0
		for e in ph:
			m = maxf(m, e.i_rms)
		return m

	func on_tick(dt: float) -> void:
		# symmetrical components of the phase voltages
		var va := Vector2(ph[0].v, ph[0].v_im)
		var vb := Vector2(ph[1].v, ph[1].v_im)
		var vc := Vector2(ph[2].v, ph[2].v_im)
		var rot := deg_to_rad(120.0)
		v_pos = ((va + vb.rotated(rot) + vc.rotated(-rot)) / 3.0).length()
		v_neg = ((va + vb.rotated(-rot) + vc.rotated(rot)) / 3.0).length()
		var s := 1.0 - omega / WS
		var steps := 4
		var j := 0.012 * inst.num("inertia", 1.5)
		var t_rated := 10.0
		for k in steps:
			s = 1.0 - omega / WS
			torque = _torque(v_pos, s) - _torque(v_neg, 2.0 - s)
			var tl := t_rated * inst.num("load", 0.6) * pow(absf(omega) / 150.0, 2.0) + 0.25
			if inst.state.get("jam", false):
				omega = 0.0
				break
			if absf(omega) < 0.8 and absf(torque) < 0.3:
				omega = 0.0
			else:
				omega += dt / steps * (torque - signf(omega if absf(omega) > 0.8 else torque) * tl) / j
		var slip_f := 1.0 - absf(omega) / WS if v_pos >= v_neg or omega >= 0.0 else 1.0 - absf(omega) / WS
		var z := _z(slip_f)
		for e in ph:
			e.set_impedance(z[0], z[1])
		var a := amps()
		var temp := heat(dt, a * a * (R1 + R2) * 3.0, 0.25, 180.0)   # about 14 s locked-rotor time
		var live := 0
		for e in ph:
			if e.i_rms > 0.2:
				live += 1
		if temp > 165.0:
			fail("burnt", "Motor windings burnt out: sustained overcurrent without working overload protection.")
		elif a > 0.5 and live == 2:
			warn("phase_loss", "%s runs on two phases only and draws %s." % [inst.id, fmt(a, "A")])
		elif a > 0.5 and absf(omega) < 5.0 and inst.state.get("jam", false):
			warn("stall", "%s is blocked and draws %s." % [inst.id, fmt(a, "A")])
		elif a > 4.4 and absf(omega) > 100.0:
			warn("overload", "%s is overloaded: %s (rated 3.5 A)." % [inst.id, fmt(a, "A")])
		else:
			clear_warning()

	func rpm() -> float:
		return omega * 60.0 / TAU

	func set_control(_cname: String, value: Variant) -> void:
		inst.state["jam"] = bool(value)

	func get_control(_cname: String) -> Variant:
		return inst.state.get("jam", false)

	func readouts() -> Array:
		if ph.is_empty():
			return []
		return [["Speed", "%d rpm%s" % [roundi(absf(rpm())), " (reverse)" if omega < -1.0 else ""]], ["Currents U/V/W", "%.2f / %.2f / %.2f A" % [ph[0].i_rms, ph[1].i_rms, ph[2].i_rms]],
			["Phase voltage", fmt(ph[0].v_rms, "V")], ["Torque", "%.1f Nm" % torque], ["Winding", "%.0f °C" % inst.state.get("temp", AMBIENT)]]

	func visual() -> Dictionary:
		return {"rpm": rpm(), "hum": amps() > 0.5}


class LimitSwitchModel:
	extends ComponentModel
	var no: CircuitElement
	var nc: CircuitElement

	func active() -> bool:
		return inst.state.get("manual", false) or (sim != null and inst.params.get("follows", "Manual") == "Work-piece" and sim.env.get_value("part") > 0.5)

	func build(b: NetBuilder) -> void:
		no = b.contact(b.node("13"), b.node("14"), active())
		nc = b.contact(b.node("21"), b.node("22"), not active())

	func on_tick(_dt: float) -> void:
		if no.enabled != active():
			no.set_enabled(active())
			nc.set_enabled(not active())
			sim.event.emit(inst.id, "button")

	func set_control(_cname: String, value: Variant) -> void:
		inst.state["manual"] = bool(value)

	func get_control(_cname: String) -> Variant:
		return inst.state.get("manual", false)

	func readouts() -> Array:
		return [["Actuator", "operated" if active() else "free"], ["13-14 / 21-22", "closed / open" if active() else "open / closed"]]

	func visual() -> Dictionary:
		return {"on": active()}


class ProximityModel:
	extends PoweredModel
	## Inductive 3-wire PNP NO sensor.
	var out: CircuitElement
	var on := false

	func build_module(b: NetBuilder) -> void:
		out = b.contact(b.node("BN"), b.node("BK"), on, 12.0)
		out.domain = CircuitElement.Domain.DC

	func module_tick(_dt: float) -> void:
		on = powered and sim.env.get_value("part") > 0.5
		out.set_enabled(on)

	func readouts() -> Array:
		return supply_readout() + [["Target", "detected" if on else "none"]]

	func visual() -> Dictionary:
		return {"on": on}


class WallSwitchModel:
	extends ComponentModel
	## Installation switch: one-way (1 - 2) or two-way (COM - L1 / L2).
	var a: CircuitElement
	var b2: CircuitElement

	func on() -> bool:
		return inst.state.get("on", false)

	func build(b: NetBuilder) -> void:
		b2 = null
		if inst.def.extra.get("two_way", false):
			a = b.contact(b.node("COM"), b.node("L1"), not on())
			b2 = b.contact(b.node("COM"), b.node("L2"), on())
		else:
			a = b.contact(b.node("1"), b.node("2"), on())

	func set_control(_cname: String, value: Variant) -> void:
		inst.state["on"] = bool(value)
		if a:
			if b2:
				a.set_enabled(not on())
				b2.set_enabled(on())
			else:
				a.set_enabled(on())
		if sim:
			sim.event.emit(inst.id, "switch")

	func get_control(_cname: String) -> Variant:
		return on()

	func readouts() -> Array:
		if inst.def.extra.get("two_way", false):
			return [["Contact", "COM - L2" if on() else "COM - L1"]]
		return [["Contact", "closed" if on() else "open"]]

	func visual() -> Dictionary:
		return {"on": on()}
