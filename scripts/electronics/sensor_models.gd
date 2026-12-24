class_name SensorModels
extends RefCounted
## Environmental sensors. All outputs derive from SimEnvironment through the
## transfer functions documented in docs/SENSORS.md and from the supply state.


class LdrModel:
	extends ComponentModel
	var el: CircuitElement

	## GL5528: 15 kOhm at 10 lx, gamma 0.7, 1 MOhm dark.
	static func ohms_at(lux: float) -> float:
		return clampf(15000.0 * pow(maxf(lux, 0.05) / 10.0, -0.7), 100.0, 1e6)

	func build(b: NetBuilder) -> void:
		el = b.resistor(b.node("1"), b.node("2"), ohms_at(sim.env.get_value("light")))

	func on_tick(_dt: float) -> void:
		var r := ohms_at(sim.env.get_value("light"))
		if absf(r - el.value) > el.value * 0.002:
			el.set_value(r)

	func readouts() -> Array:
		return [["Illuminance", "%d lx" % roundi(sim.env.get_value("light"))], ["Resistance", fmt(el.value, "Ω")], ["Voltage", fmt(el.v, "V")]] if el else []


class AnalogSensorModel:
	extends PoweredModel
	var out: CircuitElement
	var dout: CircuitElement
	var _warm := 0.0

	func build_module(b: NetBuilder) -> void:
		out = b.source(b.node("AO"), b.node("GND"), 0.0, float(inst.def.extra.get("rout", 1000.0)))
		dout = null
		if inst.def.has_pin("DO"):
			dout = b.source(b.node("DO"), b.node("GND"), 0.0, 1000.0)
		_warm = inst.state.get("warm", 0.0)

	func _level() -> float:
		var e := sim.env
		match inst.def.extra.get("kind", ""):
			"lm35":
				return clampf(e.get_value("temperature") * 0.01, 0.0, vcc - 1.0)
			"tmp36":
				return clampf(0.5 + e.get_value("temperature") * 0.01, 0.0, vcc - 0.3)
			"hih4030":
				return vcc * (0.0062 * e.get_value("humidity") + 0.16)
			"temt6000":
				return minf(e.get_value("light") * 0.005, vcc - 0.2)
			"soil":
				return lerpf(2.8, 1.2, e.get_value("soil") / 100.0)
			"rain":
				return vcc * (1.0 - 0.82 * e.get_value("rain") / 100.0)
			"mq2":
				var rs := pow(e.get_value("gas") / 574.0, -1.0 / 2.222) * 9.83 * 0.35
				return vcc * 1.0 / (rs + 1.0) * clampf(_warm / 15.0, 0.05, 1.0)
		return 0.0

	func _compare(v: float) -> bool:
		return v < vcc * inst.num("threshold", 0.5) if inst.def.extra.get("kind") == "rain" else v > vcc * inst.num("threshold", 0.5)

	func module_tick(dt: float) -> void:
		var v := 0.0
		if powered:
			_warm = minf(_warm + dt, 30.0)
			v = _level()
		else:
			_warm = maxf(_warm - dt, 0.0)
		inst.state["warm"] = _warm
		if absf(v - out.value) > 0.0008:
			out.set_value(v)
		if dout:
			dout.set_value(vcc if powered and not _compare(v) else 0.0)

	func readouts() -> Array:
		var r := supply_readout()
		r.append(["Analog output", fmt(out.v, "V") if out else "-"])
		if dout:
			r.append(["Digital output", "LOW (triggered)" if dout.value < 0.5 and powered else "HIGH"])
		if inst.def.extra.get("kind") == "mq2" and _warm < 15.0 and powered:
			r.append(["Heater", "warming up %d s" % ceili(15.0 - _warm)])
		return r


