class_name MnaSolver
extends RefCounted
## Modified Nodal Analysis for DC operating points and backward-Euler transients.
##
## The network is split into islands (sets of nodes joined by at least one
## element). Every island gets its own reference node, so a circuit without an
## explicit ground is still solvable and is only reported as floating.
## Nonlinear devices are linearised with Newton-Raphson and junction limiting.
## See docs/CIRCUIT_SOLVER.md for the mathematics.

enum Status { OK, EMPTY, SINGULAR, NO_CONVERGENCE }

const MAX_ITER := 120
const ABS_TOL := 1e-6
const REL_TOL := 1e-4
const K := CircuitElement.Kind

class Island:
	extends RefCounted
	var nodes: PackedInt32Array = []
	var elements: Array[CircuitElement] = []
	var nonlinear: Array[CircuitElement] = []
	var reactive: Array[CircuitElement] = []
	var ideal: Array[CircuitElement] = []
	var waves := false
	var ref_node := -1
	var explicit_ground := false
	var has_source := false
	var active := true          ## must be solved on the next call
	var status := Status.OK
	var iterations := 0
	var residual_change := 0.0  ## largest reactive state change of last step

var islands: Array[Island] = []
var voltages := PackedFloat64Array()
var status := Status.EMPTY
var _elements: Array[CircuitElement] = []
var _local := PackedInt32Array()
var solve_count := 0           ## statistics for the profiler overlay


## Partition the network. Must be called whenever connectivity changes.
func prepare(elements: Array[CircuitElement], node_count: int, ground_nodes: PackedInt32Array) -> void:
	_elements = []
	for e in elements:
		if e.domain != CircuitElement.Domain.AC:
			_elements.append(e)
	var old := voltages
	voltages = PackedFloat64Array()
	voltages.resize(node_count)
	if old.size() == node_count:
		voltages = old
	_local.resize(node_count)
	_local.fill(-1)
	islands = []
	var parent := PackedInt32Array()
	parent.resize(node_count)
	for k in node_count:
		parent[k] = k
	for e in _elements:
		_union(parent, e.a, e.b)
		if e.c >= 0:
			_union(parent, e.a, e.c)
	var by_root := {}
	for e in _elements:
		var root := _find(parent, e.a)
		if not by_root.has(root):
			var isl := Island.new()
			by_root[root] = isl
			islands.append(isl)
		var island: Island = by_root[root]
		island.elements.append(e)
		if e.is_nonlinear():
			island.nonlinear.append(e)
		if e.is_reactive():
			island.reactive.append(e)
		if e.kind == K.VSOURCE:
			island.ideal.append(e)
		if e.kind == K.VSOURCE or e.kind == K.VSOURCE_R or e.kind == K.ISOURCE or e.kind == K.LIMITED_SOURCE:
			island.has_source = true
		for nd in [e.a, e.b, e.c]:
			if nd >= 0 and _local[nd] == -1:
				_local[nd] = -2
				island.nodes.append(nd)
	for isl in islands:
		for g in ground_nodes:
			if isl.nodes.has(g):
				isl.ref_node = g
				isl.explicit_ground = true
				break
		if isl.ref_node < 0:
			for e in isl.elements:
				if e.kind == K.VSOURCE or e.kind == K.VSOURCE_R or e.kind == K.LIMITED_SOURCE:
					isl.ref_node = e.b
					break
		if isl.ref_node < 0:
			isl.ref_node = isl.nodes[0]
		var idx := 0
		for nd in isl.nodes:
			if nd == isl.ref_node:
				_local[nd] = -1
			else:
				_local[nd] = idx
				idx += 1
		# refs are stored as -1; reset sentinel
	status = Status.EMPTY if islands.is_empty() else Status.OK


static func _find(parent: PackedInt32Array, k: int) -> int:
	while parent[k] != k:
		parent[k] = parent[parent[k]]
		k = parent[k]
	return k


static func _union(parent: PackedInt32Array, p: int, q: int) -> void:
	var rp := _find(parent, p)
	var rq := _find(parent, q)
	if rp != rq:
		parent[rp] = rq


