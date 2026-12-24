extends TestCase
## Contactors, overload, breakers, E-stop, PLC and ladder logic.


func test_ladder_start_stop() -> void:
	var p := LadderProgram.example_start_stop()
	equal(p.validate().size(), 0, "example is valid %s" % [p.validate()])
	var rest := {"I0": false, "I1": true, "I2": true}
	check(not p.scan(rest, 0.01).Q0, "idle")
	check(p.scan({"I0": true, "I1": true, "I2": true}, 0.01).Q0, "start")
	check(p.scan(rest, 0.01).Q0, "sealed in")
	check(not p.scan({"I0": false, "I1": false, "I2": true}, 0.01).Q0, "stop")
	check(not p.scan(rest, 0.01).Q0, "stays off")
	p.scan({"I0": true, "I1": true, "I2": true}, 0.01)
	check(not p.scan({"I0": true, "I1": true, "I2": false}, 0.01).Q0, "E-stop wins over START")


func test_ladder_timer_counter_set_reset() -> void:
	var p := LadderProgram.new()
	var r := p.add_rung()
	LadderProgram.put(r, 0, 0, "NO", "I0")
	for c in range(1, 7):
		LadderProgram.put(r, 0, c, "WIRE")
	LadderProgram.put(r, 0, 7, "TON", "T0", 0.5)
	var r2 := p.add_rung()
	LadderProgram.put(r2, 0, 0, "NO", "T0")
	for c in range(1, 7):
		LadderProgram.put(r2, 0, c, "WIRE")
	LadderProgram.put(r2, 0, 7, "COIL", "Q0")
	var r3 := p.add_rung()
	LadderProgram.put(r3, 0, 0, "NO", "I1")
	for c in range(1, 7):
		LadderProgram.put(r3, 0, c, "WIRE")
	LadderProgram.put(r3, 0, 7, "CTU", "C0", 3)
	var r4 := p.add_rung()
	LadderProgram.put(r4, 0, 0, "NO", "C0")
	for c in range(1, 7):
		LadderProgram.put(r4, 0, c, "WIRE")
	LadderProgram.put(r4, 0, 7, "SET", "Q1")
	equal(p.validate().size(), 0, "valid %s" % [p.validate()])
	for k in 40:
		p.scan({"I0": true}, 0.01)
	check(not p.scan({"I0": true}, 0.01).Q0, "0.41 s: timer not done")
	for k in 12:
		p.scan({"I0": true}, 0.01)
	check(p.scan({"I0": true}, 0.01).Q0, "timer done after 0.5 s")
	check(not p.scan({"I0": false}, 0.01).get("Q0", false) or not p.scan({"I0": false}, 0.01).Q0, "TON resets")
	for k in 2:
		p.scan({"I1": true}, 0.01)
		p.scan({"I1": false}, 0.01)
	check(not p.scan({}, 0.01).Q1, "two counts")
	p.scan({"I1": true}, 0.01)
	check(p.scan({"I1": false}, 0.01).Q1, "third count sets Q1")


func test_ladder_safety_and_validation() -> void:
	var p := LadderProgram.new()
	var r := p.add_rung()
	LadderProgram.put(r, 0, 0, "NC", "I5")
	for c in range(1, 7):
		LadderProgram.put(r, 0, c, "WIRE")
	LadderProgram.put(r, 0, 7, "COIL", "Q3")
	p.safety_input = "I2"
	check(not p.scan({"I2": false}, 0.01).Q3, "safety input forces outputs off")
	check(p.scan({"I2": true}, 0.01).Q3, "released")
	LadderProgram.put(r, 0, 0, "NO", "I9")
	check(not p.validate().is_empty(), "invalid address reported")
	var q := LadderProgram.from_dict(JSON.parse_string(JSON.stringify(LadderProgram.example_start_stop().to_dict())))
	check(q.scan({"I0": true, "I1": true, "I2": true}, 0.01).Q0, "survives save and load")


## Mains -> Q1 -> K1 -> F1 -> M1 plus a hard-wired 24 V start/stop circuit.
func starter() -> CircuitSimulation:
	var s := sim_new()
	wire_up(s, {"X1": ["supply_3ph"], "Q1": ["mcb3"], "K1": ["contactor"], "F1": ["overload_relay"], "M1": ["motor3"], "G1": ["psu24"], "Q2": ["mcb1", {"amps": 4}],
		"S1": ["pb_start"], "S2": ["pb_stop"], "S3": ["estop"], "H1": ["pilot_lamp"]},
		[["X1.L1", "Q1.1"], ["X1.L2", "Q1.3"], ["X1.L3", "Q1.5"], ["Q1.2", "K1.1"], ["Q1.4", "K1.3"], ["Q1.6", "K1.5"], ["K1.2", "F1.1"], ["K1.4", "F1.3"], ["K1.6", "F1.5"],
		["F1.2", "M1.U"], ["F1.4", "M1.V"], ["F1.6", "M1.W"], ["X1.PE", "M1.PE"],
		["X1.L1", "Q2.1"], ["Q2.2", "G1.L"], ["X1.N", "G1.N"],
		["G1.+V", "S3.11"], ["S3.12", "F1.95"], ["F1.96", "S2.11"], ["S2.12", "S1.13"], ["S1.14", "K1.A1"], ["K1.A2", "G1.-V"],
		["K1.13", "S1.13"], ["K1.14", "S1.14"], ["H1.X1", "K1.A1"], ["H1.X2", "K1.A2"]])
	for id in ["Q1", "Q2"]:
		s.graph.get_component(id).model.set_control("on", true)
	s.graph.get_component("X1").model.set_control("power", true)
	run_for(s, 0.5)
	return s


