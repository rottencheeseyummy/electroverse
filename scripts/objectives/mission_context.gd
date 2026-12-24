class_name MissionContext
extends RefCounted
## Functions available to mission conditions (data/missions/*.json). Each one
## reads the live simulation of the bench; conditions are Godot Expressions
## evaluated on this object, so data files cannot run arbitrary code.

const SAFE_NAME := "^[A-Za-z_][A-Za-z0-9_]*$"

var bench: Bench
var g: CircuitGraph
var sim: CircuitSimulation
var messages: Array[Dictionary] = []     ## routed MQTT messages {topic, payload, from, t}
var answers := {}                        ## question id -> number typed by the player
var baseline := {}                       ## "U1:13" -> toggle count at mission start
var time := 0.0
var peak_led := 0.0
var failures := 0                        ## parts destroyed during the mission
var _rate := {}


func bind(b: Bench) -> void:
	bench = b
	sim = b.sim
	g = b.sim.graph


func _parts(kind: String) -> Array[ComponentInstance]:
	var l := g.of_type(kind)
	return l if not l.is_empty() else g.of_model(kind)


# --- circuit --------------------------------------------------------------------------

func count(kind: String) -> int:
	return _parts(kind).size()


func lit(kind: String, min_level := 0.08) -> int:
	var n := 0
	for c in _parts(kind):
		if float(c.model.visual().get("brightness", 0.0)) >= min_level and not c.is_failed():
			n += 1
	return n


## Largest and smallest LED current in mA among lit LEDs.
func led_max_ma() -> float:
	var m := 0.0
	for c in g.of_type("led"):
		m = maxf(m, float(c.model.i_avg) * 1000.0)
	return m


func led_min_ma() -> float:
	var m := INF
	for c in g.of_type("led"):
		m = minf(m, float(c.model.i_avg) * 1000.0)
	return m if m < INF else 0.0


## Highest LED current since the start of the assignment.
func led_peak_ma() -> float:
	return peak_led


## Called by the runner several times per second.
func observe() -> void:
	peak_led = maxf(peak_led, led_max_ma())


func control_value(kind: String, cname: String) -> float:
	for c in _parts(kind):
		var v: Variant = c.model.get_control(cname)
		return float(v) if v != null else 0.0
	return 0.0


func knob(kind: String) -> float:
	return control_value(kind, "pos")


## Voltage across a two-terminal part (first pin minus second pin).
func across(kind: String, index := 0) -> float:
	var l := _parts(kind)
	if index >= l.size():
		return 0.0
	return sim.voltage_between(l[index].key(l[index].def.pins[0].n), l[index].key(l[index].def.pins[1].n))


func pin_v(kind: String, pin: String, ref: String, index := 0) -> float:
	var l := _parts(kind)
	return sim.voltage_between(l[index].key(pin), l[index].key(ref)) if index < l.size() else 0.0


func param(kind: String, pname: String, index := 0) -> float:
	var l := _parts(kind)
	return l[index].num(pname) if index < l.size() else 0.0


func psu_volts() -> float:
	for c in g.of_model("bench_psu"):
		if c.model.get_control("output"):
			return c.model.volts
	return 0.0


func psu_ma() -> float:
	var s := 0.0
	for c in g.of_model("bench_psu"):
		s += float(c.model.amps) * 1000.0
	return s


func faults() -> int:
	return sim.worst_severity()


func has_fault(code: String) -> bool:
	return sim.has_fault(code)


func failed() -> int:
	var n := 0
	for c: ComponentInstance in g.components.values():
		if c.is_failed():
			n += 1
	return n


func destroyed() -> int:
	return failures


## Both parts share an electrical node.
func connected(kind_a: String, pin_a: String, kind_b: String, pin_b: String) -> bool:
	for a in _parts(kind_a):
		for b in _parts(kind_b):
			if a.def.has_pin(pin_a) and b.def.has_pin(pin_b) and g.same_net(a.key(pin_a), b.key(pin_b)):
				return true
	return false


# --- instruments ------------------------------------------------------------------------

func meter(mode: String) -> float:
	for m in g.of_model("multimeter"):
		var mm := m.model as InstrumentModels.MultimeterModel
		if mm.mode() == mode and mm.valid and mm.text != "" and mm.text != "OL":
			return mm.value
	return NAN


