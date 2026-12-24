extends TestCase
## Engineering tools around the simulation: wire router, soldering, dashboard,
## documentation, lessons, example programs and stored projects.


func test_wire_router() -> void:
	var r := WireRouter.new()
	r.block(Rect2(60, -30, 40, 60))
	r.pin(Vector2(0, 0), "a")
	r.pin(Vector2(200, 0), "a")
	var p := r.route(Vector2(0, 0), Vector2(1, 0), Vector2(200, 0), Vector2(-1, 0), "a")
	check(p.size() >= 4, "goes around the symbol")
	equal(p[0], Vector2(0, 0), "starts at the pin")
	equal(p[p.size() - 1], Vector2(200, 0), "ends at the pin")
	for k in p.size() - 1:
		check(is_equal_approx(p[k].x, p[k + 1].x) or is_equal_approx(p[k].y, p[k + 1].y), "segment %d is horizontal or vertical" % k)
		for t in 11:
			var q := p[k].lerp(p[k + 1], t / 10.0)
			check(not Rect2(61, -29, 38, 58).has_point(q), "does not cross the symbol at %s" % q)
	var straight := r.route(Vector2(0, 100), Vector2(1, 0), Vector2(200, 100), Vector2(-1, 0), "b")
	equal(straight.size(), 2, "free path is a straight line")


func test_cabinet_wires_stay_in_the_ducts() -> void:
	var a := Vector3(-430, 80, -290)
	var b := Vector3(-480, 40, 350)
	for uid in 40:
		var p := PanelRouting.route(a, 1, b, 1, uid)
		check(p[0].is_equal_approx(a) and p[p.size() - 1].is_equal_approx(b), "wire %d connects both terminals" % uid)
		for q in p:
			var in_duct := absf(q.x) > PanelRouting.RISER - 20.0
			for d in PanelRouting.DUCTS:
				in_duct = in_duct or absf(q.z - d) <= PanelRouting.HALF
			check(in_duct or absf(q.x - a.x) < 0.1 or absf(q.x - b.x) < 0.1, "wire %d leaves the duct only at its terminals: %s" % [uid, q])
	equal(PanelRouting.duct_for(-290, 1), -160.0, "lower terminals use the duct below")
	equal(PanelRouting.duct_for(-370, -1), -440.0, "upper terminals use the duct above")


func test_soldering() -> void:
	var s := SolderBench.new()
	equal(s.good_joints(), 0, "nothing soldered yet")
	near(s.led_ma(), 0.0, 0.01, "open board carries no current")
	check(s.why_not("R1a") != "", "a pad without a part cannot be soldered")
	s.station_on = true
	s.stripped = {"wire_p": 5.0, "wire_n": 5.0}
	for part in ["R1", "LED1", "wire_p", "wire_n"]:
		equal(s.place(part), "", part + " placed")
	for id: String in SolderBench.JOINTS:           # iron still cold
		s.tick(0.05, id, id)
	equal(s.good_joints(), 0, "a cold iron does not solder")
	for k in 600:
		s.tick(0.05)
	near(s.tip_temp, s.set_temp, 15.0, "iron reaches its set temperature")
	s.clean_tip()
	for id: String in SolderBench.JOINTS:
		var j: SolderBench.Joint = s.joints[id]
		for k in 400:
			s.tick(0.02, id, id if j.molten() and j.volume < 2.3 else "")
			if j.volume >= 2.3 and j.wet > 0.95:
				break
		check(s.good_joints() >= 1, "%s is good: %s" % [id, s.inspect(id)])
	near(s.led_ma(), 14.5, 2.0, "finished board lights the LED")
	var t := SolderBench.new()
	t.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	equal(t.good_joints(), 6, "board survives saving")
	for k in 900:                                   # far too long on one pad
		s.tick(0.05, "R1a")
	check(s.joints["R1a"].damage > 0.3, "overheating damages the pad")


