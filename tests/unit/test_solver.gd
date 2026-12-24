extends TestCase
## Mathematical checks of the circuit solver against hand calculations.


func _exact(ohms: float) -> Dictionary:
	return {"ohms": ohms, "tolerance": 0, "power": 1000.0}


func test_ohms_law_5v_1k() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource"], "R1": ["resistor", _exact(1000)]}, [["V1.+", "R1.1"], ["R1.2", "V1.-"]])
	equal(s.solve_dc(), MnaSolver.Status.OK, "status")
	var el: CircuitElement = s.graph.get_component("R1").model.el
	near(el.i, 0.005, 1e-9, "current 5 mA")
	near(el.v, 5.0, 1e-9, "drop 5 V")
	near(el.p, 0.025, 1e-9, "power 25 mW")


func test_series_and_divider() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 12.0}], "R1": ["resistor", _exact(1000)], "R2": ["resistor", _exact(2000)], "R3": ["resistor", _exact(3000)]},
		[["V1.+", "R1.1"], ["R1.2", "R2.1"], ["R2.2", "R3.1"], ["R3.2", "V1.-"]])
	s.solve_dc()
	near(s.graph.get_component("R2").model.el.i, 0.002, 1e-9, "series current")
	near(s.voltage_between("R1.2", "V1.-"), 10.0, 1e-6, "divider node 1")
	near(s.voltage_between("R2.2", "V1.-"), 6.0, 1e-6, "divider node 2")


func test_parallel_and_mixed() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 10.0}], "R1": ["resistor", _exact(100)], "R2": ["resistor", _exact(300)], "R3": ["resistor", _exact(600)]},
		[["V1.+", "R1.1"], ["R1.2", "R2.1"], ["R1.2", "R3.1"], ["R2.2", "V1.-"], ["R3.2", "V1.-"]])
	s.solve_dc()
	# 300 || 600 = 200, total 300 ohm
	near(s.graph.get_component("R1").model.el.i, 10.0 / 300.0, 1e-9, "total current")
	near(s.graph.get_component("R2").model.el.i, 10.0 / 300.0 * 2.0 / 3.0, 1e-9, "branch 1")
	near(s.graph.get_component("R3").model.el.i, 10.0 / 300.0 / 3.0, 1e-9, "branch 2")


func test_wheatstone_bridge() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 10.0}], "R1": ["resistor", _exact(100)], "R2": ["resistor", _exact(200)], "R3": ["resistor", _exact(300)], "R4": ["resistor", _exact(400)], "R5": ["resistor", _exact(500)]},
		[["V1.+", "R1.1"], ["V1.+", "R3.1"], ["R1.2", "R2.1"], ["R3.2", "R4.1"], ["R2.2", "V1.-"], ["R4.2", "V1.-"], ["R5.1", "R1.2"], ["R5.2", "R3.2"]])
	s.solve_dc()
	# nodal analysis: Va(1/100+1/200+1/500) - Vb/500 = 0.1 ; Vb(1/300+1/400+1/500) - Va/500 = 10/300
	var a11 := 0.01 + 0.005 + 0.002
	var a22 := 1.0 / 300.0 + 0.0025 + 0.002
	var det := a11 * a22 - 0.002 * 0.002
	var va := (0.1 * a22 + 0.002 * 10.0 / 300.0) / det
	var vb := (a11 * 10.0 / 300.0 + 0.002 * 0.1) / det
	near(s.graph.get_component("R5").model.el.i, (va - vb) / 500.0, 1e-9, "bridge current")


func test_current_source_and_superposition() -> void:
	var s := sim_new()
	wire_up(s, {"I1": ["ideal_isource", {"amps": 0.01}], "R1": ["resistor", _exact(470)]}, [["I1.+", "R1.1"], ["R1.2", "I1.-"]])
	s.solve_dc()
	near(s.graph.get_component("R1").model.el.v, 4.7, 1e-8, "I x R")


func test_open_circuit() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource"], "R1": ["resistor", _exact(1000)]}, [["V1.+", "R1.1"]])
	equal(s.solve_dc(), MnaSolver.Status.OK, "solvable")
	near(s.graph.get_component("R1").model.el.i, 0.0, 1e-9, "no current")
	near(s.voltage_between("R1.2", "V1.-"), 5.0, 1e-5, "open end floats to the source potential")
	check(s.diagnose().any(func(d): return d.code == "open_pin" and d.id == "R1"), "open terminal reported")


