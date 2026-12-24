class_name CircuitSimulation
extends RefCounted
## Runs one circuit: rebuilds primitives, advances time, drives component
## models and collects faults. Has no dependency on scenes, so it runs headless.
##
## Time model (documented in docs/CIRCUIT_SOLVER.md):
##  * tick(dt) moves simulated time forward by dt.
##  * Microcontrollers call advance(t) when a pin changes, therefore the
##    circuit is solved for every distinct pin state (event driven).
##  * PWM is solved per duty interval, not as an averaged voltage.
##  * Fast periodic generators use a multirate scheme: one real period with 16
##    sub-steps represents the whole tick.

signal faults_changed
signal component_failed(id: String, reason: String)
signal event(id: String, what: String)      ## relay_click, switch, insert...
signal rebuilt

const MAX_SOLVES_PER_TICK := 14

var graph: CircuitGraph
var env := SimEnvironment.new()
var solver := MnaSolver.new()
var phasor := PhasorSolver.new()
var builder: NetBuilder
var network: Object = null           ## NetworkSim, injected; null when offline
var net_ssid_range: Array = []       ## SSIDs in radio range, filled by the world
var time := 0.0
var last_t := 0.0
var enabled := true
var faults: Array[Dictionary] = []   ## {id, sev, code, msg}
var history: ProbeHistory = ProbeHistory.new()
var _models: Array[ComponentModel] = []
var _step_models: Array[ComponentModel] = []
var _mcus: Array[ComponentModel] = []
var _wave_elems: Array[CircuitElement] = []
var _pending_faults: Array[Dictionary] = []
var _need_rebuild := true
var _solves := 0
var _has_reactive := false
var _settled := false
var _mains_time := {}
var _edge_listeners := {}            ## net root -> [[model, pin], ...]


func _init(g: CircuitGraph = null) -> void:
	graph = g if g else CircuitGraph.new()
	graph.topology_changed.connect(request_rebuild)


func request_rebuild() -> void:
	_need_rebuild = true


func rebuild() -> void:
	_need_rebuild = false
	var dyn := {}
	if builder:
		for e in builder.elements:
			if e.is_reactive():
				dyn[e.owner_id + "#" + e.tag] = [e.v_prev, e.i_prev]
	builder = NetBuilder.new(graph)
	_models.clear()
	_step_models.clear()
	_mcus.clear()
	_edge_listeners.clear()
	for inst: ComponentInstance in graph.components.values():
		inst.model.sim = self
		builder.begin(inst)
		inst.model.build(builder)
		_models.append(inst.model)
		if inst.model.wants_steps:
			_step_models.append(inst.model)
		if inst.model.has_method("run_slice"):
			_mcus.append(inst.model)
	_wave_elems.clear()
	_has_reactive = false
	for e in builder.elements:
		if e.is_reactive():
			_has_reactive = true
			var k := e.owner_id + "#" + e.tag
			if dyn.has(k):
				e.v_prev = dyn[k][0]
				e.i_prev = dyn[k][1]
	solver.prepare(builder.elements, builder.node_count, builder.ground_nodes)
	phasor.prepare(builder.elements, builder.node_count)
	_settled = false
	rebuilt.emit()


## Solve with the present state without moving time (used by digitalRead etc.).
func ensure_solved() -> void:
	if _need_rebuild:
		rebuild()
	if solver.any_active() or not _settled:
		solver.solve(1e-6 if _has_reactive else 0.0, last_t)
		_settled = true


## DC operating point: capacitors open, inductors shorted.
func solve_dc() -> MnaSolver.Status:
	if _need_rebuild:
		rebuild()
	_solve_phasor()
	var s := solver.solve(0.0, time, true)
	_settled = true
	return s


func tick(dt: float) -> void:
	if not enabled:
		return
	if _need_rebuild:
		rebuild()
	_solves = 0
	_pending_faults = []
	time += dt
	for m in _mcus:
		m.run_slice(dt)
	advance(time)
	_solve_phasor()
	for m in _models:
		m.on_tick(dt)
	_check_solver_status()
	_check_mains(dt)
	_publish_faults()
	history.push(self)