## Advance the network by [param h] seconds. h <= 0 computes the DC operating
## point (capacitors open, inductors shorted). Only islands that changed or
## contain live dynamics are solved again.
func solve(h: float, t: float = 0.0, force := false) -> Status:
	var worst := Status.OK if not islands.is_empty() else Status.EMPTY
	for isl in islands:
		var need := force or isl.active
		var has_wave := false
		for e in isl.elements:
			if e.changed:
				need = true
			if not e.wave.is_empty():
				has_wave = true
		isl.waves = has_wave
		if has_wave:
			need = true
			for e in isl.elements:
				if not e.wave.is_empty():
					e.value = e.wave_at(t)
		if need:
			_solve_island(isl, h)
			solve_count += 1
		if isl.status > worst:
			worst = isl.status
	status = worst
	return worst


func any_active() -> bool:
	for isl in islands:
		if isl.active or isl.waves:
			return true
		for e in isl.elements:
			if e.changed:
				return true
	return false


func _solve_island(isl: Island, h: float) -> void:
	var nn := isl.nodes.size() - 1
	var n := nn + isl.ideal.size()
	for e in isl.elements:
		e.changed = false
	if n <= 0:
		_update_modes(isl, PackedFloat64Array())     # a directly shorted supply still limits
		isl.status = Status.OK
		isl.active = false
		_store_results(isl, h)
		return
	var base := LinearSolver.zeros(n)
	for k in nn:
		base[k][k] = CircuitElement.GMIN
	var bi := nn
	for e in isl.elements:
		if e.enabled:
			_stamp_linear(base, n, e, h)
	for e in isl.ideal:
		_stamp_ideal(base, n, bi, e)
		bi += 1
	var x := PackedFloat64Array()
	var ok := false
	if isl.nonlinear.is_empty():
		x = LinearSolver.solve(base, n)
		isl.iterations = 1
		ok = not x.is_empty()
		isl.status = Status.OK if ok else Status.SINGULAR
	else:
		for gshunt: float in [0.0, 1e-3, 1e-6]:
			x = _newton(isl, base, n, nn, gshunt)
			if isl.status == Status.OK and gshunt == 0.0:
				break
			_seed_voltages(isl, x if isl.status == Status.OK else PackedFloat64Array())
			if isl.status == Status.OK and gshunt == 1e-6:
				# shunt-stepped solution used as a starting point for the true system
				x = _newton(isl, base, n, nn, 0.0)
		ok = isl.status == Status.OK
	if not ok:
		for nd in isl.nodes:
			voltages[nd] = 0.0
		for e in isl.elements:
			e.v = 0.0
			e.i = 0.0
			e.p = 0.0
			e.ib = 0.0
			e._v1 = 0.0
			e._v2 = 0.0
		isl.active = false
		return
	for nd in isl.nodes:
		var li := _local[nd]
		voltages[nd] = x[li] if li >= 0 else 0.0
	bi = nn
	for e in isl.ideal:
		e.i = x[bi]
		bi += 1
	_store_results(isl, h)
	isl.active = not isl.reactive.is_empty() and isl.residual_change > 1e-7


func _seed_voltages(isl: Island, x: PackedFloat64Array) -> void:
	for nd in isl.nodes:
		var li := _local[nd]
		voltages[nd] = x[li] if li >= 0 and not x.is_empty() else 0.0
	if x.is_empty():
		for e in isl.nonlinear:
			e._v1 = 0.0
			e._v2 = 0.0