func test_switch_opens_circuit() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource"], "S1": ["toggle_switch"], "R1": ["resistor", _exact(100)]}, [["V1.+", "S1.C"], ["S1.2", "R1.1"], ["R1.2", "V1.-"]])
	s.solve_dc()
	near(s.graph.get_component("R1").model.el.i, 0.0, 1e-9, "open")
	s.graph.get_component("S1").model.set_control("on", true)
	s.solve_dc()
	near(s.graph.get_component("R1").model.el.i, 0.05, 1e-4, "closed")


func test_short_circuit_detection() -> void:
	var s := sim_new()
	wire_up(s, {"PS1": ["bench_psu"]}, [["PS1.+", "PS1.-"]])
	s.graph.get_component("PS1").model.set_control("limit", 1.0)
	s.graph.get_component("PS1").model.set_control("output", true)
	run_for(s, 0.2)
	check(s.has_fault("short", "PS1"), "short circuit reported")
	near(s.graph.get_component("PS1").model.amps, 1.0, 0.01, "current limited to 1 A")
	var b := sim_new()
	wire_up(b, {"BT1": ["battery"], "F1": ["fuse", {"amps": 0.5}]}, [["BT1.+", "F1.1"], ["F1.2", "BT1.-"]])
	run_for(b, 0.5)
	check(b.graph.get_component("F1").is_failed(), "fuse blows on a battery short")
	near(b.graph.get_component("BT1").model.el.i, 0.0, 1e-6, "no current after the fuse has blown")


func test_invalid_topology_singular() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 5.0}], "V2": ["ideal_vsource", {"volts": 9.0}]}, [["V1.+", "V2.+"], ["V1.-", "V2.-"]])
	equal(s.solve_dc(), MnaSolver.Status.SINGULAR, "contradicting ideal sources are singular")
	run_for(s, 0.05)
	check(s.has_fault("singular"), "user readable fault")


func test_empty_and_floating() -> void:
	var s := sim_new()
	equal(s.solve_dc(), MnaSolver.Status.EMPTY, "empty circuit")
	wire_up(s, {"R1": ["resistor", _exact(100)]}, [])
	equal(s.solve_dc(), MnaSolver.Status.OK, "single floating resistor")
	near(s.graph.get_component("R1").model.el.i, 0.0, 1e-12, "no current")


func test_isolated_islands() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 5.0}], "R1": ["resistor", _exact(100)], "V2": ["ideal_vsource", {"volts": 9.0}], "R2": ["resistor", _exact(900)]},
		[["V1.+", "R1.1"], ["R1.2", "V1.-"], ["V2.+", "R2.1"], ["R2.2", "V2.-"]])
	s.solve_dc()
	equal(s.solver.islands.size(), 2, "two islands")
	near(s.graph.get_component("R1").model.el.i, 0.05, 1e-9, "island 1")
	near(s.graph.get_component("R2").model.el.i, 0.01, 1e-9, "island 2")


func test_diode_polarity_and_newton() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource"], "R1": ["resistor", _exact(1000)], "D1": ["diode"]}, [["V1.+", "R1.1"], ["R1.2", "D1.A"], ["D1.K", "V1.-"]])
	equal(s.solve_dc(), MnaSolver.Status.OK, "converged")
	var d: CircuitElement = s.graph.get_component("D1").model.el
	near(d.v, 0.66, 0.04, "forward voltage")
	near(d.i, (5.0 - d.v - d.i * 0.05) / 1000.0, 1e-8, "KVL satisfied")
	var r := sim_new()
	wire_up(r, {"V1": ["ideal_vsource"], "R1": ["resistor", _exact(1000)], "D1": ["diode"]}, [["V1.+", "R1.1"], ["R1.2", "D1.K"], ["D1.A", "V1.-"]])
	r.solve_dc()
	near(r.graph.get_component("D1").model.el.i, 0.0, 1e-6, "reverse blocks")


func test_led_colors_and_polarity() -> void:
	for c in [["red", 1.9], ["green", 2.2], ["blue", 3.1]]:
		var s := sim_new()
		var ohms: float = (5.0 - c[1]) / 0.02
		wire_up(s, {"V1": ["ideal_vsource"], "R1": ["resistor", _exact(ohms)], "D1": ["led", {"color": c[0]}]}, [["V1.+", "R1.1"], ["R1.2", "D1.A"], ["D1.K", "V1.-"]])
		s.solve_dc()
		near(s.graph.get_component("D1").model.el.i, 0.02, 0.0004, "%s LED at 20 mA" % c[0])
	var r := sim_new()
	wire_up(r, {"V1": ["ideal_vsource"], "R1": ["resistor", _exact(220)], "D1": ["led"]}, [["V1.+", "R1.1"], ["R1.2", "D1.K"], ["D1.A", "V1.-"]])
	run_for(r, 0.2)
	equal(r.graph.get_component("D1").model.visual().brightness, 0.0, "reversed LED stays dark")