func meter_in(mode: String, lo: float, hi: float) -> bool:
	var v := absf(meter(mode))
	return not is_nan(v) and v >= lo and v <= hi


## The probes touch both terminals of a part of the given kind.
func meter_on(kind: String) -> bool:
	for m in g.of_model("multimeter"):
		var r := g.probe_target(m.key("RED"))
		var c := g.probe_target(m.key("COM"))
		if r == "" or c == "":
			continue
		for p in _parts(kind):
			for i in p.def.pins.size():
				for j in p.def.pins.size():
					if i != j and g.same_net(r, p.key(p.def.pins[i].n)) and g.same_net(c, p.key(p.def.pins[j].n)):
						return true
	return false


func meter_shows(text: String) -> bool:
	for m in g.of_model("multimeter"):
		if (m.model as InstrumentModels.MultimeterModel).text == text and (m.model as InstrumentModels.MultimeterModel).valid:
			return true
	return false


func scope_vpp(channel: int) -> float:
	for o in g.of_model("oscilloscope"):
		return float(o.model.stats[channel - 1].get("vpp", 0.0))
	return 0.0


func scope_freq(channel: int) -> float:
	for o in g.of_model("oscilloscope"):
		return float(o.model.stats[channel - 1].get("freq", 0.0))
	return 0.0


func answer(id: String) -> float:
	return float(answers.get(id, NAN))


func answer_near(id: String, value: float, tol: float) -> bool:
	return answers.has(id) and absf(float(answers[id]) - value) <= tol


# --- boards -------------------------------------------------------------------------------

func _board(kind: String) -> McuModel:
	for c in _parts(kind):
		return c.model
	return null


func program_running(kind := "mcu") -> bool:
	var m := _board(kind)
	return m != null and m.powered and m.program != null and m.vm.state != McuVm.State.FAULT


func program_is_python(kind := "mcu") -> bool:
	var m := _board(kind)
	return m != null and String(m.inst.state.get("file", "")).ends_with(".py")


## Level changes per second written by the program to a pin (2 per blink period).
func toggle_rate(pin: int, kind := "mcu") -> float:
	var m := _board(kind)
	if m == null:
		return 0.0
	var k := "%s:%d" % [m.inst.id, pin]
	var r: Dictionary = _rate.get_or_add(k, {"t": time, "n": m.toggles(pin), "rate": 0.0})
	if m.toggles(pin) < r.n:
		r.n = m.toggles(pin)
		r.t = time
	if time - r.t >= 4.0:
		r.rate = (m.toggles(pin) - r.n) / (time - r.t)
		r.n = m.toggles(pin)
		r.t = time
	return r.rate


func pin_high(pin: int, kind := "mcu") -> bool:
	var m := _board(kind)
	return m != null and m.output_level(pin)


func serial_has(text: String, kind := "mcu") -> bool:
	var m := _board(kind)
	return m != null and m.serial_text.contains(text)


func serial_lines(kind := "mcu") -> int:
	var m := _board(kind)
	return m.serial_text.count("\n") if m else 0


func servo_angle() -> float:
	for s in g.of_model("servo"):
		return s.model.angle
	return -1.0


func display_text() -> String:
	for d in g.of_model("text_display"):
		return String(d.model.visual().get("text", ""))
	return ""


func buzzing() -> bool:
	for b in g.of_model("buzzer"):
		if b.model.freq > 20.0:
			return true
	return false


func is_on(kind: String) -> bool:
	for c in _parts(kind):
		if c.model.visual().get("on", false):
			return true
	return false


func count_on(kind: String) -> int:
	var n := 0
	for c in _parts(kind):
		if c.model.visual().get("on", false):
			n += 1
	return n


func estop_latched() -> bool:
	return control("estop", "latched")


## Number of closed (position 1) wall switches.
func switches_on() -> int:
	var n := 0
	for c in g.of_type("wall_switch_2way"):
		if c.model.get_control("on"):
			n += 1
	return n


