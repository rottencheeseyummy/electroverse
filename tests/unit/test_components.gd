extends TestCase
## Component models, breadboard topology, damage and instruments.


func test_library_loads_and_every_part_builds() -> void:
	check(ComponentLibrary.all().size() >= 80, "library size %d" % ComponentLibrary.all().size())
	for id: String in ComponentLibrary.order():
		var d := ComponentLibrary.get_def(id)
		if id == "breadboard":
			continue
		var s := sim_new()
		var c := s.graph.add_component(id, "X1")
		check(c != null and c.model != null, "%s has a model" % id)
		if c == null or c.model == null:
			continue
		# wire every pin to its own terminal so that all pins are built
		s.graph.add_component("resistor", "RT")
		for p in d.pin_names():
			s.graph.connect_terminals("X1." + p, "RT.1") if p == d.pin_names()[0] else null
		run_for(s, 0.05)
		c.model.visual()
		for r in c.model.readouts():
			check(r is Array and r.size() == 2, "%s readouts" % id)


func test_breadboard_strips_and_rails() -> void:
	var s := sim_new()
	s.graph.add_component("breadboard", "BB1")
	check(s.graph.same_net("BB1.a10", "BB1.e10"), "a-e common")
	check(not s.graph.same_net("BB1.e10", "BB1.f10"), "centre channel separates")
	check(not s.graph.same_net("BB1.a10", "BB1.a11"), "columns separate")
	check(s.graph.same_net("BB1.tp1", "BB1.tp50"), "rail continuous")
	check(not s.graph.same_net("BB1.tp1", "BB1.tn1"), "rails separate")
	check(not s.graph.same_net("BB1.tp1", "BB1.bp1"), "top and bottom rails separate")
	check(not s.graph.terminal_exists("BB1.k3"), "invalid row")
	check(not s.graph.terminal_exists("BB1.a64"), "invalid column")


## Every breadboard part must fit into the holes with its pins on separate
## strips (parts with internally joined pins excepted).
func test_every_breadboard_part_fits() -> void:
	for id in ComponentLibrary.order():
		var d := ComponentLibrary.get_def(id)
		if d.mount != "breadboard":
			continue
		var g := CircuitGraph.new()
		g.add_component("breadboard", "BB1")
		g.add_component(id, "X1")
		var why := ""
		for h: String in ["e10", "c10", "g10"]:
			why = g.plug("X1", "BB1", h, 0)
			if why == "":
				break
		equal(why, "", id + " can be plugged in")
		var strips := {}
		var n := 0
		for c in g.connections:
			if c.kind == "lead":
				strips[Breadboard.strip_of(CircuitGraph.key_pin(c.b))] = true
				n += 1
		equal(n, d.footprint.size(), id + ": all legs in holes")
		equal(strips.size(), n, id + ": every leg on its own strip")


## Selector positions offered in the interface must be understood by the model.
func test_selector_options_round_trip() -> void:
	for id in ComponentLibrary.order():
		var d := ComponentLibrary.get_def(id)
		for c: Dictionary in d.controls:
			if c.type != "select" or c.name == "pos":
				continue
			var g := CircuitGraph.new()
			var s := CircuitSimulation.new(g)
			var i := g.add_component(id, "X1")
			s.ensure_solved()
			for o: String in c.options:
				i.model.set_control(c.name, o)
				equal(str(i.model.get_control(c.name)), o, "%s.%s" % [id, c.name])


func test_plug_rules() -> void:
	var s := sim_new()
	s.graph.add_component("breadboard", "BB1")
	s.graph.add_component("resistor", "R1")
	s.graph.add_component("led", "D1")
	equal(s.graph.plug("R1", "BB1", "a5", 0), "", "plug resistor")
	check(s.graph.same_net("R1.1", "BB1.e5"), "leg 1 in column 5")
	check(s.graph.same_net("R1.2", "BB1.b9"), "leg 2 in column 9")
	check(s.graph.plug("D1", "BB1", "a9", 0) != "", "occupied hole is refused")
	equal(s.graph.plug("D1", "BB1", "b9", 0), "", "next row works")
	check(s.graph.same_net("R1.2", "D1.A"), "resistor to LED through the strip")
	s.graph.unplug("R1")
	check(not s.graph.same_net("R1.2", "D1.A"), "unplug separates")
	check(s.graph.hole_free("BB1", "a5"), "hole released")