func _press(s: CircuitSimulation, id: String) -> void:
	s.graph.get_component(id).model.set_control("press", true)
	run_for(s, 0.2)
	s.graph.get_component(id).model.set_control("press", false)
	run_for(s, 0.2)


func _rpm(s: CircuitSimulation) -> float:
	return absf(float(s.graph.get_component("M1").model.visual().get("rpm", 0.0)))


func test_motor_starter() -> void:
	var s := starter()
	near(s.voltage_between("G1.+V", "G1.-V"), 24.0, 0.3, "24 V control supply")
	near(_rpm(s), 0.0, 1.0, "motor at rest")
	_press(s, "S1")
	run_for(s, 4.0)
	near(_rpm(s), 1430.0, 40.0, "rated speed, contactor latched")
	near(s.ac_between("M1.U", "M1.V"), 398.0, 5.0, "line voltage at the motor")
	check(float(s.graph.get_component("H1").model.visual().get("brightness", 0.0)) > 0.1, "lamp on")
	_press(s, "S2")
	run_for(s, 12.0)
	check(_rpm(s) < 20.0, "stopped (%.0f rpm)" % _rpm(s))


func test_estop_has_priority() -> void:
	var s := starter()
	_press(s, "S1")
	run_for(s, 3.0)
	s.graph.get_component("S3").model.set_control("latched", true)
	s.graph.get_component("S1").model.set_control("press", true)
	run_for(s, 0.3)
	near(s.ac_between("M1.U", "M1.V"), 0.0, 1.0, "E-stop removes power even with START held")
	s.graph.get_component("S1").model.set_control("press", false)
	s.graph.get_component("S3").model.set_control("latched", false)
	run_for(s, 0.5)
	near(s.ac_between("M1.U", "M1.V"), 0.0, 1.0, "no automatic restart after reset")


func test_overload_trips_on_blocked_rotor() -> void:
	var s := starter()
	s.graph.get_component("M1").model.set_control("jam", true)
	_press(s, "S1")
	run_for(s, 25.0, 1.0 / 30.0)
	near(s.ac_between("M1.U", "M1.V"), 0.0, 1.0, "overload opened the control circuit")
	check(s.voltage_between("F1.96", "G1.-V") < 1.0, "95-96 open")


func test_breaker_trips_on_short() -> void:
	var s := sim_new()
	wire_up(s, {"X1": ["supply_1ph"], "Q1": ["mcb1", {"amps": 10}]}, [["X1.L", "Q1.1"], ["Q1.2", "X1.N"]])
	s.graph.get_component("Q1").model.set_control("on", true)
	s.graph.get_component("X1").model.set_control("power", true)
	run_for(s, 1.0)
	check(not s.graph.get_component("Q1").model.get_control("on"), "breaker tripped")


func test_plc_motor_control() -> void:
	var s := sim_new()
	wire_up(s, {"X1": ["supply_3ph"], "G1": ["psu24"], "A1": ["plc"], "S1": ["pb_start"], "S2": ["pb_stop"], "S3": ["estop"], "K1": ["contactor"], "M1": ["motor3"]},
		[["X1.L1", "G1.L"], ["X1.N", "G1.N"], ["G1.+V", "A1.24V"], ["G1.-V", "A1.0V"], ["G1.-V", "A1.1M"],
		["G1.+V", "S1.13"], ["S1.14", "A1.I0"], ["G1.+V", "S2.11"], ["S2.12", "A1.I1"], ["G1.+V", "S3.11"], ["S3.12", "A1.I2"],
		["G1.+V", "S3.21"], ["S3.22", "A1.1L"], ["A1.Q0", "K1.A1"], ["K1.A2", "G1.-V"],
		["X1.L1", "K1.1"], ["X1.L2", "K1.3"], ["X1.L3", "K1.5"], ["K1.2", "M1.U"], ["K1.4", "M1.V"], ["K1.6", "M1.W"]])
	s.graph.get_component("X1").model.set_control("power", true)
	var plc: PlcModel = s.graph.get_component("A1").model
	equal(plc.load_program(LadderProgram.example_start_stop()).size(), 0, "program accepted")
	plc.set_control("run", true)
	run_for(s, 1.0)
	check(plc.in_state.get("I1", false) and plc.in_state.get("I2", false), "NC contacts read as 1 (%s)" % plc.in_state)
	_press(s, "S1")
	run_for(s, 3.0)
	near(_rpm(s), 1430.0, 40.0, "motor runs from the PLC")
	_press(s, "S2")
	run_for(s, 0.3)
	near(s.ac_between("M1.U", "M1.V"), 0.0, 1.0, "PLC stop")
	_press(s, "S1")
	run_for(s, 0.5)
	s.graph.get_component("S3").model.set_control("latched", true)
	run_for(s, 0.2)
	near(s.ac_between("M1.U", "M1.V"), 0.0, 1.0, "hard-wired E-stop cuts 1L")
	plc.set_control("run", false)
	run_for(s, 0.2)
	check(not plc.out_state.get("Q0", false), "STOP mode clears outputs")
