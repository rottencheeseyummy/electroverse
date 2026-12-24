class_name PhasorSolver
extends RefCounted
## Sinusoidal steady-state (phasor) nodal analysis for the mains / three-phase
## side of the simulator. Complex admittances are solved as a 2n real system:
##   | G -B | |Vre|   |Ire|
##   | B  G | |Vim| = |Iim|
## Sources are Norton equivalents, so no branch currents are needed.

const K := CircuitElement.Kind

var v_re := PackedFloat64Array()
var v_im := PackedFloat64Array()
var live := PackedByteArray()        ## 1 when the node belongs to an energised-capable island
var ok := true
var _islands: Array = []             ## [{nodes, elements, ref}]
var _local := PackedInt32Array()


func prepare(elements: Array[CircuitElement], node_count: int) -> void:
	v_re.resize(node_count)
	v_im.resize(node_count)
	live.resize(node_count)
	_local.resize(node_count)
	v_re.fill(0.0)
	v_im.fill(0.0)
	live.fill(0)
	_local.fill(-1)
	_islands = []
	var els: Array[CircuitElement] = []
	var any_source := false
	for e in elements:
		if e.domain == CircuitElement.Domain.DC:
			continue
		els.append(e)
		if e.kind == K.AC_SOURCE:
			any_source = true
	if not any_source:
		for e in els:
			e.v_rms = 0.0
			e.i_rms = 0.0
		return
	var parent := PackedInt32Array()
	parent.resize(node_count)
	for k in node_count:
		parent[k] = k
	for e in els:
		MnaSolver._union(parent, e.a, e.b)
	var by_root := {}
	for e in els:
		var root := MnaSolver._find(parent, e.a)
		if not by_root.has(root):
			by_root[root] = {"nodes": PackedInt32Array(), "elements": [], "ref": -1, "src": false}
		var isl: Dictionary = by_root[root]
		isl.elements.append(e)
		if e.kind == K.AC_SOURCE:
			isl.src = true
			if isl.ref < 0:
				isl.ref = e.b
		for nd in [e.a, e.b]:
			if _local[nd] == -1:
				_local[nd] = -2
				isl.nodes.append(nd)
	for isl in by_root.values():
		if not isl.src:
			for e in isl.elements:
				e.v_rms = 0.0
				e.i_rms = 0.0
			continue
		var idx := 0
		for nd in isl.nodes:
			live[nd] = 1
			if nd == isl.ref:
				_local[nd] = -1
			else:
				_local[nd] = idx
				idx += 1
		_islands.append(isl)


func has_network() -> bool:
	return not _islands.is_empty()


func solve() -> bool:
	ok = true
	for isl in _islands:
		var n: int = isl.nodes.size() - 1
		if n <= 0:
			continue
		var m := LinearSolver.zeros(2 * n)
		for k in 2 * n:
			m[k][k] = 1e-9
		for e: CircuitElement in isl.elements:
			if e.domain == CircuitElement.Domain.AC:
				e.changed = false
			if not e.enabled:
				continue
			var y := _admittance(e)
			_stamp_y(m, n, e.a, e.b, y.x, y.y)
			if e.kind == K.AC_SOURCE:
				var ph := deg_to_rad(e.phase)
				var ire := e.value * cos(ph) * y.x - e.value * sin(ph) * y.y
				var iim := e.value * cos(ph) * y.y + e.value * sin(ph) * y.x
				var i1 := _local[e.a]
				var i2 := _local[e.b]
				if i1 >= 0:
					m[i1][2 * n] += ire
					m[i1 + n][2 * n] += iim
				if i2 >= 0:
					m[i2][2 * n] -= ire
					m[i2 + n][2 * n] -= iim
		var x := LinearSolver.solve(m, 2 * n)
		if x.is_empty():
			ok = false
			for nd in isl.nodes:
				v_re[nd] = 0.0
				v_im[nd] = 0.0
			continue
		for nd in isl.nodes:
			var li := _local[nd]
			v_re[nd] = x[li] if li >= 0 else 0.0
			v_im[nd] = x[li + n] if li >= 0 else 0.0
		for e: CircuitElement in isl.elements:
			var dvr := v_re[e.a] - v_re[e.b]
			var dvi := v_im[e.a] - v_im[e.b]
			e.v_rms = sqrt(dvr * dvr + dvi * dvi)
			if e.domain == CircuitElement.Domain.AC:
				e.v = dvr
				e.v_im = dvi
			if not e.enabled:
				e.i_rms = 0.0
				if e.domain == CircuitElement.Domain.AC:
					e.i = 0.0
					e.i_im = 0.0
				continue
			if e.kind == K.AC_SOURCE:
				var ph := deg_to_rad(e.phase)
				dvr -= e.value * cos(ph)
				dvi -= e.value * sin(ph)
			var y := _admittance(e)
			var ir := dvr * y.x - dvi * y.y
			var ii := dvr * y.y + dvi * y.x
			e.i_rms = sqrt(ir * ir + ii * ii)
			if e.domain == CircuitElement.Domain.AC:
				e.i = ir
				e.i_im = ii
	return ok


func node_rms(p: int, q: int) -> float:
	var dr := v_re[p] - v_re[q]
	var di := v_im[p] - v_im[q]
	return sqrt(dr * dr + di * di)


func _admittance(e: CircuitElement) -> Vector2:
	var rr := e.value if e.kind == K.RESISTOR else e.r
	var xx := e.x if e.kind == K.AC_LOAD else 0.0
	rr = maxf(rr, 1e-4) if xx == 0.0 else rr
	var d := rr * rr + xx * xx
	return Vector2(rr / d, -xx / d)


func _stamp_y(m: Array, n: int, n1: int, n2: int, g: float, b: float) -> void:
	var i1 := _local[n1]
	var i2 := _local[n2]
	for pr in [[i1, i1, 1.0], [i2, i2, 1.0], [i1, i2, -1.0], [i2, i1, -1.0]]:
		var r: int = pr[0]
		var c: int = pr[1]
		if r < 0 or c < 0:
			continue
		var s: float = pr[2]
		m[r][c] += s * g
		m[r + n][c + n] += s * g
		m[r][c + n] -= s * b
		m[r + n][c] += s * b