func advance(t: float) -> void:
	var h := t - last_t
	if h <= 1e-9:
		return
	if _need_rebuild:
		rebuild()
	if _solves >= MAX_SOLVES_PER_TICK and t < time - 1e-9:
		return
	last_t = t
	_integrate(h)


func _integrate(h: float) -> void:
	_wave_elems.clear()
	var gen_period := INF
	for e in builder.elements:
		if not e.wave.is_empty() and e.enabled:
			_wave_elems.append(e)
			if e.wave.type != "pwm" and float(e.wave.freq) > 0.0:
				gen_period = minf(gen_period, 1.0 / float(e.wave.freq))
	if _wave_elems.is_empty():
		var sub := 4 if _has_reactive and solver.any_active() else 1
		for k in sub:
			solver.solve(h / sub, last_t - h + h * (k + 1) / sub)
			_solves += 1
			_notify_steps(h / sub)
		_settled = true
		return
	if gen_period < INF:
		var n := 16
		var real := minf(gen_period, h) if gen_period < h else h
		for k in n:
			solver.solve(real / n, last_t - h + real * (k + 1) / n)
			_solves += 1
			_notify_steps(h / n)
		return
	# PWM only: one solve per distinct duty interval
	var points: Array[float] = [1.0]
	for e in _wave_elems:
		var d := clampf(float(e.wave.duty), 0.0, 1.0)
		if d > 0.0 and d < 1.0 and not points.has(d):
			points.append(d)
	points.sort()
	var cycles := 3 if _has_reactive else 1
	var waves := []
	for e in _wave_elems:
		waves.append(e.wave)
		e.wave = {}
	for cyc in cycles:
		var start := 0.0
		for p in points:
			var mid := (start + p) * 0.5
			for k in _wave_elems.size():
				var w: Dictionary = waves[k]
				_wave_elems[k].set_value(w.hi if mid < float(w.duty) else w.lo)
			var hh := h * (p - start) / cycles
			solver.solve(hh, last_t)
			_solves += 1
			_notify_steps(hh)
			start = p
	for k in _wave_elems.size():
		_wave_elems[k].wave = waves[k]
	_settled = true


func _notify_steps(h: float) -> void:
	for m in _step_models:
		m.on_step(h)


func _solve_phasor() -> void:
	if phasor.has_network():
		phasor.solve()


# --- digital side channel ---------------------------------------------------

## Registers a model that needs to see individual logic edges on one of its
## pins (faster than a simulation tick), e.g. the HC-SR04 trigger input.
func listen_edges(key: String, model: ComponentModel) -> void:
	var root := graph.net_root(key)
	if not _edge_listeners.has(root):
		_edge_listeners[root] = []
	_edge_listeners[root].append([model, CircuitGraph.key_pin(key)])


func notify_edge(key: String, high: bool, t: float) -> void:
	if _edge_listeners.is_empty():
		return
	for l in _edge_listeners.get(graph.net_root(key), []):
		l[0].on_edge(l[1], high, t)


## The periodic waveform driven onto a net by any source, or {}.
func wave_on_net(key: String) -> Dictionary:
	var n := node_index(key)
	if n < 0:
		return {}
	for e in builder.elements:
		if e.a == n and e.enabled and not e.wave.is_empty():
			return e.wave
	return {}


# --- measurements -----------------------------------------------------------

func node_index(key: String) -> int:
	if _need_rebuild:
		rebuild()
	if builder.has_node(key):
		return builder.node_of_key(key)
	return -1


func voltage(key: String) -> float:
	var n := node_index(key)
	return solver.voltages[n] if n >= 0 and n < solver.voltages.size() else 0.0


func voltage_between(a: String, b: String) -> float:
	return voltage(a) - voltage(b)


func ac_between(a: String, b: String) -> float:
	var n1 := node_index(a)
	var n2 := node_index(b)
	if n1 < 0 or n2 < 0 or not phasor.has_network() or n1 >= phasor.live.size() or n2 >= phasor.live.size():
		return 0.0
	if phasor.live[n1] == 0 or phasor.live[n2] == 0:
		return 0.0
	return phasor.node_rms(n1, n2)