## Wires joining the changeover contacts of two two-way switches.
func travellers() -> int:
	var l := g.of_type("wall_switch_2way")
	var n := 0
	if l.size() >= 2:
		for a: String in ["L1", "L2"]:
			for b: String in ["L1", "L2"]:
				if g.same_net(l[0].key(a), l[1].key(b)):
					n += 1
	return n


## The coil of each of two contactors is fed through contact 21-22 of the other.
func interlocked() -> bool:
	var l := g.of_type("contactor")
	if l.size() < 2:
		return false
	for k in 2:
		var coil := l[k]
		var other := l[1 - k]
		var ok := false
		for a: String in ["A1", "A2"]:
			for c: String in ["21", "22"]:
				ok = ok or g.same_net(coil.key(a), other.key(c))
		if not ok:
			return false
	return true


func pressed(kind: String) -> bool:
	for c in _parts(kind):
		if c.model.visual().get("pressed", false):
			return true
	return false


func control(kind: String, cname: String) -> bool:
	for c in _parts(kind):
		if c.model.get_control(cname):
			return true
	return false


func rpm(kind: String) -> float:
	var m := 0.0
	for c in _parts(kind):
		m = maxf(m, absf(float(c.model.visual().get("rpm", 0.0))))
	return m


## Direction of rotation of the first three-phase motor: 1, -1 or 0.
func motor_dir() -> int:
	for c in g.of_model("motor3"):
		return signi(int(c.model.omega))
	return 0


## A dashboard widget listens to a matching topic and has received data.
func dashboard_shows(filter: String) -> bool:
	for w: Dictionary in Game.dashboard.widgets:
		if NetworkSim.topic_matches(filter, w.topic) or w.topic == filter:
			var d := Game.dashboard.latest(w.topic)
			if not d.is_empty() and str(d.get("payload", "")) != "":
				return true
	return false


func solder_good() -> int:
	return Game.solder.good_joints()


func solder_temp() -> float:
	return Game.solder.set_temp


func solder_damage() -> float:
	var m := 0.0
	for j: SolderBench.Joint in Game.solder.joints.values():
		m = maxf(m, j.damage)
	return m


func solder_led_ma() -> float:
	return Game.solder.led_ma()


func env(key: String) -> float:
	return sim.env.get_value(key)


func card_present() -> bool:
	return String(sim.env.values.get("rfid_card", "")) != ""


func plc_running() -> bool:
	for p in g.of_model("plc"):
		if p.model.visual().get("run", false):
			return true
	return false


## Any counter of the PLC has reached n.
func plc_count(n: int) -> bool:
	for p in g.of_model("plc"):
		for c: Dictionary in p.model.program.counters.values():
			if int(c.acc) >= n:
				return true
	return false


func plc_out(n: int) -> bool:
	for p in g.of_model("plc"):
		return bool(p.model.out_state.get("Q%d" % n, false))
	return false


# --- network ---------------------------------------------------------------------------------

func board_online() -> bool:
	var m := _board("esp32")
	return m != null and m.net_dev != null and m.net_dev.is_online()


func boards_online() -> int:
	var n := 0
	for c in g.of_type("esp32"):
		if c.model.net_dev and c.model.net_dev.is_online():
			n += 1
	return n


## A dashboard widget for this topic has an upper or lower limit.
func dashboard_limit(filter: String) -> bool:
	for w: Dictionary in Game.dashboard.widgets:
		if w.topic == filter and (w.above != null or w.below != null):
			return true
	return false


func _matches(filter: String, secs: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in messages:
		if time - e.t <= secs and NetworkSim.topic_matches(filter, e.topic):
			out.append(e)
	return out


func published(filter: String, secs := 30.0) -> int:
	return _matches(filter, secs).size()


func payload(filter: String) -> float:
	var l := _matches(filter, 1e9)
	return float(l[-1].payload) if not l.is_empty() and String(l[-1].payload).is_valid_float() else NAN


func payload_text(filter: String) -> String:
	var l := _matches(filter, 1e9)
	return l[-1].payload if not l.is_empty() else ""


## Messages sent by the player from the IoT Dashboard.
func commands(filter: String, secs := 60.0) -> int:
	var n := 0
	for e in _matches(filter, secs):
		if e.from == "electro-dashboard":
			n += 1
	return n
