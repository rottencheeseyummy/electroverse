class_name MissionRunner
extends RefCounted
## Runs one assignment: prepares the bench, evaluates the conditions against
## the simulation several times per second and grades the finished work.

signal started(id: String)
signal progress_changed
signal hint_revealed(text: String)
signal completed(report: Dictionary)
signal aborted

const DIR := "res://data/missions"
const EVAL_INTERVAL := 0.2

static var _missions := {}
static var _order: Array[String] = []
static var load_errors := PackedStringArray()

var active: Dictionary = {}
var ctx := MissionContext.new()
var state: Array[Dictionary] = []    ## per check {ok, held, latched}
var hints_used := 0
var elapsed := 0.0
var chosen_fault := -1
var bench: Bench
var last_report := {}
var _exprs := {}
var _acc := 0.0
var _done_hold := 0.0
var _net: NetworkSim


# --- mission library ---------------------------------------------------------------------

static func all() -> Dictionary:
	if _missions.is_empty():
		var files := Array(DirAccess.get_files_at(DIR))
		files.sort()
		for f: String in files:
			if not f.ends_with(".json"):
				continue
			var j := JSON.new()
			if j.parse(FileAccess.get_file_as_string(DIR + "/" + f)) != OK:
				load_errors.append("%s line %d: %s" % [f, j.get_error_line(), j.get_error_message()])
				push_error("Missions: " + load_errors[-1])
				continue
			for m: Dictionary in j.data:
				_missions[m.id] = m
				_order.append(m.id)
	return _missions


static func order() -> Array[String]:
	all()
	return _order


static func get_mission(id: String) -> Dictionary:
	return all().get(id, {})


