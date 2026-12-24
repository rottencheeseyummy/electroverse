extends TestCase
## The acceptance scenarios A to E of the design brief, played in the real main
## scene with real input events: walking, mouse clicks on holes and knobs, Code
## Studio, PLC Studio, dashboard, saving and loading.
## Run with --fixed-fps 60 for repeatable timing.

var main: Node
var root: Window
var _old_dir := ""


func _boot() -> void:
	root = scene_tree.root
	_old_dir = SaveSystem.dir
	SaveSystem.dir = "user://test_saves"
	for s: String in [Game.SLOT, Game.SLOT_FREE]:
		SaveSystem.delete(s)
	Game.reset()
	main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _wait(0.2)


func _down() -> void:
	main.queue_free()
	await scene_tree.process_frame
	await scene_tree.process_frame
	Game.reset()
	for s: String in [Game.SLOT, Game.SLOT_FREE]:
		SaveSystem.delete(s)
	SaveSystem.dir = _old_dir


# --- input helpers -------------------------------------------------------------------------

func _wait(sec: float) -> void:
	var t := 0.0
	while t < sec:
		await scene_tree.process_frame
		t += main.get_process_delta_time() if main else 0.0


func _key(action: String, down := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = Settings.bindings[action]
	e.keycode = Settings.bindings[action]
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _tap(action: String) -> void:
	_key(action)
	await scene_tree.process_frame
	await scene_tree.process_frame
	_key(action, false)
	await scene_tree.process_frame


func _mouse(at: Vector2, button := MOUSE_BUTTON_NONE, down := true) -> void:
	if button == MOUSE_BUTTON_NONE:
		var m := InputEventMouseMotion.new()
		m.position = at
		m.global_position = at
		root.push_input(m, true)
	else:
		var b := InputEventMouseButton.new()
		b.position = at
		b.global_position = at
		b.button_index = button
		b.pressed = down
		root.push_input(b, true)


## Moves the bench camera to a point and clicks it like a player would.
func _click(local: Vector3, dist := 0.30, button := MOUSE_BUTTON_LEFT) -> void:
	main.bench_cam.frame(local, dist)
	await _wait(0.9)
	var at: Vector2 = main.bench_ui._screen(local)
	_mouse(at)
	await scene_tree.process_frame
	_mouse(at, button, true)
	await scene_tree.process_frame
	_mouse(at, button, false)
	await scene_tree.process_frame


func _ws() -> Workstation:
	return main.bench_ui.ws


func _term(key: String) -> Vector3:
	return _ws().terminal_m(key)


## A point of the control that a player can see and click in the current view.
func _control(id: String, c: String) -> Vector3:
	var v: ComponentVisual = _ws().visuals[id]
	var n: MeshInstance3D = v.controls[c]
	var xf := v.transform * v.transform_to_self(n)
	var box := n.get_aabb()
	main.bench_cam.frame(xf.origin, 0.3)
	await _wait(0.9)
	for k in 343:
		var p := xf * (box.position + box.size * Vector3(k % 7, k / 7 % 7, k / 49) / 6.0)
		var at: Vector2 = main.bench_ui._screen(p)
		var cam: Camera3D = main.bench_cam
		var hit := _ws().pick_control(cam.project_ray_origin(at), cam.project_ray_normal(at))
		if hit.get("id", "") == id and hit.get("control", "") == c:
			return p
	check(false, "%s.%s can be reached with the mouse" % [id, c])
	return xf.origin


func _click_control(id: String, c: String) -> void:
	var at: Vector2 = main.bench_ui._screen(await _control(id, c))
	_mouse(at)
	await scene_tree.process_frame
	_mouse(at, MOUSE_BUTTON_LEFT, true)
	await scene_tree.process_frame
	_mouse(at, MOUSE_BUTTON_LEFT, false)
	await scene_tree.process_frame


func _wire(a: String, b: String) -> void:
	var g := _ws().bench.sim.graph
	var n := g.connections.size()
	await _click(_term(a), 0.22)
	await _click(_term(b), 0.22)
	equal(g.connections.size(), n + 1, "wire %s - %s drawn with the mouse" % [a, b])
	if g.connections.size() > n:
		var c: Dictionary = g.connections[-1]
		check([c.a, c.b] == [a, b] or [c.a, c.b] == [b, a], "ends in the right terminals (%s, %s)" % [c.a, c.b])


func _sim(sec: float) -> void:
	for k in roundi(sec * 60.0):
		Game.step(1.0 / 60.0)


# --- walking -------------------------------------------------------------------------------

func test_walking_and_collision() -> void:
	await _boot()
	equal(main.view, main.View.MENU, "starts in the menu")
	main.new_game(Game.Mode.FREE)
	await _wait(0.5)
	var p: Player = main.player
	check(p.is_on_floor(), "stands on the floor")
	var a := p.global_position
	_key("move_forward")
	await _wait(1.0)
	var walk := a.distance_to(p.global_position)
	check(walk > 1.0 and walk < 3.5, "walks %.2f m in one second" % walk)
	_key("move_forward", false)
	await _wait(0.6)
	check(p.speed_now < 0.05, "comes to rest")
	var y := p.global_position.y
	await _tap("jump")
	await _wait(0.2)
	check(p.global_position.y > y + 0.15, "jumps")
	await _wait(1.0)
	_key("crouch")
	await _wait(0.5)
	check(p.camera.global_position.y < p.global_position.y + 1.3, "crouches")
	_key("crouch", false)
	# run against walls in four directions: the player must stay in the building
	for k in 4:
		p.set_look(k * PI / 2.0, 0.0)
		_key("move_forward")
		_key("sprint")
		await _wait(4.0)
	_key("move_forward", false)
	_key("sprint", false)
	var g := p.global_position
	check(g.y > -0.2 and g.y < 0.6, "still on the floor at %s" % g)
	var inside := false
	for id: String in main.facility.rooms:
		inside = inside or main.facility.room_at(g) != ""
	check(inside, "still inside the building at %s" % g)
	await _down()


# --- scenario A -----------------------------------------------------------------------------

func test_scenario_a_led_circuit_with_the_mouse() -> void:
	await _boot()
	main.new_game(Game.Mode.FREE)
	await _wait(0.3)
	var ws: Workstation = main.facility.workstations["basic_a"]
	var p: Player = main.player
	var s := ws.surface.global_transform
	p.global_position = s * Vector3(0, 0, 0.75) * Vector3(1, 0, 1) + Vector3(0, 0.05, 0)
	var to := s * Vector3(0, 0, 0.1) - (p.global_position + Vector3.UP * 1.62)
	p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	await _wait(0.4)
	check(p.target != null, "the crosshair finds the bench")
	await _tap("interact")
	await _wait(0.8)
	equal(main.view, main.View.BENCH, "the interact key opens the bench")
	if main.view != main.View.BENCH:
		await _down()
		return
	var ui: BenchUi = main.bench_ui
	var b := ws.bench
	ui._parts.picked.emit("breadboard")
	await _click(Vector3(0, 0, 0.06), 0.8)
	ui._parts.picked.emit("bench_psu")
	await _click(Vector3(-0.30, 0, -0.16), 0.8)
	ui._parts.picked.emit("multimeter")
	await _click(Vector3(0.28, 0, 0.06), 0.8)
	equal(b.sim.graph.components.size(), 3, "three devices placed: %s" % [b.sim.graph.components.keys()])
	if b.sim.graph.components.size() < 3:
		await _down()
		return
	ui._parts.picked.emit("resistor")
	await _click(_term("BB1.c10"), 0.2)
	ui._parts.picked.emit("led")
	await _click(_term("BB1.d14"), 0.2)
	equal(b.sim.graph.get_component("R1").placement.get("hole", ""), "c10", "resistor sits in the chosen hole")
	equal(b.sim.graph.get_component("D1").placement.get("hole", ""), "d14", "LED sits in the chosen hole")
	b.sim.graph.set_param("R1", "ohms", 220.0)
	await _tap("tool_2")
	equal(ui.tool, BenchUi.Tool.WIRE, "key 2 selects the wire tool")
	await _wire("PS1.+", "BB1.a10")
	await _wire("BB1.a15", "PS1.-")
	await _tap("tool_1")
	var psu: ComponentModel = b.sim.graph.get_component("PS1").model
	var at: Vector2 = ui._screen(await _control("PS1", "volts"))
	for k in 200:                                  # turn the voltage knob with the wheel
		if absf(float(psu.get_control("volts")) - 5.0) < 0.06:
			break
		_mouse(at)
		_mouse(at, MOUSE_BUTTON_WHEEL_UP if float(psu.get_control("volts")) < 5.0 else MOUSE_BUTTON_WHEEL_DOWN)
	near(psu.get_control("volts"), 5.0, 0.06, "voltage set with the mouse wheel")
	var led: ComponentModel = b.sim.graph.get_component("D1").model
	near(led.i_avg, 0.0, 1e-5, "dark while the output is off")
	await _click_control("PS1", "output")
	equal(psu.get_control("output"), true, "output switched on with a click")
	await _wait(0.4)
	near(led.i_avg * 1000.0, 14.0, 2.5, "LED current in mA")
	check(ws.visuals["D1"].inst.model.visual().get("level", ws.visuals["D1"].inst.model.visual().get("on", 1.0)) != 0.0, "LED is lit")
	b.sim.graph.get_component("DMM1").model.set_control("mode", "V DC")
	await _tap("tool_3")
	ui._probe_next[BenchUi.Tool.METER] = 0
	var first: String = ui._probe_pins()[0][0]
	await _click(_term("BB1.b14" if first == "RED" else "BB1.b15"), 0.2)
	await _click(_term("BB1.b15" if first == "RED" else "BB1.b14"), 0.2)
	await _wait(0.8)
	var dmm: ComponentModel = b.sim.graph.get_component("DMM1").model
	near(dmm.value, b.sim.voltage_between("D1.A", "D1.K"), 0.02, "the meter shows the solved LED voltage")
	check(dmm.value > 1.6 and dmm.value < 2.4, "plausible forward voltage %.3f V" % dmm.value)
	await _tap("tool_1")
	await _tap("pause")
	await _wait(0.8)
	equal(main.view, main.View.WALK, "Escape leaves the bench")
	await _down()


# --- scenario B -----------------------------------------------------------------------------

func test_scenario_b_arduino_blink() -> void:
	await _boot()
	main.new_game(Game.Mode.FREE)
	Game.running = false
	var b: Bench = Game.benches.adv_a
	equal(MissionRunner.build_setup(b, {"parts": {"BB1": {"type": "breadboard", "at": [0, 60]}, "U1": {"type": "arduino_uno", "at": [-260, 60]},
		"R1": {"type": "resistor", "hole": "c10", "params": {"ohms": 220.0}}, "D1": {"type": "led", "hole": "d14"}},
		"wires": [["U1.13", "BB1.a10", "yellow"], ["BB1.a15", "U1.GND", "black"]]}).size(), 0, "circuit built")
	main.open_computer("code")
	await _wait(0.2)
	var code: CodeStudio = main.os_ui.app("code")
	code.new_file("blink.ino", "void setup() {\n}\nvoid loop() {\n}\n")
	code.edit.select_all()
	code.edit.insert_text_at_caret("const int ledPin = 13;\nint n = 0;\n\nvoid setup() {\n  pinMode(ledPin, OUTPUT);\n  Serial.begin(9600);\n}\n\nvoid loop() {\n  digitalWrite(ledPin, HIGH);\n  delay(500)\n  digitalWrite(ledPin, LOW);\n  delay(500);\n  n++;\n  Serial.print(\"blink \");\n  Serial.println(n);\n}\n")
	await scene_tree.process_frame
	check(not code.do_upload(), "a missing semicolon stops the upload")
	var mcu: McuModel = b.sim.graph.get_component("U1").model
	_sim(1.0)
	equal(mcu.toggles(13), 0, "nothing runs after a failed build")
	code.edit.text = code.edit.text.replace("delay(500)\n", "delay(500);\n")
	code.edit.text_changed.emit()
	check(code.do_upload(), "corrected program is uploaded")
	main.os_ui.launch("serial")
	var led: ComponentModel = b.sim.graph.get_component("D1").model
	var hi := 0.0
	var lo := 1.0
	for k in 60 * 9:
		Game.step(1.0 / 60.0)
		if k > 240:
			hi = maxf(hi, led.i_avg)
			lo = minf(lo, led.i_avg)
	check(hi > 0.008, "LED on: %.1f mA" % (hi * 1000.0))
	check(lo < 1e-4, "LED off: %.3f mA" % (lo * 1000.0))
	await _wait(0.4)
	var mon: SerialMonitor = main.os_ui.app("serial")
	check(mon.text().contains("blink 3"), "Serial Monitor shows the output: " + mon.text().right(60).replace("\n", "|"))
	b.remove_wire(FaultInjector.find_wire(b.sim.graph, "BB1.a15", "U1.GND"))
	hi = 0.0
	for k in 150:
		Game.step(1.0 / 60.0)
		hi = maxf(hi, led.i_avg)
	check(hi < 1e-4, "without ground the LED stays dark although the program runs")
	await _down()


# --- scenario C -----------------------------------------------------------------------------

func test_scenario_c_esp32_mqtt_dashboard() -> void:
	await _boot()
	main.new_game(Game.Mode.FREE)
	Game.running = false
	var b: Bench = Game.benches.iot_a
	MissionRunner.build_setup(b, {"parts": {"U1": {"type": "esp32", "at": [-200, 60]}, "S1": {"type": "dht22", "at": [100, -60]}},
		"wires": [["U1.3V3", "S1.VCC", "red"], ["U1.GND", "S1.GND", "black"], ["U1.IO4", "S1.DATA", "green"]]})
	main.open_computer("code", "/Examples/09_temperature_mqtt.ino")
	await _wait(0.1)
	check((main.os_ui.app("code") as CodeStudio).do_upload(), "program uploaded")
	main.os_ui.launch("dashboard")
	Game.dashboard.add_widget({"type": "graph", "title": "Living room", "topic": "home/livingroom/temperature", "unit": "°C"})
	b.overrides["temperature"] = 22.0
	_sim(14.0)
	await _wait(0.3)
	var v := float(Game.dashboard.latest("home/livingroom/temperature").get("payload", "nan"))
	near(v, 22.0, 1.0, "dashboard shows the published value")
	b.overrides["temperature"] = 35.0
	_sim(25.0)
	near(float(Game.dashboard.latest("home/livingroom/temperature").payload), 35.0, 1.5, "graph follows the sensor")
	var n := 0
	for m: Dictionary in Game.network.logs:
		n += 1
	check(n > 0, "network log records the traffic")
	Game.network.set_router_power(Game.network.routers[0], false)
	_sim(4.0)
	var before: Dictionary = Game.dashboard.latest("home/livingroom/temperature").duplicate()
	b.overrides["temperature"] = 10.0
	_sim(6.0)
	equal(Game.dashboard.latest("home/livingroom/temperature").payload, before.payload, "no router, no new values")
	Game.network.set_router_power(Game.network.routers[0], true)
	_sim(25.0)
	near(float(Game.dashboard.latest("home/livingroom/temperature").payload), 10.0, 1.5, "node reconnects by itself")
	await _down()


# --- scenario D -----------------------------------------------------------------------------

func test_scenario_d_plc_motor_control() -> void:
	await _boot()
	main.new_game(Game.Mode.FREE)
	Game.running = false
	var b: Bench = Game.benches.ind_a
	var sol: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/solutions.json"))["l5_plc"]
	equal(MissionRunner.build_setup(b, sol).size(), 0, "panel wired")
	var g := b.sim.graph
	for c: Array in [["Q1", "on"], ["Q2", "on"], ["X1", "power"]]:
		g.get_component(c[0]).model.set_control(c[1], true)
	_sim(1.0)
	main.open_computer("ladder")
	await _wait(0.1)
	var st: PlcStudio = main.os_ui.app("ladder")
	st.open_file("/Examples/start_stop.ladder")
	check(st.download(), "ladder program downloaded")
	if not g.get_component("A1").model.running:
		st.toggle_run()
	_sim(0.5)
	var motor: ComponentModel = g.get_component("M1").model
	var press := func(id: String) -> void:
		g.get_component(id).model.set_control("press", true)
		_sim(0.2)
		g.get_component(id).model.set_control("press", false)
	press.call("S1")
	_sim(3.0)
	check(motor.rpm() > 1300.0, "START: %d rpm" % motor.rpm())
	press.call("S2")
	_sim(6.0)
	check(motor.rpm() < 100.0, "STOP: %d rpm" % motor.rpm())
	press.call("S1")
	_sim(3.0)
	g.get_component("S3").model.set_control("latched", true)
	_sim(0.3)
	check(not g.get_component("K1").model.visual().on, "emergency stop opens the contactor")
	press.call("S1")
	_sim(1.0)
	check(not g.get_component("K1").model.visual().on, "START is ignored while the emergency stop is latched")
	g.get_component("S3").model.set_control("latched", false)
	_sim(2.0)
	check(not g.get_component("K1").model.visual().on, "no restart after the release")
	b.remove_wire(FaultInjector.find_wire(g, "A1.Q0", "K1.A1"))
	press.call("S1")
	_sim(1.5)
	check(g.get_component("A1").model.out_state.get("Q0", false) and motor.rpm() < 400.0, "broken coil wire: output on, motor off")
	b.connect_wire("A1.Q0", "K1.A1", "orange")
	_sim(3.0)
	check(motor.rpm() > 1300.0, "repaired: motor runs")
	await _down()


# --- scenario E -----------------------------------------------------------------------------

func test_scenario_e_save_close_load() -> void:
	await _boot()
	main.new_game(Game.Mode.CAREER)
	Game.running = false
	var sol: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/solutions.json"))
	equal(Game.missions.start("l1_first_led", 0), "", "assignment accepted")
	MissionRunner.build_setup(Game.benches.basic_a, sol.l1_first_led)
	Game.benches.basic_a.sim.graph.get_component("PS1").model.set_control("volts", 4.2)
	Game.stock["arduino_uno"] = 2
	var adv: Bench = Game.benches.adv_a
	MissionRunner.build_setup(adv, {"parts": sol.l3_blink.parts, "wires": sol.l3_blink.wires})
	main.open_computer("code")
	await _wait(0.1)
	(main.os_ui.app("code") as CodeStudio).new_file("mine.ino", FileAccess.get_file_as_string("res://data/projects/examples/01_blink.ino") + "\n// my note\n")
	check((main.os_ui.app("code") as CodeStudio).do_upload(), "uploaded")
	main.close_overlay()
	Game.dashboard.add_widget({"type": "value", "title": "Keep me", "topic": "a/b"})
	Game.network.configure_router(Game.network.routers[0], "MY-LAB", "secret123")
	Game.career.credits = 77
	Game.solder.stripped["wire_p"] = 5.0
	main.player.global_position = Vector3(3.0, 0.05, 0.5)
	main.player.set_look(1.0, -0.2)
	main.player.hold("flashlight", true)
	_sim(1.0)
	var parts := {}
	var wires := {}
	for id in ["basic_a", "adv_a"]:
		parts[id] = Game.benches[id].sim.graph.components.keys()
		wires[id] = Game.benches[id].sim.graph.connections.map(func(c: Dictionary) -> String: return c.a + ">" + c.b + c.color)
	check(main.save_now(), "saved")
	main.show_menu()
	Game.reset()
	await _wait(0.2)
	check(Game.benches.basic_a.sim.graph.components.is_empty(), "memory is empty before loading")
	check(main.continue_game(Game.SLOT), "loaded")
	Game.running = false
	await _wait(0.2)
	for id: String in parts:
		equal(Game.benches[id].sim.graph.components.keys(), parts[id], id + ": components")
		equal(Game.benches[id].sim.graph.connections.map(func(c: Dictionary) -> String: return c.a + ">" + c.b + c.color), wires[id], id + ": connections and colours")
		equal(main.facility.workstations[id].visuals.size(), parts[id].size(), id + ": every part is visible again")
	near(Game.benches.basic_a.sim.graph.get_component("PS1").model.get_control("volts"), 4.2, 0.001, "supply setting")
	var m: McuModel = Game.benches.adv_a.sim.graph.get_component("U1").model
	check(String(m.inst.state.source).contains("// my note"), "program on the board")
	_sim(5.0)
	check(m.toggles(13) >= 2, "the restored board runs its program")
	equal(Game.missions.active.get("id", ""), "l1_first_led", "active assignment")
	equal(Game.career.credits, 77, "credits")
	equal(int(Game.stock.arduino_uno), 2, "inventory")
	equal(Game.network.routers[0].ssid, "MY-LAB", "router configuration")
	check(Game.dashboard.widgets.any(func(w: Dictionary) -> bool: return w.title == "Keep me"), "dashboard")
	near(float(Game.solder.stripped.wire_p), 5.0, 0.01, "soldering bench")
	near(main.player.global_position.distance_to(Vector3(3.0, 0.05, 0.5)), 0.0, 0.3, "player position")
	equal(main.player.held_type(), "flashlight", "object in the hand")
	main.open_computer("code")
	await _wait(0.1)
	check((main.os_ui.app("code") as CodeStudio).edit.text.contains("// my note"), "open file in Code Studio")
	await _down()


# --- controls -------------------------------------------------------------------------------

## Every knob, switch and button of every device must be reachable with the
## mouse in the standard view of its bench.
func test_every_control_can_be_clicked() -> void:
	await _boot()
	main.new_game(Game.Mode.FREE)
	Game.running = false
	for id in ComponentLibrary.order():
		var d := ComponentLibrary.get_def(id)
		if d.hidden or d.controls.is_empty():
			continue
		var bid := "basic_a"
		if Game.benches[bid].accepts(d) != "":
			bid = "ind_a" if Game.benches.ind_a.accepts(d) == "" else "install_a"
		var b: Bench = Game.benches[bid]
		var inst: ComponentInstance
		if d.mount == "breadboard":
			var bb := b.place("breadboard", 0, 60)
			inst = b.place_plugged(id, bb.id, "e20", 0)
			if inst == null:
				inst = b.place_plugged(id, bb.id, "c20", 0)
		else:
			inst = b.place_auto(id)
		if inst == null:
			check(false, "%s could not be placed: %s" % [id, b.last_error])
			continue
		main.open_bench(bid)
		await _wait(0.5)
		for c: String in _ws().visuals[inst.id].controls:
			await _control(inst.id, c)
			passed += 1
		main.bench_ui.close()
		await _wait(0.6)
		b.clear()
	await _down()


# --- every screen ---------------------------------------------------------------------------

func test_every_screen_opens() -> void:
	await _boot()
	main.new_game(Game.Mode.CAREER)
	for w in ["computer", "router", "broker", "career", "lesson", "storage", "solder", "present"]:
		main._on_use(w, {})
		await _wait(0.05)
		equal(main.view, main.View.OVERLAY, w + " opens")
		main.close_overlay()
		await _wait(0.05)
		equal(main.view, main.View.WALK, w + " closes")
	for id: String in Game.benches:
		main.open_bench(id)
		await _wait(0.5)
		equal(main.view, main.View.BENCH, id + " opens")
		main.bench_ui.close()
		await _wait(0.6)
		equal(main.view, main.View.WALK, id + " closes")
	main.open_computer()
	for a: String in ["code", "designer", "devices", "serial", "dashboard", "network", "terminal", "docs", "projects", "files", "settings", "ladder"]:
		check(main.os_ui.launch(a) != null, a + " starts")
		await scene_tree.process_frame
	await _down()


func test_new_world_while_a_bench_or_computer_is_open() -> void:
	await _boot()
	main.new_game(Game.Mode.FREE)
	await _wait(0.2)
	for id: String in ["basic_a", "ind_a"]:
		main.open_bench(id)
		await _wait(0.4)
		check(main.bench_ui != null, "%s is open" % id)
		main.new_game(Game.Mode.FREE)              # old bench, camera and view are freed
		await _wait(0.4)
		check(main.bench_ui == null, "a new game closes %s" % id)
		check(is_instance_valid(main.bench_cam), "the new world has its own bench camera")
	main.open_bench("basic_a")
	await _wait(0.1)
	main.bench_ui.close()
	main.new_game(Game.Mode.CAREER)                # while the camera still moves back
	await _wait(0.6)
	main.open_computer()
	await _wait(0.3)
	main.new_game(Game.Mode.FREE)
	await _wait(0.3)
	main.open_bench("basic_a")
	await _wait(0.6)
	check(main.bench_ui != null, "benches work in the new world")
	await _down()