func _newton(isl: Island, base: Array, n: int, nn: int, gshunt: float) -> PackedFloat64Array:
	var x := PackedFloat64Array()
	x.resize(n)
	for nd in isl.nodes:
		if _local[nd] >= 0:
			x[_local[nd]] = voltages[nd]
	var flips := 0
	for it in MAX_ITER:
		var m := LinearSolver.copy(base)
		if gshunt > 0.0:
			for k in nn:
				m[k][k] += gshunt
		var limited := false
		for e in isl.nonlinear:
			if e.enabled and _stamp_nonlinear(m, n, e, x):
				limited = true
		var nx := LinearSolver.solve(m, n)
		if nx.is_empty():
			isl.status = Status.SINGULAR
			return nx
		var converged := not limited
		for k in nn:
			if absf(nx[k] - x[k]) > ABS_TOL + REL_TOL * maxf(absf(nx[k]), absf(x[k])) * 0.01:
				converged = false
				break
		# damp very large jumps, they only appear far from the solution
		if it > 40:
			for k in nn:
				nx[k] = x[k] + clampf(nx[k] - x[k], -2.0, 2.0)
		x = nx
		isl.iterations = it + 1
		if converged and _update_modes(isl, x):
			flips += 1
			converged = false
			if flips > 24:
				break
		if converged:
			isl.status = Status.OK
			return x
	isl.status = Status.NO_CONVERGENCE
	return x


## CV/CC crossover of limited sources and regulators. Returns true if changed.
func _update_modes(isl: Island, x: PackedFloat64Array) -> bool:
	var any := false
	for e in isl.nonlinear:
		if not e.enabled:
			continue
		if e.kind == K.LIMITED_SOURCE:
			var v := _vat(x, e.a) - _vat(x, e.b)
			if not e.cc_mode:
				if (e.value - v) / e.r > e.i_limit * 1.0001:
					e.cc_mode = true
					any = true
			elif v > e.value:
				e.cc_mode = false
				any = true
		elif e.kind == K.REGULATOR:
			var vo := _vat(x, e.b) - _vat(x, e.c)
			var target := _reg_target(e, _vat(x, e.a) - _vat(x, e.c))
			if not e.cc_mode:
				if (target - vo) / e.r > e.i_limit * 1.0001:
					e.cc_mode = true
					any = true
			elif vo > target:
				e.cc_mode = false
				any = true
	return any


func _reg_target(e: CircuitElement, vin: float) -> float:
	match e.reg_mode:
		CircuitElement.RegMode.LINEAR, CircuitElement.RegMode.BUCK:
			return clampf(vin - e.v_dropout, 0.0, e.value)
		_:
			return e.value if vin >= e.v_dropout else maxf(vin - 0.3, 0.0)


func _vat(x: PackedFloat64Array, node: int) -> float:
	var li := _local[node]
	return x[li] if li >= 0 else 0.0


func _g(m: Array, n1: int, n2: int, g: float) -> void:
	var i1 := _local[n1]
	var i2 := _local[n2]
	if i1 >= 0:
		m[i1][i1] += g
	if i2 >= 0:
		m[i2][i2] += g
	if i1 >= 0 and i2 >= 0:
		m[i1][i2] -= g
		m[i2][i1] -= g


## Current [param amps] leaves node n1 and enters node n2.
func _inj(m: Array, n: int, n1: int, n2: int, amps: float) -> void:
	var i1 := _local[n1]
	var i2 := _local[n2]
	if i1 >= 0:
		m[i1][n] -= amps
	if i2 >= 0:
		m[i2][n] += amps


## Transconductance: current gm * (V(cp) - V(cn)) flows n1 -> n2.
func _gm(m: Array, n1: int, n2: int, cp: int, cn: int, gm: float) -> void:
	var i1 := _local[n1]
	var i2 := _local[n2]
	var ip := _local[cp]
	var im := _local[cn]
	if i1 >= 0:
		if ip >= 0:
			m[i1][ip] += gm
		if im >= 0:
			m[i1][im] -= gm
	if i2 >= 0:
		if ip >= 0:
			m[i2][ip] -= gm
		if im >= 0:
			m[i2][im] += gm


