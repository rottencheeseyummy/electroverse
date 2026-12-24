extends TestCase
## Plays every assignment with a reference solution (tests/fixtures). A mission
## only passes when the simulated result meets its conditions. For the
## troubleshooting assignments each fault is injected, must really prevent
## completion, and is then repaired.

const DT := 1.0 / 60.0

var _sol := {}
var _report := {}


func test_level_1() -> void:
	await _level(1)


func test_level_2() -> void:
	await _level(2)


func test_level_3() -> void:
	await _level(3)


func test_level_4() -> void:
	await _level(4)


func test_level_5() -> void:
	await _level(5)


func test_level_6() -> void:
	await _level(6)


func test_library() -> void:
	MissionRunner.all()
	equal(MissionRunner.load_errors.size(), 0, "all mission files are valid JSON")
	check(MissionRunner.order().size() >= 40, "%d assignments" % MissionRunner.order().size())
	var ctx := MissionContext.new()
	for id in MissionRunner.order():
		var m := MissionRunner.get_mission(id)
		for k in ["title", "context", "objective", "expected", "checks", "xp", "kind", "level", "bench"]:
			check(m.has(k) and str(m[k]) != "", "%s has '%s'" % [id, k])
		for t: String in m.needs:
			check(ComponentLibrary.get_def(t) != null, "%s needs known part %s" % [id, t])
			check(ComponentLibrary.get_def(t) == null or ComponentLibrary.get_def(t).level <= int(m.level), "%s: %s is unlocked at that level" % [id, t])
		var hints: int = (m.hints as Array).size()
		for f: Dictionary in m.get("faults", []):
			check((f.hints as Array).size() >= 3 and f.explain != "", "%s: fault has hints and an explanation" % id)
		check(hints > 0 or m.has("faults"), "%s has hints" % id)
		for c: Dictionary in (m.checks as Array) + (m.quality as Array):
			var e := Expression.new()
			check(e.parse(c.expr) == OK, "%s: %s" % [id, c.expr])
	ctx.sim = null


func _level(l: int) -> void:
	if _sol.is_empty():
		_sol = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/solutions.json"))
	for m in MissionRunner.of_level(l):
		var s: Dictionary = _sol[m.id]
		if m.has("faults"):
			for k in m.faults.size():
				await _play(m, s, k)
		else:
			await _play(m, s, -1)


func _play(m: Dictionary, s: Dictionary, fault: int) -> void:
	var tag: String = m.id + ("" if fault < 0 else " fault %d (%s)" % [fault + 1, m.faults[fault].op])
	Game.reset()
	Game.start(Game.Mode.FREE)
	Game.running = false                     # stepped by hand
	_report = {}
	var on_done := func(r: Dictionary) -> void: _report = r
	Game.missions.completed.connect(on_done)
	equal(Game.missions.start(m.id, fault), "", tag + " starts")
	var b: Bench = Game.benches[m.bench]
	_wait(1.5)
	check(_report.is_empty(), tag + ": not complete without any work")
	if s.has("parts"):
		var problems := MissionRunner.build_setup(b, {"parts": s.parts, "wires": s.get("wires", [])})
		equal(problems.size(), 0, "%s: solution can be built %s" % [tag, problems])
	_wait(0.2)
	for id: String in s.get("programs", {}):
		_upload(b, id, s.programs[id].file, s.programs[id].replace, tag)
	for id: String in s.get("ladders", {}):
		_ladder(b, id, s.ladders[id], tag)
	if fault >= 0:
		for st: Array in s.get("try", s.steps):
			_step(b, st if st[0] != "wait" or s.has("try") else ["wait", minf(st[1], 5.0)], tag)
		check(_report.is_empty(), tag + ": the fault prevents completion")
		for st: Array in s.fix[fault]:
			_step(b, st, tag)
	for st: Array in s.get("steps", []):
		if _report.is_empty():
			_step(b, st, tag)
	if _report.is_empty():
		_wait(2.0)
	var open := PackedStringArray()
	if _report.is_empty():
		for k in Game.missions.state.size():
			if not Game.missions.state[k].ok:
				open.append(m.checks[k].text)
		for f in b.sim.faults:
			open.append("fault: " + f.msg)
		for c in b.sim.graph.of_model("mcu"):
			open.append("serial: " + (c.model as McuModel).serial_text.right(120).replace("\n", "|"))
	check(not _report.is_empty(), "%s completed. Open: %s" % [tag, "; ".join(open)])
	if not _report.is_empty():
		var bad := PackedStringArray()
		for i: Dictionary in _report.items:
			if not i.ok:
				bad.append(i.text)
		if fault >= 0:                     # failures caused by the wrong state are allowed
			check(_report.score >= 60, "%s: score %d" % [tag, _report.score])
		else:
			check(_report.score >= 90, "%s: score %d, missed: %s, faults %s" % [tag, _report.score, ", ".join(bad), b.sim.faults])
		check(_report.explain != "", tag + ": explanation")
	Game.missions.completed.disconnect(on_done)
	Game.missions.reset()
	await scene_tree.process_frame


