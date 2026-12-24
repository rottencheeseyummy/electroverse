class_name WaveformCapture
extends RefCounted
## Runs a true-time transient of the live circuit for the oscilloscope and AC
## meter. The run is spread over several frames; the real-time state of the
## circuit is saved before and restored after every chunk.

const SAMPLES := 320

var samples := SAMPLES
var running := false
var done := false
var window := 0.01
var pairs: Array = []                ## [[key_a, key_b], ...]
var data: Array[PackedFloat32Array] = []
var error := ""
var _step := 0
var _t := 0.0
var _dyn: Array = []
var _volt := PackedFloat64Array()
var _sim: CircuitSimulation
var _elements: Array[CircuitElement] = []


## True when the circuit contains periodic sources worth a dedicated capture.
static func has_fast_signal(sim: CircuitSimulation) -> bool:
	if sim.builder == null:
		return false
	for e in sim.builder.elements:
		if e.enabled and not e.wave.is_empty():
			return true
	return false


func start(sim: CircuitSimulation, p_window: float, p_pairs: Array) -> void:
	_sim = sim
	window = p_window
	pairs = p_pairs
	data = []
	for k in pairs.size():
		var d := PackedFloat32Array()
		d.resize(samples)
		data.append(d)
	_step = 0
	_t = 0.0
	error = ""
	sim.ensure_solved()
	_elements = sim.builder.elements
	_dyn = _snapshot()
	_volt = sim.solver.voltages.duplicate()
	running = true
	done = false


func _snapshot() -> Array:
	var out := []
	for e in _elements:
		out.append(e.save_dynamic())
	return out


func _restore(s: Array) -> void:
	for k in _elements.size():
		_elements[k].load_dynamic(s[k])


## Runs up to [param budget_usec] of work. Returns true when finished.
func advance(budget_usec: int) -> bool:
	if not running:
		return done
	if _sim.builder == null or _sim.builder.elements != _elements:
		running = false
		error = "Circuit changed during the sweep"
		return true
	var rt_dyn := _snapshot()
	var rt_volt := _sim.solver.voltages.duplicate()
	_restore(_dyn)
	_sim.solver.voltages = _volt
	var nodes := []
	for pr in pairs:
		nodes.append([_sim.node_index(pr[0]) if pr[0] != "" else -1, _sim.node_index(pr[1]) if pr[1] != "" else -1])
	var t0 := Time.get_ticks_usec()
	var h := window / samples
	while _step < samples:
		_t += h
		_sim.solver.solve(h, _t)
		for k in nodes.size():
			var v := _sim.solver.voltages
			if nodes[k][0] >= 0 and nodes[k][1] >= 0:
				data[k][_step] = v[nodes[k][0]] - v[nodes[k][1]]
		_step += 1
		if Time.get_ticks_usec() - t0 > budget_usec:
			break
	_dyn = _snapshot()
	_volt = _sim.solver.voltages.duplicate()
	_restore(rt_dyn)
	_sim.solver.voltages = rt_volt
	for isl in _sim.solver.islands:
		isl.active = true
	if _step >= samples:
		running = false
		done = true
	return done


## Statistics of a finished trace: vpp, mean, rms, frequency (0 when aperiodic).
static func analyse(d: PackedFloat32Array, span: float) -> Dictionary:
	if d.is_empty():
		return {"vpp": 0.0, "mean": 0.0, "rms": 0.0, "freq": 0.0, "min": 0.0, "max": 0.0, "duty": 0.0}
	var lo := INF
	var hi := -INF
	var mean := 0.0
	for v in d:
		lo = minf(lo, v)
		hi = maxf(hi, v)
		mean += v
	mean /= d.size()
	var mid := (lo + hi) * 0.5
	var hyst := (hi - lo) * 0.1
	var crossings: Array[float] = []
	var armed := false
	var high := 0
	for k in d.size():
		if d[k] > mid:
			high += 1
		if d[k] < mid - hyst:
			armed = true
		elif armed and d[k] > mid + hyst:
			armed = false
			crossings.append(k)
	var freq := 0.0
	if crossings.size() >= 2 and hi - lo > 1e-3:
		var periods := crossings.size() - 1
		freq = periods / ((crossings[-1] - crossings[0]) * span / d.size())
	# RMS over whole periods when the signal is periodic
	var from := 0
	var to := d.size()
	if crossings.size() >= 2:
		from = int(crossings[0])
		to = int(crossings[-1])
	var acc := 0.0
	var acm := 0.0
	for k in range(from, to):
		acc += d[k] * d[k]
		acm += d[k]
	var cnt := maxi(to - from, 1)
	var m2 := acm / cnt
	return {"vpp": hi - lo, "mean": m2, "rms": sqrt(acc / cnt), "ac_rms": sqrt(maxf(acc / cnt - m2 * m2, 0.0)),
		"freq": freq, "min": lo, "max": hi, "duty": float(high) / d.size()}