func test_dashboard_receives_only_messages() -> void:
	var n := NetworkSim.new()
	var d := DashboardModel.new()
	d.setup(n)
	d.connect_broker()
	_net(n, d, 1.0)
	check(d.is_online(), "dashboard is connected")
	d.add_widget({"type": "graph", "topic": "lab/t", "above": 30.0})
	var alerts := []
	d.alert.connect(func(t: String) -> void: alerts.append(t))
	check(d.latest("lab/t").is_empty(), "no value before a message")
	var dev := n.register_device("node", "Node")
	n.attach_wired(dev, 50)
	var r := n.mqtt_connect(dev, "node", "broker.local", 1883)
	n.publish(r.session, "lab/t", "21.5")
	n.publish(r.session, "lab/other", "99")
	_net(n, d, 1.0)
	equal(d.latest("lab/t").payload, "21.5", "value of the subscribed topic")
	equal(alerts.size(), 0, "no alert below the limit")
	n.publish(r.session, "lab/t", "31")
	_net(n, d, 1.0)
	equal(alerts.size(), 1, "alert above the limit")
	check(d.publish("lab/#", "x") != "", "wildcard topic is refused")
	n.broker.running = false
	_net(n, d, 3.0)
	check(not d.is_online() or d.publish("lab/t", "1") != "", "broker failure is noticed")


func _net(n: NetworkSim, d: DashboardModel, sec: float) -> void:
	for k in roundi(sec * 60.0):
		n.tick(1.0 / 60.0)
		d.tick(1.0 / 60.0)


func test_examples_compile() -> void:
	var dir := "res://data/projects/examples"
	var n := 0
	for f in DirAccess.get_files_at(dir):
		var t := FileAccess.get_file_as_string(dir + "/" + f)
		match f.get_extension():
			"ino":
				var esp := t.contains("WiFi.h") or t.contains("ESP32")
				var r := CCompiler.build(t, BoardProfiles.get_profile("esp32" if esp else "uno"), f, {})
				equal(r.errors, [], f)
			"py":
				equal(PyCompiler.build(t, f).errors, [], f)
			"ladder":
				equal(LadderProgram.from_dict(JSON.parse_string(t)).validate().size(), 0, f)
			"circuit":
				var j := CircuitDesigner.parse_file(t)
				check(not j.is_empty(), f + " can be read")
				var s := sim_new()
				equal(s.graph.from_dict(j.circuit).size(), 0, f + " loads completely")
				run_for(s, 0.5)
				equal(s.faults.size(), 0, "%s has no faults: %s" % [f, s.faults])
			_:
				continue
		n += 1
	check(n >= 22, "%d examples" % n)


func test_example_circuits_work() -> void:
	var s := _example("voltage_divider")
	near(s.voltage_between("R2.1", "R2.2"), 3.333, 0.12, "divider output")
	s = _example("led_driver")
	var led: ComponentModel = s.graph.get_component("D1").model
	near(led.i_avg, 0.0, 1e-4, "LED off at rest")
	s.graph.get_component("S1").model.set_control("press", true)
	run_for(s, 0.3)
	check(led.i_avg > 0.008, "LED on when pressed (%.1f mA)" % (led.i_avg * 1000.0))
	s = _example("regulator_5v")
	near(s.voltage_between("U1.OUT", "U1.GND"), 5.0, 0.1, "regulator output")
	s = _example("rectifier", 1.0)
	check(s.voltage_between("C1.+", "C1.-") > 3.5, "rectifier output")
	s = _example("relay_driver")
	s.graph.get_component("S1").model.set_control("press", true)
	run_for(s, 0.5)
	check(s.graph.get_component("K1").model.visual().on, "relay pulls in")
	check(absf(s.voltage_between("L1.1", "L1.2")) > 11.0, "lamp has 12 V")


func _example(f: String, sec := 0.4) -> CircuitSimulation:
	var s := sim_new()
	s.graph.from_dict(CircuitDesigner.parse_file(FileAccess.get_file_as_string("res://data/projects/examples/%s.circuit" % f)).circuit)
	run_for(s, sec)
	return s


func test_manual_and_its_programs() -> void:
	var g := DocsApp.guides()
	check(g.size() >= 9, "%d guides" % g.size())
	for d in g:
		check(d.title != "" and d.text.length() > 400, d.file)
		_balanced(Markdown.to_bbcode(d.text), d.file)
		for lang in ["cpp", "python"]:
			for k in range(1, (d.text as String).get_slice_count("```" + lang)):
				var code: String = d.text.get_slice("```" + lang, k).get_slice("```", 0)
				var r: Dictionary = CCompiler.build(code, BoardProfiles.get_profile("uno"), "doc.ino", {}) if lang == "cpp" else PyCompiler.build(code, "doc.py")
				equal(r.errors, [], "%s: program compiles" % d.file)
	# every function in the table must exist
	var t: String = FileAccess.get_file_as_string("res://data/docs/04_arduino_cpp.md").get_slice("## Functions", 1).get_slice("## Libraries", 0)
	for row in t.split("\n"):
		if row.begins_with("|") and not row.contains("---") and not row.contains("Functions"):
			for f in row.get_slice("|", 2).split(","):
				var nm := f.strip_edges()
				check(ArduinoLib.FUNCS.has(nm) or nm in ["constrain", "min", "max", "abs"], "function %s is implemented" % nm)