func _wait(sec: float) -> void:
	for k in roundi(sec / DT):
		if not _report.is_empty():
			return
		Game.step(DT)


func _upload(b: Bench, id: String, file: String, rep: Dictionary, tag: String) -> void:
	var src := FileAccess.get_file_as_string(file)
	for k: String in rep:
		check(src.contains(k), "%s: solution text '%s' exists" % [tag, k])
		src = src.replace(k, rep[k])
	var r: Dictionary = (b.sim.graph.get_component(id).model as McuModel).upload(src, file.get_file())
	check(r.ok, "%s: solution compiles %s" % [tag, r.errors])


func _ladder(b: Bench, id: String, file: String, tag: String) -> void:
	var p := LadderProgram.from_dict(JSON.parse_string(FileAccess.get_file_as_string(file)))
	equal(p.validate(), [] as Array[Dictionary], tag + ": ladder is valid")
	b.sim.graph.get_component(id).model.load_program(p)


func _step(b: Bench, st: Array, tag: String) -> void:
	var g := b.sim.graph
	match String(st[0]):
		"wait":
			_wait(st[1])
		"ctl":
			g.get_component(st[1]).model.set_control(st[2], st[3])
		"press":
			var id := String(st[1]).get_slice(":", 0)
			var c := String(st[1]).get_slice(":", 1) if String(st[1]).contains(":") else "press"
			g.get_component(id).model.set_control(c, true)
			_wait(st[2])
			g.get_component(id).model.set_control(c, false)
		"probe":
			check(not g.touch_probe(st[1], st[2]).is_empty(), "%s: probe %s on %s" % [tag, st[1], st[2]])
		"env":
			b.overrides[st[1]] = st[2]
		"soil":
			b.soil = st[1]
		"answer":
			var e := Expression.new()
			e.parse(st[2])
			Game.missions.submit_answer(st[1], e.execute([], Game.missions.ctx))
		"pub":
			equal(Game.dashboard.publish(st[1], st[2]), "", tag + ": dashboard publishes")
		"widget":
			Game.dashboard.add_widget(st[1])
		"wire":
			equal(g.why_not_connect(st[1], st[2]), "", "%s: %s - %s" % [tag, st[1], st[2]])
			g.connect_terminals(st[1], st[2], "red")
		"unwire":
			g.remove_connection(FaultInjector.find_wire(g, st[1], st[2]))
		"param":
			g.set_param(st[1], st[2], st[3])
		"repair":
			g.get_component(st[1]).repair()
			b.sim.request_rebuild()
		"flip":
			equal(FaultInjector.apply(b, {"op": "flip", "id": st[1]}), "", tag + ": turned")
		"program":
			_upload(b, st[1], st[2], {}, tag)
		"ladder":
			_ladder(b, st[1], st[2], tag)
			g.get_component(st[1]).model.set_control("run", true)
		"net":
			FaultInjector.apply(b, {"op": "network", "what": st[1], "value": st[2]})
		"solder":
			_solder()
		_:
			check(false, "%s: unknown step %s" % [tag, st[0]])


static func _solder() -> void:
	var s := Game.solder
	s.station_on = true
	s.stripped = {"wire_p": 5.0, "wire_n": 5.0}
	for p in ["R1", "LED1", "wire_p", "wire_n"]:
		s.place(p)
	for k in 600:
		s.tick(0.05)
	s.clean_tip()
	for id: String in SolderBench.JOINTS:
		var j: SolderBench.Joint = s.joints[id]
		for k in 400:
			s.tick(0.02, id, id if j.molten() and j.volume < 2.3 else "")
			if j.volume >= 2.3 and j.wet > 0.95:
				break
