class_name InstrumentModels
extends RefCounted
## Multimeter and oscilloscope. Both load the circuit like real instruments.


class MultimeterModel:
	extends ComponentModel
	## The meter is part of the circuit: 10 MOhm in voltage mode, a shunt in
	## current mode, and its own test source for resistance and diode tests.
	const MODES := ["OFF", "V DC", "V AC", "mA DC", "A DC", "OHM", "CONT", "DIODE"]
	var el: CircuitElement
	var _q := 0.0
	var _t := 0.0
	var _hold := 0.0
	var text := ""
	var unit := ""
	var value := 0.0             ## last displayed value in base units
	var valid := false
	var beep := false
	var _capture := WaveformCapture.new()
	var _live := false

	func setup() -> void:
		wants_steps = true

	func mode() -> String:
		return inst.state.get("mode", "OFF")

	func _attached() -> bool:
		return sim != null and sim.graph.is_connected_key(inst.key("RED")) and sim.graph.is_connected_key(inst.key("COM"))

	func build(b: NetBuilder) -> void:
		el = null
		var r := b.node("RED")
		var c := b.node("COM")
		match mode():
			"V DC", "V AC":
				el = b.resistor(r, c, 1e7)
			"mA DC":
				el = b.resistor(r, c, 1.0)
				el.enabled = not inst.state.get("fuse_ma", false)
			"A DC":
				el = b.resistor(r, c, 0.01)
				el.enabled = not inst.state.get("fuse_a", false)
			"OHM":
				# 0.4 V test voltage keeps silicon junctions off, like a real DMM
				el = b.source(r, c, 0.4, 1000.0)
			"CONT":
				el = b.source(r, c, 0.4, 1000.0)
			"DIODE":
				el = b.source(r, c, 3.3, 1500.0)

	func set_control(cname: String, val: Variant) -> void:
		if cname == "mode" and val != mode():
			inst.state["mode"] = val
			if sim:
				sim.request_rebuild()
				sim.event.emit(inst.id, "knob")
		elif cname == "fuse":
			inst.state.erase("fuse_ma")
			inst.state.erase("fuse_a")
			if sim:
				sim.request_rebuild()

	func get_control(cname: String) -> Variant:
		return mode() if cname == "mode" else null

	func on_step(h: float) -> void:
		if el:
			_q += (el.i if mode() in ["mA DC", "A DC"] else el.v) * h
			_t += h

	## Another energised source on the measured network invalidates ohms tests.
	func _externally_powered() -> bool:
		for isl in sim.solver.islands:
			if not isl.elements.has(el):
				continue
			for e in isl.elements:
				if e == el or not e.enabled or absf(e.value) < 0.05:
					continue
				if e.kind == CircuitElement.Kind.VSOURCE or e.kind == CircuitElement.Kind.VSOURCE_R \
						or e.kind == CircuitElement.Kind.LIMITED_SOURCE or e.kind == CircuitElement.Kind.ISOURCE:
					return true
		return false

	func on_tick(dt: float) -> void:
		_hold += dt
		var m := mode()
		if m == "OFF" or el == null:
			text = ""
			unit = ""
			valid = false
			beep = false
			return
		var avg := _q / _t if _t > 0.0 else 0.0
		if m == "V AC":
			_ac_tick()
		if m == "mA DC" and absf(avg) > 0.44:
			inst.state["fuse_ma"] = true
			sim.request_rebuild()
			sim.component_failed.emit(inst.id, "The 400 mA fuse of the multimeter has blown.")
		elif m == "A DC" and absf(avg) > 11.0:
			inst.state["fuse_a"] = true
			sim.request_rebuild()
			sim.component_failed.emit(inst.id, "The 10 A fuse of the multimeter has blown.")
		if m == "CONT":
			beep = _attached() and _ohms(avg) < 50.0 and not _externally_powered()
		else:
			beep = false
		if _hold < 0.3:
			return
		_hold = 0.0
		_q = 0.0
		_t = 0.0
		_refresh(m, avg)

	func _ohms(v_avg: float) -> float:
		var amps := (el.value - v_avg) / el.r
		return v_avg / amps if amps > 4e-9 else INF

	func _ac_tick() -> void:
		if sim.ac_between(inst.key("RED"), inst.key("COM")) > 0.01:
			return
		if not _capture.running and WaveformCapture.has_fast_signal(sim) and _hold >= 0.29:
			_capture.start(sim, 0.05, [[inst.key("RED"), inst.key("COM")]])
		if _capture.running:
			_capture.advance(1500)

	func _refresh(m: String, avg: float) -> void:
		valid = _attached()
		value = avg
		match m:
			"V DC":
				if absf(avg) < 0.0005 or not valid:
					value = 0.0
				if absf(value) > 1000.0:
					_over("V")
				elif absf(value) < 0.6:
					_show(value * 1000.0, "mV", 1)
				else:
					_auto(value, "V")
			"V AC":
				var mains := sim.ac_between(inst.key("RED"), inst.key("COM"))
				value = mains
				if mains <= 0.01 and _capture.done and _capture.error == "" and WaveformCapture.has_fast_signal(sim):
					value = WaveformCapture.analyse(_capture.data[0], 0.05).get("ac_rms", 0.0)
				_auto(value, "V")
			"mA DC":
				if inst.state.get("fuse_ma", false):
					_msg("FUSE")
				else:
					_show(value * 1000.0, "mA", 2 if absf(value) < 0.06 else 1)
			"A DC":
				if inst.state.get("fuse_a", false):
					_msg("FUSE")
				else:
					_show(value, "A", 3)
			"OHM", "CONT":
				if _externally_powered():
					_msg("PWR")
					value = NAN
					return
				value = _ohms(avg)
				if value > 6e7 or is_inf(value):
					_over("Ω")
				elif value < 600.0:
					_show(value, "Ω", 1)
				elif value < 6e3:
					_show(value / 1e3, "kΩ", 3)
				elif value < 6e4:
					_show(value / 1e3, "kΩ", 2)
				elif value < 6e5:
					_show(value / 1e3, "kΩ", 1)
				else:
					_show(value / 1e6, "MΩ", 2)
			"DIODE":
				if _externally_powered():
					_msg("PWR")
				elif avg > 3.0:
					_over("V")
				else:
					_show(avg, "V", 3)

	func _auto(v: float, u: String) -> void:
		var m := absf(v)
		_show(v, u, 3 if m < 6.0 else (2 if m < 60.0 else (1 if m < 600.0 else 0)))

	func _show(v: float, u: String, dec: int) -> void:
		text = String.num(v, dec).pad_decimals(dec)
		if text == "-" + "0".pad_decimals(dec):
			text = "0".pad_decimals(dec)
		unit = u

	func _over(u: String) -> void:
		text = "OL"
		unit = u

	func _msg(s: String) -> void:
		text = s
		unit = ""
		valid = false

	func readouts() -> Array:
		return [["Mode", mode()], ["Reading", (text + " " + unit) if text != "" else "-"]]

	func visual() -> Dictionary:
		return {"text": text, "unit": unit, "mode": mode(), "beep": beep, "mode_index": MODES.find(mode())}


