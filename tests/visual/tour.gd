extends Node
## Drives the real main scene and stores screenshots of every screen.
##   godot --path . res://tests/visual/tour.tscn -- --fixed-window --out=<dir> --steps=menu,bench,...

var main: Node
var out := "user://shots"


func _ready() -> void:
	var steps := PackedStringArray(["menu", "walk", "bench", "os", "code", "designer", "ladder", "dash", "misc", "dialogs", "solder"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--steps="):
			steps = a.substr(8).split(",")
	DirAccess.make_dir_recursive_absolute(out)
	SaveSystem.dir = "user://tour_saves"          # never touch the saves of the player
	main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await wait(12)
	for s in steps:
		await call("_step_" + s)
	main.queue_free()
	await wait(2)
	get_tree().quit()


func wait(n: int) -> void:
	for k in n:
		await get_tree().process_frame


func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
	print("shot ", n)


func start_free() -> void:
	if Game.mode != Game.Mode.FREE:
		main.new_game(Game.Mode.FREE)
		await wait(5)


## LED circuit on bench A, wired like a player would do it.
func led_circuit() -> Bench:
	var b: Bench = Game.benches.basic_a
	if not b.sim.graph.components.is_empty():
		return b
	var bb := b.place("breadboard", 0, 60)
	var psu := b.place("bench_psu", -420, -120)
	b.place("multimeter", 330, 90)
	var r := b.place_plugged("resistor", bb.id, "c10", 0, {"ohms": 220.0})
	var l := b.place_plugged("led", bb.id, "d14", 0)
	print("holes ", b.sim.graph.connections.filter(func(c: Dictionary) -> bool: return c.kind == "lead"))
	b.connect_wire(psu.key("+"), bb.id + ".a10", "red")
	var hole := CircuitGraph.key_pin(b.sim.graph.connections.filter(func(c: Dictionary) -> bool: return c.a == l.key("K"))[0].b)
	b.connect_wire(bb.id + ".a" + hole.substr(1), psu.key("-"), "black")
	psu.model.set_control("volts", 5.0)
	psu.model.set_control("limit", 0.5)
	psu.model.set_control("output", true)
	print(r.id, " ", b.last_error)
	return b


func _step_menu() -> void:
	await wait(20)
	await shot("menu")


func _step_walk() -> void:
	await start_free()
	await wait(30)
	await shot("walk")


func _step_bench() -> void:
	await start_free()
	var b := led_circuit()
	main.open_bench("basic_a")
	await wait(70)
	await shot("bench")
	var ui: BenchUi = main.bench_ui
	var mm := b.sim.graph.of_model("multimeter")[0]
	mm.model.set_control("mode", "V DC")
	b.sim.graph.touch_probe(mm.key("RED"), "D1.A")
	b.sim.graph.touch_probe(mm.key("COM"), "D1.K")
	ui.select("D1")
	main.bench_cam.frame(Vector3(-0.03, 0.01, 0.05), 0.16)
	await wait(70)
	await shot("bench_close")
	ui.set_tool(BenchUi.Tool.WIRE)
	await wait(10)
	await shot("bench_wire")
	ui.close()
	await wait(40)
	await shot("bench_left")


func _step_os() -> void:
	await start_free()
	main.open_computer()
	await wait(15)
	await shot("os")


func _app(id: String, arg: Variant = null) -> OsApp:
	await start_free()
	main.open_computer(id, arg)
	await wait(25)
	await shot("app_" + id)
	return main.os_ui.app(id)


func _step_code() -> void:
	await start_free()
	led_circuit()
	var b: Bench = Game.benches.adv_a
	if b.sim.graph.components.is_empty():
		b.place("arduino_uno", -100, 60)
	var a: CodeStudio = await _app("code")
	a.do_upload()
	await wait(30)
	await shot("app_code2")
	a.window.close()


func _step_designer() -> void:
	await start_free()
	led_circuit()
	var a: OsApp = await _app("designer", "basic_a")
	a.window.close()


func _step_ladder() -> void:
	var a: PlcStudio = await _app("ladder")
	a._set_program(LadderProgram.example_start_stop())
	await wait(10)
	await shot("app_ladder2")
	a.window.close()


func _step_dash() -> void:
	await start_free()
	if Game.dashboard.widgets.is_empty():
		Game.dashboard.add_widget({"type": "graph", "title": "Temperature", "topic": "lab/temp", "unit": "°C", "above": 30.0})
		Game.dashboard.add_widget({"type": "gauge", "title": "Humidity", "topic": "lab/hum", "unit": "%"})
		Game.dashboard.add_widget({"type": "switch", "title": "Lamp", "topic": "lab/lamp"})
		Game.dashboard.add_widget({"type": "log", "title": "Everything", "topic": "lab/#"})
	for k in 20:
		Game.dashboard.publish("lab/temp", "%.1f" % (24.0 + sin(k * 0.4) * 2.0))
		Game.dashboard.publish("lab/hum", str(50 + k))
		await wait(3)
	var a: OsApp = await _app("dashboard")
	a.window.close()


func _step_misc() -> void:
	for id in ["devices", "serial", "network", "terminal", "docs", "projects", "files", "settings"]:
		var a: OsApp = await _app(id)
		if a is OsTerminal:
			(a as OsTerminal)._submit("help")
			(a as OsTerminal)._submit("stations")
			await wait(5)
			await shot("app_terminal")
		a.window.close()
		await wait(2)


func _step_dialogs() -> void:
	await start_free()
	for d in [CareerUi, StorageUi, LessonUi, PresentationUi]:
		main._dialog(d.new())
		await wait(25)
		await shot("dlg_" + d.get_global_name().to_lower())
		main.close_overlay()
		await wait(3)
	main.open_pause()
	await wait(10)
	await shot("dlg_pause")
	main.close_overlay()


func _step_solder() -> void:
	await start_free()
	var s := Game.solder
	s.station_on = true
	s.stripped = {"wire_p": 5.0, "wire_n": 5.0}
	for p in ["R1", "LED1", "wire_p", "wire_n"]:
		s.place(p)
	for k in 400:
		s.tick(0.05)
	for j: String in SolderBench.JOINTS:
		for k in 200:
			var jj: SolderBench.Joint = s.joints[j]
			s.tick(0.02, j, j if jj.molten() and jj.volume < 2.3 else "")
			if jj.volume >= 2.3 and jj.wet > 0.9:
				break
	main._dialog(SolderUi.new())
	await wait(20)
	await shot("solder")
	main.close_overlay()


## One picture per room from a corner, with the frame time in that view.
func _step_rooms() -> void:
	await start_free()
	main.hud.visible = false
	main.player.set_physics_process(false)
	for id: String in main.facility.rooms:
		var r: Rect2 = main.facility.rooms[id].rect
		var a := Vector3(r.position.x + 0.8, 0.05, r.position.y + 0.8) if id != "corridor" else Vector3(1.0, 0.05, 0.0)
		if r.position.y < -2.0:
			a.z = r.end.y - 0.8
		var c := Vector3(r.get_center().x + 0.8, 1.05, r.get_center().y) if id != "corridor" else Vector3(20, 1.3, 0.2)
		var d := c - (a + Vector3.UP * 1.62)
		main.player.global_position = a
		main.player.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
		main.player._smooth = main.player._look
		await wait(30)
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		var gpu := 0.0
		var t := Time.get_ticks_usec()
		for k in 60:
			await get_tree().process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()) / 60.0
		var ms := (Time.get_ticks_usec() - t) / 60000.0
		print("PERF %-14s %5.1f ms/frame  gpu %5.1f ms  draw calls %d  primitives %d" % [id, ms, gpu, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
		await shot("room_" + id)
	main.player.set_physics_process(true)
	main.hud.visible = true


## Industrial panel wired from the reference solution, motor running.
func _step_panel() -> void:
	await start_free()
	var sol: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/solutions.json"))
	var b: Bench = Game.benches.ind_a
	MissionRunner.build_setup(b, sol.l5_plc)
	for c: Array in [["Q1", "on"], ["Q2", "on"], ["X1", "power"]]:
		b.sim.graph.get_component(c[0]).model.set_control(c[1], true)
	var plc: ComponentModel = b.sim.graph.get_component("A1").model
	plc.load_program(LadderProgram.example_start_stop())
	plc.set_control("run", true)
	await wait(40)
	b.sim.graph.get_component("S1").model.set_control("press", true)
	await wait(20)
	b.sim.graph.get_component("S1").model.set_control("press", false)
	main.open_bench("ind_a")
	await wait(90)
	await shot("panel")
	main.bench_cam.frame(Vector3(-0.35, 0, -0.1), 0.5)
	await wait(60)
	await shot("panel_close")
	main.bench_ui.close()
	await wait(40)
	b = Game.benches.install_a
	MissionRunner.build_setup(b, {"parts": sol.l4_twoway.parts, "wires": sol.l4_twoway.wires})
	for c: Array in [["Q1", "on"], ["X1", "power"]]:
		b.sim.graph.get_component(c[0]).model.set_control(c[1], true)
	main.open_bench("install_a")
	await wait(90)
	await shot("install")
	main.bench_ui.close()
	await wait(40)
	b = Game.benches.iot_a
	MissionRunner.build_setup(b, {"parts": sol.l4_light.parts, "wires": sol.l4_light.wires})
	main.open_bench("iot_a")
	await wait(80)
	await shot("bench_iot")
	main.bench_ui.close()
	await wait(40)


## Journal with a running assignment, HUD and report.
func _step_mission() -> void:
	main.new_game(Game.Mode.CAREER)
	await wait(20)
	Game.missions.start("l1_first_led", 0)
	await wait(20)
	await shot("mission_hud")
	main.open_journal()
	await wait(20)
	await shot("mission_journal")
	main.close_overlay()
	led_circuit()
	main.open_bench("basic_a")
	await wait(120)
	await shot("mission_bench")
	var b: Bench = Game.benches.basic_a
	b.sim.graph.of_model("multimeter")[0].model.set_control("mode", "V DC")
	b.sim.graph.touch_probe("DMM1.RED", "D1.A")
	b.sim.graph.touch_probe("DMM1.COM", "D1.K")
	await wait(200)
	await shot("mission_report")