static func of_level(l: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in order():
		if int(_missions[id].level) == l:
			out.append(_missions[id])
	return out


# --- lifecycle ------------------------------------------------------------------------------

func reset() -> void:
	active = {}
	state.clear()
	bench = null
	hints_used = 0
	elapsed = 0.0
	chosen_fault = -1
	_done_hold = 0.0
	ctx = MissionContext.new()


func allows(type: String) -> bool:
	return not active.is_empty() and (active.get("needs", {}) as Dictionary).has(type)


func is_unlocked(m: Dictionary) -> bool:
	return Game.mode == Game.Mode.FREE or int(m.level) <= Game.career.level()


## Returns "" or the reason why the mission cannot start.
func start(id: String, seed_value := -1) -> String:
	var m := get_mission(id)
	if m.is_empty():
		return "Unknown assignment '%s'" % id
	if not is_unlocked(m):
		return "This assignment unlocks at level %d" % int(m.level)
	if not Game.benches.has(m.bench):
		return "The workplace '%s' does not exist" % m.bench
	reset()
	active = m
	bench = Game.benches[m.bench]
	Game.ensure_stock(m.get("needs", {}))
	if m.has("setup"):
		_prepare(m, seed_value)
	_bind()
	_compile()
	for c in m.checks:
		state.append({"ok": false, "held": 0.0, "latched": false})
	started.emit(id)
	return ""


func _bind() -> void:
	ctx.bind(bench)
	if _net and _net.message_routed.is_connected(_on_message):
		_net.message_routed.disconnect(_on_message)
	_net = Game.network
	_net.message_routed.connect(_on_message)
	if not bench.sim.component_failed.is_connected(_on_failed):
		bench.sim.component_failed.connect(_on_failed)


func _on_message(topic: String, payload: String, from: String) -> void:
	ctx.messages.append({"topic": topic, "payload": payload, "from": from, "t": ctx.time})
	if ctx.messages.size() > 300:
		ctx.messages = ctx.messages.slice(100)


func _on_failed(_id: String, _reason: String) -> void:
	ctx.failures += 1


func _compile() -> void:
	_exprs.clear()
	for c: Dictionary in (active.checks as Array) + (active.get("quality", []) as Array):
		var e := Expression.new()
		if e.parse(c.expr) != OK:
			push_error("Mission %s: '%s': %s" % [active.id, c.expr, e.get_error_text()])
		_exprs[c.expr] = e


func evaluate(expr: String) -> bool:
	var e: Expression = _exprs[expr]
	var r: Variant = e.execute([], ctx, false)
	if e.has_execute_failed():
		push_error("Mission %s: '%s': %s" % [active.id, expr, e.get_error_text()])
		return false
	return bool(r)


func abort() -> void:
	reset()
	aborted.emit()


## Loads the prepared circuit and applies one of the listed faults.
func _prepare(m: Dictionary, seed_value: int) -> void:
	bench.clear()
	var problems := build_setup(bench, m.setup)
	for p in problems:
		push_error("Mission %s setup: %s" % [m.id, p])
	var list: Array = m.get("faults", [])
	if not list.is_empty():
		chosen_fault = randi() % list.size() if seed_value < 0 else seed_value % list.size()
		var why := FaultInjector.apply(bench, list[chosen_fault])
		if why != "":
			push_error("Mission %s fault: %s" % [m.id, why])


## setup = {parts: {id: {type, at: [x, z, rot] | hole: "a10", rot, params, state}}, wires: [[a, b, color]], source: {...}}
static func build_setup(b: Bench, s: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	var g := b.sim.graph
	for id: String in s.get("parts", {}):
		var p: Dictionary = s.parts[id]
		var inst := g.add_component(p.type, id, p.get("params", {}))
		if inst == null:
			problems.append("unknown part " + String(p.type))
			continue
		inst.state.merge(p.get("state", {}), true)
		if p.has("hole"):
			var why := g.plug(id, p.get("bb", "BB1"), p.hole, int(p.get("rot", 0)))
			if why != "":
				problems.append("%s: %s" % [id, why])
		else:
			inst.placement = {"mode": "bench", "x": float(p.at[0]), "z": float(p.at[1]), "rot": int(p.at[2]) if p.at.size() > 2 else 0}
			g.component_changed.emit(id)
	for w: Array in s.get("wires", []):
		var why := g.why_not_connect(w[0], w[1])
		if why != "":
			problems.append("%s - %s: %s" % [w[0], w[1], why])
		else:
			g.connect_terminals(w[0], w[1], w[2] if w.size() > 2 else "red")
	b.sim.request_rebuild()
	b.sim.ensure_solved()
	for id: String in s.get("controls", {}):
		for c: String in s.controls[id]:
			g.get_component(id).model.set_control(c, s.controls[id][c])
	for id: String in s.get("programs", {}):
		var f: String = s.programs[id]
		var src := FileAccess.get_file_as_string("res://data/projects/" + f)
		if src == "":
			problems.append("missing program " + f)
		elif f.ends_with(".ladder"):
			g.get_component(id).model.load_program(LadderProgram.from_dict(JSON.parse_string(src)))
		else:
			var r: Dictionary = (g.get_component(id).model as McuModel).upload(src, f.get_file())
			if not r.ok:
				problems.append("%s: %s" % [f, r.errors[0].msg])
	return problems


# --- running ----------------------------------------------------------------------------------

func tick(dt: float) -> void:
	if active.is_empty():
		return
	elapsed += dt
	ctx.time += dt
	_acc += dt
	if _acc < EVAL_INTERVAL:
		return
	var h := _acc
	_acc = 0.0
	ctx.observe()
	var changed := false
	var all_ok := true
	for k in state.size():
		var c: Dictionary = active.checks[k]
		var s := state[k]
		if s.latched:
			continue
		var after := int(c.get("after", -1))
		var ready: bool = after < 0 or state[after].ok
		var now: bool = ready and evaluate(c.expr)
		s.held = s.held + h if now else 0.0
		var ok: bool = now and s.held >= float(c.get("hold", 0.4))
		if ok != s.ok:
			s.ok = ok
			changed = true
			if ok:
				Sfx.ui("circuit_on", -4.0)
		if ok and c.get("latch", false):
			s.latched = true
		all_ok = all_ok and ok
	if changed:
		progress_changed.emit()
	_done_hold = _done_hold + h if all_ok else 0.0
	if _done_hold >= 1.0:
		_finish()


func hints_total() -> int:
	return _hints().size()


func _hints() -> Array:
	var h: Array = active.get("hints", [])
	if chosen_fault >= 0:
		h = (active.faults[chosen_fault] as Dictionary).get("hints", h)
	return h


func next_hint() -> String:
	var h := _hints()
	if hints_used >= h.size():
		return ""
	hints_used += 1
	hint_revealed.emit(h[hints_used - 1])
	progress_changed.emit()
	return h[hints_used - 1]


func shown_hints() -> Array:
	return _hints().slice(0, hints_used)


func submit_answer(id: String, value: float) -> void:
	ctx.answers[id] = value


func _finish() -> void:
	var m := active
	var items := []
	var total := 60.0                 # meeting every condition is worth 60 points
	var reached := 60.0
	for q: Dictionary in m.get("quality", []):
		var ok := evaluate(q.expr)
		var w := float(q.get("weight", 10))
		total += w
		if ok:
			reached += w
		items.append({"text": q.text, "ok": ok, "why": q.get("why", "")})
	var score := reached / total * 100.0
	score -= hints_used * 5.0
	score -= ctx.failures * 8.0
	score = clampf(roundf(score), 10.0, 100.0)
	var old: Dictionary = Game.career.results.get(m.id, {})
	var xp := roundi(float(m.xp) * (0.5 + 0.5 * score / 100.0))
	var gain := maxi(xp - int(old.get("xp", 0)), 0)
	var cr := int(m.get("credits", 0)) if old.is_empty() else 0
	var why: String = m.get("explain", "")
	if chosen_fault >= 0:
		why = (m.faults[chosen_fault] as Dictionary).get("explain", why)
	last_report = {"id": m.id, "title": m.title, "score": int(score), "grade": grade(score), "items": items, "hints": hints_used,
		"destroyed": ctx.failures, "time": elapsed, "xp": gain, "credits": cr, "explain": why, "first": old.is_empty()}
	Game.career.results[m.id] = {"score": maxi(int(score), int(old.get("score", 0))), "xp": maxi(xp, int(old.get("xp", 0))),
		"time": minf(elapsed, float(old.get("time", INF))), "count": int(old.get("count", 0)) + 1}
	Game.career.credits += cr
	var rep := last_report
	reset()
	Sfx.ui("success")
	Game.career.add_xp(gain)
	completed.emit(rep)


static func grade(score: float) -> String:
	return "A" if score >= 90 else ("B" if score >= 78 else ("C" if score >= 65 else ("D" if score >= 50 else "E")))


# --- persistence ----------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	if active.is_empty():
		return {}
	return {"id": active.id, "state": state.duplicate(true), "hints": hints_used, "elapsed": elapsed, "fault": chosen_fault,
		"answers": ctx.answers.duplicate(), "failures": ctx.failures}


func from_dict(d: Dictionary) -> void:
	reset()
	if d.is_empty() or get_mission(d.get("id", "")).is_empty():
		return
	active = get_mission(d.id)
	bench = Game.benches[active.bench]
	hints_used = int(d.get("hints", 0))
	elapsed = d.get("elapsed", 0.0)
	chosen_fault = int(d.get("fault", -1))
	ctx.answers = d.get("answers", {})
	ctx.failures = int(d.get("failures", 0))
	_bind()
	_compile()
	for k in (active.checks as Array).size():
		var s: Dictionary = d.state[k] if k < d.get("state", []).size() else {}
		state.append({"ok": s.get("ok", false), "held": 0.0, "latched": s.get("latched", false)})