class OscilloscopeModel:
	extends ComponentModel
	## Two channels, 10 x 8 divisions. Fast periodic signals are captured with a
	## true-time transient of the live circuit; slow ones come from the ring
	## buffer that is filled every simulation tick.
	const TDIV := [20e-6, 50e-6, 100e-6, 200e-6, 500e-6, 1e-3, 2e-3, 5e-3, 10e-3, 20e-3, 50e-3, 0.1, 0.2, 0.5, 1.0]
	const VDIV := [0.02, 0.05, 0.1, 0.2, 0.5, 1.0, 2.0, 5.0, 10.0]
	const DEFAULTS := {"tdiv": 1e-3, "v1": 1.0, "v2": 1.0, "pos1": 0.0, "pos2": -2.0, "trig": 1.0, "tch": "CH1", "run": true}
	var on := true
	var traces: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]   ## volts, equally spaced over 10 div
	var stats: Array[Dictionary] = [{}, {}]
	var triggered := false
	var mode_text := "ROLL"
	var _cap := WaveformCapture.new()
	var _wait := 0.0

	func build(b: NetBuilder) -> void:
		b.resistor(b.node("CH1"), b.node("GND"), 1e6)
		b.resistor(b.node("CH2"), b.node("GND"), 1e6)

	func setting(k: String) -> Variant:
		return inst.state.get(k, DEFAULTS.get(k))

	func set_control(cname: String, val: Variant) -> void:
		if cname in ["tdiv", "v1", "v2"]:
			val = _parse(String(val)) if val is String else float(val)
		inst.state[cname] = val
		_cap.running = false
		if sim:
			sim.event.emit(inst.id, "knob")

	func get_control(cname: String) -> Variant:
		var v: Variant = setting(cname)
		if cname == "tdiv":
			return _label(v, "s")
		if cname in ["v1", "v2"]:
			return _label(v, "V")
		return v

	## Text of a dial position, equal to the options in the component data.
	static func _label(v: float, unit: String) -> String:
		if v >= 0.9995:
			return "%d %s" % [roundi(v), unit]
		return "%d m%s" % [roundi(v * 1e3), unit] if v >= 0.9995e-3 else "%d µ%s" % [roundi(v * 1e6), unit]

	static func _parse(t: String) -> float:
		for list: Array in [TDIV, VDIV]:
			for x: float in list:
				if _label(x, "s") == t or _label(x, "V") == t:
					return x
		push_error("Unknown dial position '%s'" % t)
		return 1.0

	func on_tick(dt: float) -> void:
		sim.history.watch(inst.id + ":1", inst.key("CH1"), inst.key("GND"))
		sim.history.watch(inst.id + ":2", inst.key("CH2"), inst.key("GND"))
		if not setting("run"):
			mode_text = "STOP"
			return
		var span: float = float(setting("tdiv")) * 10.0
		_wait -= dt
		if span <= 0.25 and WaveformCapture.has_fast_signal(sim):
			if not _cap.running and _wait <= 0.0:
				_cap.samples = 640
				_cap.start(sim, span * 2.0, [[inst.key("CH1"), inst.key("GND")], [inst.key("CH2"), inst.key("GND")]])
			if _cap.running:
				_cap.advance(2200)
				if _cap.done and _cap.error == "":
					_take_capture(span)
					_wait = 0.12
			return
		_roll(span)

	func _take_capture(span: float) -> void:
		var tch := 0 if setting("tch") == "CH1" else 1
		var lvl := float(setting("trig"))
		var src := _cap.data[tch]
		var n := src.size() / 2
		var at := 0
		triggered = false
		for k in range(1, n):
			if src[k - 1] < lvl and src[k] >= lvl:
				at = k
				triggered = true
				break
		for c in 2:
			traces[c] = _cap.data[c].slice(at, at + n)
			stats[c] = WaveformCapture.analyse(_cap.data[c], span * 2.0)
		mode_text = "TRIG" if triggered else "AUTO"

	func _roll(span: float) -> void:
		mode_text = "ROLL"
		triggered = false
		for c in 2:
			var pts := sim.history.recent("%s:%d" % [inst.id, c + 1], span, sim.time)
			var out := PackedFloat32Array()
			out.resize(320)
			if pts.is_empty():
				out.fill(0.0)
			else:
				var j := 0
				for k in 320:
					var t := span * k / 319.0
					while j < pts.size() - 1 and pts[j + 1].x <= t:
						j += 1
					out[k] = pts[j].y if t >= pts[0].x else NAN
			traces[c] = out
			var clean := PackedFloat32Array()
			for v in out:
				if not is_nan(v):
					clean.append(v)
			stats[c] = WaveformCapture.analyse(clean, span * clean.size() / 320.0)

	func dispose() -> void:
		if sim:
			sim.history.unwatch(inst.id + ":1")
			sim.history.unwatch(inst.id + ":2")
		super()

	func readouts() -> Array:
		if sim == null:
			return []
		var out := []
		for c in 2:
			var s := stats[c]
			if s.is_empty():
				continue
			out.append(["CH%d Vpp" % (c + 1), fmt(s.vpp, "V")])
			out.append(["CH%d mean" % (c + 1), fmt(s.mean, "V")])
			out.append(["CH%d freq" % (c + 1), fmt(s.freq, "Hz") if s.freq > 0.0 else "-"])
		return out

	func visual() -> Dictionary:
		return {"on": on}