func test_zener_regulation() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 12.0}], "R1": ["resistor", _exact(470)], "DZ1": ["zener", {"vz": 5.1}]}, [["V1.+", "R1.1"], ["R1.2", "DZ1.K"], ["DZ1.A", "V1.-"]])
	equal(s.solve_dc(), MnaSolver.Status.OK, "converged")
	near(s.voltage_between("DZ1.K", "DZ1.A"), 5.2, 0.12, "zener voltage")


func test_rc_transient_time_constant() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 10.0}], "R1": ["resistor", _exact(10000)], "C1": ["capacitor_ceramic", {"uf": 10.0}]}, [["V1.+", "R1.1"], ["R1.2", "C1.+"], ["C1.-", "V1.-"]])
	run_for(s, 0.1, 0.0005)       # one time constant
	near(s.voltage_between("C1.+", "C1.-"), 10.0 * (1.0 - exp(-1.0)), 0.05, "63 % after one tau")
	run_for(s, 0.4, 0.001)
	near(s.voltage_between("C1.+", "C1.-"), 10.0 * (1.0 - exp(-5.0)), 0.05, "five tau")


func test_rl_transient() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 1.0}], "R1": ["resistor", _exact(9)], "L1": ["inductor", {"mh": 100.0, "dcr": 1.0}]}, [["V1.+", "R1.1"], ["R1.2", "L1.1"], ["L1.2", "V1.-"]])
	run_for(s, 0.01, 0.00005)     # tau = 10 ms
	near(s.graph.get_component("L1").model.el.i, 0.1 * (1.0 - exp(-1.0)), 0.001, "RL current after one tau")


func test_bjt_saturation_and_active() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource"], "RC": ["resistor", _exact(100)], "RB": ["resistor", _exact(1000)], "Q1": ["npn"]}, [["V1.+", "RC.1"], ["RC.2", "Q1.C"], ["V1.+", "RB.1"], ["RB.2", "Q1.B"], ["Q1.E", "V1.-"]])
	equal(s.solve_dc(), MnaSolver.Status.OK, "converged")
	var q: SemiconductorModels.BjtModel = s.graph.get_component("Q1").model
	equal(q.region(), "Saturation", "saturated with 4 mA base drive")
	near(q.el.i, 0.049, 0.002, "collector current limited by RC")
	var a := sim_new()
	wire_up(a, {"V1": ["ideal_vsource", {"volts": 10.0}], "RC": ["resistor", _exact(1000)], "RB": ["resistor", _exact(930000)], "Q1": ["npn", {"beta": 200}]}, [["V1.+", "RC.1"], ["RC.2", "Q1.C"], ["V1.+", "RB.1"], ["RB.2", "Q1.B"], ["Q1.E", "V1.-"]])
	a.solve_dc()
	var e: CircuitElement = a.graph.get_component("Q1").model.el
	near(e.i / e.ib, 200.0, 2.0, "active region gain equals beta")


func test_mosfet_switch() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 12.0}], "V2": ["ideal_vsource", {"volts": 5.0}], "R1": ["resistor", _exact(12)], "Q1": ["nmos"]},
		[["V1.+", "R1.1"], ["R1.2", "Q1.D"], ["Q1.S", "V1.-"], ["V2.+", "Q1.G"], ["V2.-", "V1.-"]])
	equal(s.solve_dc(), MnaSolver.Status.OK, "converged")
	near(s.graph.get_component("R1").model.el.i, 1.0, 0.01, "fully on")
	s.graph.set_param("V2", "volts", 0.0)
	s.solve_dc()
	near(s.graph.get_component("R1").model.el.i, 0.0, 1e-5, "off")


func test_regulator_modes() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 9.0}], "VR1": ["regulator_7805"], "R1": ["resistor", _exact(50)]}, [["V1.+", "VR1.IN"], ["VR1.GND", "V1.-"], ["VR1.OUT", "R1.1"], ["R1.2", "V1.-"]])
	s.solve_dc()
	near(s.graph.get_component("R1").model.el.v, 5.0, 0.02, "regulated output")
	near(-s.graph.get_component("V1").model.el.i, 0.1 + 0.0009, 0.002, "input current equals load current")
	s.graph.set_param("V1", "volts", 6.0)
	s.solve_dc()
	near(s.graph.get_component("R1").model.el.v, 4.0, 0.05, "dropout follows the input")