class DigitalSensorModel:
	extends PoweredModel
	var out: CircuitElement
	var active := false
	var _hold := 0.0

	func build_module(b: NetBuilder) -> void:
		if inst.def.extra.get("open_collector", false):
			out = b.contact(b.node("OUT"), b.node("GND"), false, 15.0)
			out.domain = CircuitElement.Domain.DC
		else:
			out = b.source(b.node("OUT"), b.node("GND"), 0.0, 220.0)

	func module_tick(dt: float) -> void:
		var e := sim.env
		var hit := false
		match inst.def.extra.get("kind", ""):
			"pir":
				if powered and e.get_value("motion") > 0.5:
					_hold = inst.num("hold", 3.0)
				_hold = maxf(_hold - dt, 0.0)
				hit = _hold > 0.0
			"ir":
				hit = e.get_value("obstacle") < inst.num("range", 12.0)
			"hall":
				hit = e.get_value("magnet") > inst.num("threshold", 10.0)
		active = hit and powered
		if inst.def.extra.get("open_collector", false):
			out.set_enabled(active)
		elif inst.def.extra.get("active_low", false):
			out.set_value(0.0 if active or not powered else vcc)
		else:
			out.set_value((3.3 if inst.def.extra.get("kind") == "pir" else vcc) if active else 0.0)

	func readouts() -> Array:
		return supply_readout() + [["Detection", "ACTIVE" if active else "idle"], ["Output", fmt(sim.voltage_between(inst.key("OUT"), inst.key("GND")), "V") if sim else "-"]]

	func visual() -> Dictionary:
		return {"on": active, "power": powered}


class BusSensorModel:
	extends PoweredModel
	## DHT11/22, HC-SR04 and RC522. They answer to protocol requests issued by
	## the microcontroller libraries over verified electrical connections.
	var io: CircuitElement
	var _trig_at := -1.0
	var _armed := false
	var _last_read := -10.0
	var reading := {}

	func kind() -> String:
		return inst.def.extra.get("kind", "")

	func build_module(b: NetBuilder) -> void:
		match kind():
			"dht11", "dht22":
				io = b.resistor(b.node("DATA"), b.node("VCC"), 10000.0)     # module pull-up
			"hcsr04":
				io = b.source(b.node("ECHO"), b.node("GND"), 0.0, 100.0)
				b.resistor(b.node("TRIG"), b.node("GND"), 50000.0)
				sim.listen_edges(inst.key("TRIG"), self)
			"rc522":
				io = b.resistor(b.node("SDA"), b.node("GND"), 1e6)
				for p in ["SCK", "MOSI", "MISO", "RST"]:
					b.resistor(b.node(p), b.node("GND"), 1e6)

	func on_edge(_pin: String, high: bool, t: float) -> void:
		if not powered:
			return
		if high:
			sim.ensure_solved()
			_armed = sim.voltage_between(inst.key("TRIG"), inst.key("GND")) > 2.0
			_trig_at = t
		elif _armed:
			_armed = false
			if t - _trig_at >= 9.5e-6:
				_trig_at = t
				reading = {"t": t, "cm": sim.env.get_value("distance")}

	## Echo pulse width in microseconds after a valid trigger, 0 = no echo.
	func echo_us(now: float) -> float:
		if not powered or reading.is_empty() or now - float(reading.t) > 0.03:
			return 0.0
		var cm: float = reading.cm
		reading = {}
		if cm < 2.0 or cm > 400.0:
			return 0.0
		# speed of sound depends on air temperature
		var c := (331.3 + 0.606 * sim.env.get_value("temperature")) * 1e-4
		return 2.0 * cm / c

	## {ok, temperature, humidity} with the resolution and limits of the part.
	func read_dht(now: float) -> Dictionary:
		if not powered:
			return {"ok": false}
		var min_gap := 1.0 if kind() == "dht11" else 2.0
		if now - _last_read < min_gap and not reading.is_empty():
			return reading
		_last_read = now
		var t := sim.env.get_value("temperature")
		var h := sim.env.get_value("humidity")
		if kind() == "dht11":
			t = clampf(roundf(t), 0.0, 50.0)
			h = clampf(roundf(h), 20.0, 90.0)
		else:
			t = clampf(snappedf(t, 0.1), -40.0, 80.0)
			h = clampf(snappedf(h, 0.1), 0.0, 100.0)
		reading = {"ok": true, "temperature": t, "humidity": h}
		return reading

	func card() -> String:
		return String(sim.env.values.get("rfid_card", "")) if powered else ""

	func readouts() -> Array:
		var r := supply_readout()
		match kind():
			"dht11", "dht22":
				if reading.get("ok", false):
					r.append(["Last answer", "%.1f °C  %.1f %%" % [reading.temperature, reading.humidity]])
			"hcsr04":
				r.append(["Target", "%.1f cm" % sim.env.get_value("distance")] if sim else ["Target", "-"])
			"rc522":
				r.append(["Card in field", card() if card() != "" else "none"])
		return r

	func visual() -> Dictionary:
		return {"power": powered}