# --- diagnostics ------------------------------------------------------------

func report(id: String, sev: int, code: String, msg: String) -> void:
	_pending_faults.append({"id": id, "sev": sev, "code": code, "msg": msg})


func has_fault(code: String, id := "") -> bool:
	for f in faults:
		if f.code == code and (id == "" or f.id == id):
			return true
	return false


func worst_severity() -> int:
	var w := 0
	for f in faults:
		w = maxi(w, f.sev)
	return w


func _check_solver_status() -> void:
	for isl in solver.islands:
		if isl.status == MnaSolver.Status.SINGULAR:
			report("", 2, "singular", "Invalid topology: the circuit equations have no unique solution (for example two ideal sources in parallel).")
		elif isl.status == MnaSolver.Status.NO_CONVERGENCE:
			report("", 1, "no_convergence", "The nonlinear solver did not converge. Check for unusual feedback or contradictory sources.")


## Extra-low-voltage parts touching mains are destroyed after 0.15 s.
func _check_mains(dt: float) -> void:
	if not phasor.has_network():
		_mains_time.clear()
		return
	var hit := {}
	for e in builder.elements:
		if e.domain != CircuitElement.Domain.DC:
			continue
		for nd in [e.a, e.b]:
			if nd >= 0 and phasor.live[nd] == 1:
				var v := sqrt(phasor.v_re[nd] * phasor.v_re[nd] + phasor.v_im[nd] * phasor.v_im[nd])
				if v > 50.0:
					hit[e.owner_id] = v
	for id: String in hit:
		_mains_time[id] = _mains_time.get(id, 0.0) + dt
		var inst := graph.get_component(id)
		if inst == null or inst.def.model == "multimeter":
			continue
		report(id, 2, "mains_on_elv", "%s is connected to %.0f V AC mains. Extra-low-voltage parts must stay isolated from mains." % [id, hit[id]])
		if _mains_time[id] > 0.15:
			inst.model.fail("destroyed", "Destroyed by mains voltage")
	for id in _mains_time.keys():
		if not hit.has(id):
			_mains_time.erase(id)


func _publish_faults() -> void:
	if _pending_faults.size() == faults.size():
		var same := true
		for k in faults.size():
			if faults[k].id != _pending_faults[k].id or faults[k].code != _pending_faults[k].code:
				same = false
				break
		if same:
			faults = _pending_faults
			return
	faults = _pending_faults
	faults_changed.emit()


## Static review of the wiring: what is open, floating or unconnected.
func diagnose() -> Array[Dictionary]:
	if _need_rebuild:
		rebuild()
	var out: Array[Dictionary] = []
	for f in faults:
		out.append(f)
	for inst: ComponentInstance in graph.components.values():
		if inst.def.model == "breadboard" or inst.def.extra.get("optional_pins", false):
			continue
		var open := PackedStringArray()
		for p in inst.def.pins:
			if not graph.is_connected_key(inst.key(p.n)):
				open.append(p.n)
		if open.size() == inst.def.pins.size():
			out.append({"id": inst.id, "sev": 0, "code": "unconnected", "msg": "%s is not connected to anything." % inst.id})
		elif not open.is_empty() and open.size() <= 3:
			out.append({"id": inst.id, "sev": 1, "code": "open_pin", "msg": "%s: terminal %s is open." % [inst.id, ", ".join(open)]})
	var grounded := 0
	for isl in solver.islands:
		if isl.has_source and not isl.explicit_ground:
			out.append({"id": "", "sev": 0, "code": "floating", "msg": "One circuit section has no ground reference; voltages there are only valid between its own nodes."})
		if isl.explicit_ground:
			grounded += 1
	return out


# --- persistence ------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"circuit": graph.to_dict(), "env": env.to_dict()}


func from_dict(d: Dictionary) -> PackedStringArray:
	env.from_dict(d.get("env", {}))
	var problems := graph.from_dict(d.get("circuit", {}))
	request_rebuild()
	return problems