func test_buck_and_boost_power_balance() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 12.0}], "DC1": ["buck_converter", {"volts": 5.0}], "R1": ["resistor", _exact(10)]}, [["V1.+", "DC1.IN+"], ["DC1.IN-", "V1.-"], ["DC1.OUT+", "R1.1"], ["R1.2", "DC1.OUT-"]])
	equal(s.solve_dc(), MnaSolver.Status.OK, "converged")
	near(s.graph.get_component("R1").model.el.v, 5.0, 0.03, "buck output")
	near(-s.graph.get_component("V1").model.el.i * 12.0, 2.5 / 0.9, 0.05, "input power = output / efficiency")
	var b := sim_new()
	wire_up(b, {"V1": ["ideal_vsource", {"volts": 5.0}], "DC1": ["boost_converter", {"volts": 12.0}], "R1": ["resistor", _exact(100)]}, [["V1.+", "DC1.IN+"], ["DC1.IN-", "V1.-"], ["DC1.OUT+", "R1.1"], ["R1.2", "DC1.OUT-"]])
	b.solve_dc()
	near(b.graph.get_component("R1").model.el.v, 12.0, 0.05, "boost output")


func test_psu_cv_cc_crossover() -> void:
	var s := sim_new()
	wire_up(s, {"PS1": ["bench_psu"], "R1": ["resistor", _exact(10)]}, [["PS1.+", "R1.1"], ["R1.2", "PS1.-"]])
	var ps: ComponentModel = s.graph.get_component("PS1").model
	ps.set_control("volts", 10.0)
	ps.set_control("limit", 2.0)
	ps.set_control("output", true)
	run_for(s, 0.1)
	near(ps.volts, 10.0, 0.03, "constant voltage")
	ps.set_control("limit", 0.3)
	run_for(s, 0.1)
	near(ps.amps, 0.3, 0.002, "constant current")
	near(ps.volts, 3.0, 0.02, "voltage collapses to I x R")
	check(s.has_fault("current_limit"), "limit reported")
	ps.set_control("limit", 2.0)
	run_for(s, 0.1)
	near(ps.volts, 10.0, 0.03, "returns to constant voltage")


func test_phasor_three_phase() -> void:
	var s := sim_new()
	wire_up(s, {"X1": ["supply_3ph"]}, [])
	s.graph.add_component("terminal_block", "X2")
	s.graph.connect_terminals("X1.L1", "X2.1a")
	s.graph.connect_terminals("X1.L2", "X2.2a")
	s.graph.connect_terminals("X1.N", "X2.3a")
	s.graph.get_component("X1").model.set_control("power", true)
	run_for(s, 0.05)
	near(s.ac_between("X1.L1", "X1.N"), 230.0, 0.5, "phase voltage")
	near(s.ac_between("X2.1b", "X2.2b"), 230.0 * sqrt(3.0), 1.0, "line voltage 400 V")


func test_waveform_capture_frequency() -> void:
	var s := sim_new()
	wire_up(s, {"FG1": ["function_generator", {"freq": 1000.0, "vpp": 4.0}], "R1": ["resistor", _exact(50)]}, [["FG1.OUT", "R1.1"], ["R1.2", "FG1.GND"]])
	s.graph.get_component("FG1").model.set_control("output", true)
	run_for(s, 0.05)
	var cap := WaveformCapture.new()
	cap.start(s, 0.01, [["R1.1", "R1.2"]])
	while not cap.advance(100000):
		pass
	var a := WaveformCapture.analyse(cap.data[0], 0.01)
	near(a.freq, 1000.0, 5.0, "frequency")
	near(a.vpp, 2.0, 0.03, "amplitude halved by the 50 ohm divider")
	near(a.rms, 2.0 / 2.0 / sqrt(2.0), 0.02, "rms of a sine")


func test_rc_lowpass_attenuation() -> void:
	var s := sim_new()
	# fc = 1/(2 pi 1k 159n) = 1 kHz, generator resistance adds 50 ohm
	wire_up(s, {"FG1": ["function_generator", {"freq": 1000.0, "vpp": 2.0}], "R1": ["resistor", _exact(950)], "C1": ["capacitor_ceramic", {"uf": 0.15915}]}, [["FG1.OUT", "R1.1"], ["R1.2", "C1.+"], ["C1.-", "FG1.GND"]])
	s.graph.get_component("FG1").model.set_control("output", true)
	run_for(s, 0.5)
	var cap := WaveformCapture.new()
	cap.start(s, 0.004, [["C1.+", "C1.-"]])
	while not cap.advance(100000):
		pass
	near(WaveformCapture.analyse(cap.data[0].slice(160), 0.002).vpp, 2.0 / sqrt(2.0), 0.05, "-3 dB at the corner frequency")