func test_visually_touching_wire_is_not_connected() -> void:
	var s := sim_new()
	wire_up(s, {"R1": ["resistor"], "R2": ["resistor"]}, [])
	check(s.graph.why_not_connect("R1.1", "R1.9") != "", "unknown terminal refused")
	check(s.graph.why_not_connect("R1.1", "R1.1") != "", "same terminal refused")
	s.graph.connect_terminals("R1.1", "R2.1")
	check(s.graph.why_not_connect("R1.1", "R2.1") != "", "duplicate refused")


func _led_circuit(ohms: float, volts := 5.0) -> CircuitSimulation:
	var s := sim_new()
	wire_up(s, {"PS1": ["bench_psu"], "R1": ["resistor", {"ohms": ohms, "tolerance": 0}], "D1": ["led"]}, [["PS1.+", "R1.1"], ["R1.2", "D1.A"], ["D1.K", "PS1.-"]])
	s.graph.get_component("PS1").model.set_control("volts", volts)
	s.graph.get_component("PS1").model.set_control("limit", 3.0)
	s.graph.get_component("PS1").model.set_control("output", true)
	return s


func test_led_brightness_follows_current() -> void:
	var a := _led_circuit(330.0)
	run_for(a, 0.2)
	var b := _led_circuit(3300.0)
	run_for(b, 0.2)
	var va: float = a.graph.get_component("D1").model.visual().brightness
	var vb: float = b.graph.get_component("D1").model.visual().brightness
	check(va > vb and vb > 0.0, "brighter with more current (%.3f > %.3f)" % [va, vb])


func test_led_burns_without_resistor() -> void:
	var s := _led_circuit(1.0)
	run_for(s, 4.0)
	check(s.graph.get_component("D1").is_failed(), "LED destroyed by excessive current")
	check(s.graph.get_component("D1").health_msg != "", "reason explained")
	run_for(s, 0.2)
	near(s.graph.get_component("D1").model.visual().brightness, 0.0, 0.0, "dark after failure")


func test_resistor_overheats_gradually() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 12.0}], "R1": ["resistor", {"ohms": 47, "tolerance": 0, "power": 0.25}]}, [["V1.+", "R1.1"], ["R1.2", "V1.-"]])
	run_for(s, 0.5)
	check(not s.graph.get_component("R1").is_failed(), "not immediately")
	run_for(s, 60.0, 0.05)
	check(s.graph.get_component("R1").is_failed(), "3 W in a 0.25 W resistor fails eventually")


func test_fuse_survives_nominal_current() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource"], "F1": ["fuse", {"amps": 0.5}], "R1": ["resistor", {"ohms": 12, "tolerance": 0, "power": 5}]}, [["V1.+", "F1.1"], ["F1.2", "R1.1"], ["R1.2", "V1.-"]])
	run_for(s, 20.0, 0.05)
	check(not s.graph.get_component("F1").is_failed(), "0.42 A through a 0.5 A fuse")


func test_relay_switching() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource"], "K1": ["relay"], "R1": ["resistor", {"ohms": 100, "tolerance": 0}], "SW1": ["toggle_switch"]},
		[["V1.+", "SW1.C"], ["SW1.2", "K1.COIL+"], ["K1.COIL-", "V1.-"], ["V1.+", "K1.COM"], ["K1.NO", "R1.1"], ["R1.2", "V1.-"]])
	var clicks := [0]
	s.event.connect(func(id: String, what: String) -> void: if id == "K1" and what == "relay": clicks[0] += 1)
	run_for(s, 0.2)
	near(s.graph.get_component("R1").model.el.i, 0.0, 1e-6, "contact open")
	equal(clicks[0], 0, "no click without switching")
	s.graph.get_component("SW1").model.set_control("on", true)
	run_for(s, 0.2)
	near(s.graph.get_component("R1").model.el.i, 0.05, 0.001, "contact closed")
	equal(clicks[0], 1, "one click")


func test_motor_speed_and_stall() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 6.0}], "M1": ["dc_motor"]}, [["V1.+", "M1.+"], ["M1.-", "V1.-"]])
	run_for(s, 3.0)
	var v: Dictionary = s.graph.get_component("M1").model.visual()
	var amps_run: float = absf(s.graph.get_component("M1").model.el.i) if "el" in s.graph.get_component("M1").model else 0.0
	check(absf(v.get("rpm", 0.0)) > 1000.0, "motor turns (%s)" % v)
	s.graph.get_component("M1").model.set_control("jam", true)
	run_for(s, 0.5)
	var amps_stall := absf(-s.graph.get_component("V1").model.el.i)
	near(amps_stall, 6.0 / 4.0, 0.1, "stall current U/R")
	check(amps_stall > amps_run, "stall draws more than running")