func _stamp_linear(m: Array, n: int, e: CircuitElement, h: float) -> void:
	match e.kind:
		K.RESISTOR:
			_g(m, e.a, e.b, 1.0 / maxf(e.value, 1e-6))
		K.VSOURCE_R:
			var g := 1.0 / maxf(e.r, 1e-6)
			_g(m, e.a, e.b, g)
			_inj(m, n, e.b, e.a, e.value * g)
		K.ISOURCE:
			_inj(m, n, e.a, e.b, e.value)
		K.CAPACITOR:
			if h > 0.0:
				var g := e.value / h
				_g(m, e.a, e.b, g)
				_inj(m, n, e.b, e.a, g * e.v_prev)
		K.INDUCTOR:
			if h > 0.0:
				_g(m, e.a, e.b, h / e.value)
				_inj(m, n, e.a, e.b, e.i_prev)
			else:
				_g(m, e.a, e.b, 1e4)


func _stamp_ideal(m: Array, n: int, bi: int, e: CircuitElement) -> void:
	var i1 := _local[e.a]
	var i2 := _local[e.b]
	if not e.enabled:
		m[bi][bi] = 1.0
		return
	if i1 >= 0:
		m[i1][bi] += 1.0
		m[bi][i1] += 1.0
	if i2 >= 0:
		m[i2][bi] -= 1.0
		m[bi][i2] -= 1.0
	m[bi][n] = e.value


## Classic SPICE junction voltage limiting.
static func _pnjlim(vnew: float, vold: float, vt: float, vcrit: float) -> float:
	if vnew > vcrit and absf(vnew - vold) > 2.0 * vt:
		if vold > 0.0:
			var arg := 1.0 + (vnew - vold) / vt
			return vold + vt * log(arg) if arg > 0.0 else vcrit
		return vt * log(maxf(vnew / vt, 1e-30))
	return vnew