func _balanced(bb: String, where: String) -> void:
	for tag in ["b", "code", "color", "table", "cell", "indent", "font_size", "bgcolor"]:
		var re := RegEx.create_from_string("\\[%s[= \\]]" % tag)
		equal(re.search_all(bb).size(), bb.count("[/%s]" % tag), "%s: [%s] is closed" % [where, tag])


func test_lessons() -> void:
	var n := 0
	var seen := {}
	for f in DirAccess.get_files_at(LessonUi.DIR):
		var list: Array = JSON.parse_string(FileAccess.get_file_as_string(LessonUi.DIR + "/" + f))
		for l: Dictionary in list:
			n += 1
			check(not seen.has(l.id), "%s is unique" % l.id)
			seen[l.id] = true
			check(int(l.level) >= 1 and int(l.level) <= 6, "%s has a level" % l.id)
			for p: String in l.pages:
				_balanced(Markdown.to_bbcode(p), l.id)
			check((l.quiz as Array).size() >= 2, "%s has a quiz" % l.id)
			for q: Dictionary in l.quiz:
				check(int(q.answer) < (q.options as Array).size() and q.why != "", "%s: '%s'" % [l.id, q.q])
	check(n >= 13, "%d lessons" % n)


func test_terminal() -> void:
	Game.reset()
	Game.start(Game.Mode.FREE)
	Game.running = false
	var t := OsTerminal.new()
	check(t.run("help").contains("mqtt"), "help lists the commands")
	t.run("mkdir /Work")
	t.run("write /Work/a.txt hello")
	check(t.run("cat /Work/a.txt").contains("hello"), "file round trip")
	check(t.run("calc (5-2)/0.01").contains("300"), "calculator")
	check(t.run("nonsense").to_lower().contains("unknown") or t.run("nonsense").contains("not found"), "unknown command is reported")
	check(not t.run("cat /etc/passwd").contains(":x:"), "no access to the host file system")
	Game.step(0.1)
	check(t.run("scan").contains("ELECTRO-LAB"), "Wi-Fi scan shows the router")
	t.free()


func test_project_store_and_restore() -> void:
	Game.reset()
	Game.start(Game.Mode.CAREER)
	Game._grant_kits()
	Game.running = false
	var b: Bench = Game.benches.basic_a
	var bb := b.place("breadboard", 0, 60)
	b.place_plugged("resistor", bb.id, "c10", 0, {"ohms": 330.0})
	var before: int = Game.stock.resistor
	var os := ElectroOs.new()
	scene_tree.root.add_child(os)
	var pm: ProjectManager = os.launch("projects")
	equal(pm.store(b, "Test"), "", "stored")
	b.clear()
	equal(int(Game.stock.resistor), before + 1, "parts return to the inventory")
	check(pm.restore(JSON.parse_string(Game.disk.read("/Projects/Test.project"))), "restored")
	equal(int(Game.stock.resistor), before, "parts are taken from the inventory")
	near(b.sim.graph.get_component("R1").num("ohms"), 330.0, 0.1, "parameters restored")
	os.queue_free()
	await scene_tree.process_frame


func test_damaged_save_falls_back() -> void:
	var old := SaveSystem.dir
	SaveSystem.dir = "user://test_saves"
	SaveSystem.delete("unit")
	check(SaveSystem.write("unit", {"n": 1}), "first save")
	check(SaveSystem.write("unit", {"n": 2}), "second save")
	equal(int(SaveSystem.read("unit").n), 2, "newest state")
	var f := FileAccess.open(SaveSystem.path("unit"), FileAccess.WRITE)
	f.store_string("{ broken")
	f.close()
	equal(int(SaveSystem.read("unit").get("n", 0)), 1, "backup is used")
	check(SaveSystem.used_backup, "the fallback is reported")
	SaveSystem.delete("unit")
	check(SaveSystem.read("unit").is_empty(), "missing file is no crash")
	SaveSystem.dir = old