func test_multimeter_modes() -> void:
	var s := _led_circuit(330.0)
	s.graph.add_component("multimeter", "M1")
	var m: ComponentModel = s.graph.get_component("M1").model
	m.set_control("mode", "V DC")
	s.graph.touch_probe("M1.RED", "D1.A")
	s.graph.touch_probe("M1.COM", "D1.K")
	run_for(s, 0.8)
	var vf := s.voltage_between("D1.A", "D1.K")
	near(float(m.visual().get("text", "0")), vf, 0.02, "voltage reading")
	s.graph.touch_probe("M1.RED", "D1.K")
	s.graph.touch_probe("M1.COM", "D1.A")
	run_for(s, 0.8)
	near(float(m.visual().get("text", "0")), -vf, 0.02, "reversed probes give a negative reading")
	s.graph.lift_probe("M1.RED")
	run_for(s, 0.8)
	near(float(m.visual().get("text", "0")), 0.0, 0.02, "lifted probe reads nothing")


func test_multimeter_ohm_and_continuity() -> void:
	var s := sim_new()
	wire_up(s, {"R1": ["resistor", {"ohms": 4700, "tolerance": 0}], "M1": ["multimeter"]}, [])
	var m: ComponentModel = s.graph.get_component("M1").model
	m.set_control("mode", "OHM")
	s.graph.touch_probe("M1.RED", "R1.1")
	s.graph.touch_probe("M1.COM", "R1.2")
	run_for(s, 0.8)
	near(float(m.visual().get("text", "0")), 4.7, 0.03, "resistance in kΩ")
	m.set_control("mode", "CONT")
	run_for(s, 0.5)
	check(not m.visual().get("beep", false), "4.7k does not beep")
	s.graph.touch_probe("M1.COM", "R1.1")
	run_for(s, 0.5)
	check(m.visual().get("beep", false), "same node beeps")
	s.graph.lift_probe("M1.COM")
	m.set_control("mode", "OHM")
	run_for(s, 0.8)
	check(String(m.visual().get("text", "")).contains("OL") or String(m.visual().get("text", "")).contains("L"), "open leads show OL (%s)" % m.visual())


func test_multimeter_current_in_series() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource"], "R1": ["resistor", {"ohms": 1000, "tolerance": 0}], "M1": ["multimeter"]}, [["R1.2", "V1.-"]])
	var m: ComponentModel = s.graph.get_component("M1").model
	m.set_control("mode", "mA DC")
	s.graph.touch_probe("M1.RED", "V1.+")
	s.graph.touch_probe("M1.COM", "R1.1")
	run_for(s, 0.8)
	near(float(m.visual().get("text", "0")), 5.0, 0.05, "5 mA in series (%s)" % m.visual())


func test_save_roundtrip_keeps_results() -> void:
	var s := _led_circuit(470.0)
	s.graph.add_component("breadboard", "BB1")
	s.graph.add_component("resistor", "R2")
	s.graph.plug("R2", "BB1", "c20", 0)
	run_for(s, 0.2)
	var before := s.voltage_between("D1.A", "D1.K")
	var data: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var t := sim_new()
	var problems := t.from_dict(data)
	equal(problems.size(), 0, "no problems %s" % problems)
	run_for(t, 0.2)
	near(t.voltage_between("D1.A", "D1.K"), before, 1e-6, "same voltage after load")
	check(t.graph.same_net("R2.1", "BB1.a20"), "breadboard placement restored")


func test_sensor_curves() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource"], "U1": ["lm35"], "R1": ["resistor", {"ohms": 1e6, "tolerance": 0}], "R2": ["resistor", {"ohms": 10000, "tolerance": 0}], "RL1": ["ldr"]},
		[["V1.+", "U1.VCC"], ["U1.GND", "V1.-"], ["U1.AO", "R1.1"], ["R1.2", "V1.-"], ["V1.+", "RL1.1"], ["RL1.2", "R2.1"], ["R2.2", "V1.-"]])
	s.env.set_value("temperature", 30.0)
	run_for(s, 30.0, 0.05)
	near(s.voltage_between("U1.AO", "V1.-"), 0.30, 0.012, "LM35 10 mV/K")
	s.env.set_value("light", 10.0)
	run_for(s, 1.0)
	var dark := s.voltage_between("RL1.2", "V1.-")
	s.env.set_value("light", 800.0)
	run_for(s, 1.0)
	check(s.voltage_between("RL1.2", "V1.-") > dark + 1.0, "LDR divider rises with light")