## Stamps the linearised companion model. Returns true if limiting was applied.
func _stamp_nonlinear(m: Array, n: int, e: CircuitElement, x: PackedFloat64Array) -> bool:
	var limited := false
	match e.kind:
		K.DIODE:
			var nvt := e.n_ideality * CircuitElement.VT
			var vcrit := nvt * log(nvt / (1.41421356 * e.i_sat))
			var vd := _vat(x, e.a) - _vat(x, e.b)
			var gd: float
			var id: float
			if e.v_breakdown > 0.0 and vd < -e.v_breakdown * 0.5:
				# reverse breakdown: exponential mirrored around -Vz
				var nz := CircuitElement.VT
				var iz := 1e-3
				var u := -(vd + e.v_breakdown)
				var uold := -(e._v1 + e.v_breakdown)
				var ul := _pnjlim(u, uold, nz, 0.12)
				if absf(ul - u) > 1e-9:
					limited = true
				ul = minf(ul, 0.6)
				vd = -(ul + e.v_breakdown)
				var ex := exp(clampf(ul / nz, -60.0, 60.0))
				id = -iz * ex - e.i_sat
				gd = iz * ex / nz + CircuitElement.GMIN
			else:
				var vl := _pnjlim(vd, e._v1, nvt, vcrit)
				if absf(vl - vd) > 1e-9:
					limited = true
				vd = vl
				var ex := exp(clampf(vd / nvt, -80.0, 80.0))
				id = e.i_sat * (ex - 1.0)
				gd = e.i_sat * ex / nvt + CircuitElement.GMIN
			e._v1 = vd
			_g(m, e.a, e.b, gd)
			_inj(m, n, e.a, e.b, id - gd * vd)
		K.BJT:
			var s := e.polarity
			var vt := CircuitElement.VT
			var vcrit := vt * log(vt / (1.41421356 * e.i_sat))
			var vbe0 := s * (_vat(x, e.b) - _vat(x, e.c))
			var vbc0 := s * (_vat(x, e.b) - _vat(x, e.a))
			var vbe := _pnjlim(vbe0, e._v1, vt, vcrit)
			var vbc := _pnjlim(vbc0, e._v2, vt, vcrit)
			if absf(vbe - vbe0) > 1e-9 or absf(vbc - vbc0) > 1e-9:
				limited = true
			e._v1 = vbe
			e._v2 = vbc
			var ef := exp(clampf(vbe / vt, -80.0, 80.0))
			var er := exp(clampf(vbc / vt, -80.0, 80.0))
			var gf := e.i_sat * ef / vt + CircuitElement.GMIN
			var gr := e.i_sat * er / vt + CircuitElement.GMIN
			var ict := e.i_sat * (ef - er)
			var ibe := e.i_sat * (ef - 1.0) / e.beta_f
			var ibc := e.i_sat * (er - 1.0) / e.beta_r
			# base-emitter and base-collector diodes
			_g(m, e.b, e.c, gf / e.beta_f)
			_g(m, e.b, e.a, gr / e.beta_r)
			_inj(m, n, e.b, e.c, s * (ibe - gf / e.beta_f * vbe))
			_inj(m, n, e.b, e.a, s * (ibc - gr / e.beta_r * vbc))
			# transport current collector -> emitter
			_gm(m, e.a, e.c, e.b, e.c, gf)
			_gm(m, e.a, e.c, e.b, e.a, -gr)
			_inj(m, n, e.a, e.c, s * (ict - gf * vbe + gr * vbc))
		K.MOSFET:
			var s := e.polarity
			var vd := s * _vat(x, e.a)
			var vg := s * _vat(x, e.b)
			var vs := s * _vat(x, e.c)
			var dn := e.a
			var sn := e.c
			if vd < vs:
				var tmp := vd
				vd = vs
				vs = tmp
				dn = e.c
				sn = e.a
			var vgs := vg - vs
			var vds := vd - vs
			# limit gate drive change between iterations
			if absf(vgs - e._v1) > 2.0:
				vgs = e._v1 + clampf(vgs - e._v1, -2.0, 2.0)
				limited = true
			e._v1 = vgs
			var vov := vgs - e.v_threshold
			var id := 0.0
			var gmv := 0.0
			var gds := 1e-9
			if vov > 0.0:
				if vds < vov:
					id = e.k_gain * (2.0 * vov * vds - vds * vds)
					gmv = e.k_gain * 2.0 * vds
					gds += e.k_gain * 2.0 * (vov - vds)
				else:
					id = e.k_gain * vov * vov
					gmv = e.k_gain * 2.0 * vov
			_g(m, dn, sn, gds)
			_gm(m, dn, sn, e.b, sn, gmv)
			_inj(m, n, dn, sn, s * (id - gmv * vgs - (gds - 1e-9) * vds))
		K.LIMITED_SOURCE:
			if e.cc_mode:
				_inj(m, n, e.b, e.a, e.i_limit)
				_g(m, e.a, e.b, 1e-9)
			else:
				var g := 1.0 / e.r
				_g(m, e.a, e.b, g)
				_inj(m, n, e.b, e.a, e.value * g)
		K.REGULATOR:
			var vin := _vat(x, e.a) - _vat(x, e.c)
			var vout := _vat(x, e.b) - _vat(x, e.c)
			var g := 1.0 / e.r
			var follow := false
			if e.reg_mode == CircuitElement.RegMode.BOOST:
				follow = vin < e.v_dropout and vin > 0.3
			else:
				follow = vin - e.v_dropout < e.value and vin > e.v_dropout
			var drop := 0.3 if e.reg_mode == CircuitElement.RegMode.BOOST else e.v_dropout
			var io := 0.0
			var conducts := true
			var target := _reg_target(e, vin)
			# input current mirrors the output current (scaled for switchers)
			var ratio := 1.0
			if e.reg_mode != CircuitElement.RegMode.LINEAR and vin > 0.5:
				ratio = maxf(vout, 0.0) / (vin * e.efficiency)
			if e.cc_mode:
				io = e.i_limit
				_inj(m, n, e.a, e.c, io * ratio)
				_inj(m, n, e.c, e.b, io)
				_g(m, e.b, e.c, 1e-9)
			else:
				# a regulator only sources current, it never sinks it
				if vout > target + 1e-6:
					conducts = false
					_g(m, e.b, e.c, 1e-6)
				else:
					io = (target - vout) * g
					_g(m, e.b, e.c, g)
					if follow:
						_gm(m, e.c, e.b, e.a, e.c, g)
						_inj(m, n, e.c, e.b, -drop * g)
					else:
						_inj(m, n, e.c, e.b, target * g)
			if conducts and not e.cc_mode:
				_gm(m, e.a, e.c, e.b, e.c, -ratio * g)
				if follow:
					_gm(m, e.a, e.c, e.a, e.c, ratio * g)
					_inj(m, n, e.a, e.c, -ratio * g * drop)
				else:
					_inj(m, n, e.a, e.c, ratio * g * target)
			_g(m, e.a, e.c, 1e-4)
			e._v1 = io
	return limited


func _store_results(isl: Island, h: float) -> void:
	var change := 0.0
	for e in isl.elements:
		var va := voltages[e.a]
		var vb := voltages[e.b]
		e.v = va - vb
		if not e.enabled:
			e.i = 0.0
			e.p = 0.0
			e.ib = 0.0
			continue
		match e.kind:
			K.RESISTOR:
				e.i = e.v / maxf(e.value, 1e-6)
			K.VSOURCE_R:
				e.i = (e.v - e.value) / maxf(e.r, 1e-6)
			K.ISOURCE:
				e.i = e.value
			K.CAPACITOR:
				if h > 0.0:
					e.i = e.value * (e.v - e.v_prev) / h
					change = maxf(change, absf(e.v - e.v_prev))
				else:
					e.i = 0.0
				e.v_prev = e.v
			K.INDUCTOR:
				if h > 0.0:
					e.i = e.i_prev + e.v * h / e.value
					change = maxf(change, absf(e.i - e.i_prev))
				else:
					e.i = e.v * 1e4
				e.i_prev = e.i
			K.DIODE:
				var nvt := e.n_ideality * CircuitElement.VT
				if e.v_breakdown > 0.0 and e.v < -e.v_breakdown * 0.5:
					e.i = -1e-3 * exp(clampf(-(e.v + e.v_breakdown) / CircuitElement.VT, -60.0, 60.0))
				else:
					e.i = e.i_sat * (exp(clampf(e.v / nvt, -80.0, 80.0)) - 1.0)
			K.BJT:
				var s := e.polarity
				var vt := CircuitElement.VT
				var ve := voltages[e.c]
				var ef := exp(clampf(s * (vb - ve) / vt, -80.0, 80.0))
				var er := exp(clampf(s * (vb - va) / vt, -80.0, 80.0))
				e.ib = s * (e.i_sat * (ef - 1.0) / e.beta_f + e.i_sat * (er - 1.0) / e.beta_r)
				e.i = s * (e.i_sat * (ef - er) - e.i_sat * (er - 1.0) / e.beta_r)
				e.p = absf((va - ve) * e.i) + absf((vb - ve) * e.ib)
				e.v = va - ve
				continue
			K.MOSFET:
				var s := e.polarity
				var vs := voltages[e.c]
				var vds := s * (va - vs)
				var sgn := 1.0
				var vgs := s * (vb - vs)
				if vds < 0.0:
					sgn = -1.0
					vgs = s * (vb - va)
					vds = -vds
				var vov := vgs - e.v_threshold
				var id := 0.0
				if vov > 0.0:
					id = e.k_gain * (2.0 * vov * vds - vds * vds) if vds < vov else e.k_gain * vov * vov
				e.i = s * sgn * id
				e.v = va - vs
				e.p = absf(e.v * e.i)
				continue
			K.LIMITED_SOURCE:
				e.i = -e.i_limit if e.cc_mode else (e.v - e.value) / e.r
			K.REGULATOR:
				e.i = maxf(e._v1, 0.0)
				var vin := va - voltages[e.c]
				var vo := vb - voltages[e.c]
				var ratio := 1.0
				if e.reg_mode != CircuitElement.RegMode.LINEAR and vin > 0.5:
					ratio = maxf(vo, 0.0) / (vin * e.efficiency)
				e.ib = e.i * ratio
				e.v = vo
				e.p = maxf(vin * e.ib - vo * e.i, 0.0)
				continue
			K.VSOURCE:
				pass
		e.p = e.v * e.i
	isl.residual_change = change
