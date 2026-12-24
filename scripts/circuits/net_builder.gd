class_name NetBuilder
extends RefCounted
## Translates component models into solver primitives. One builder is created
## per topology rebuild; models keep references to the primitives they created
## and only change element values afterwards.

const K := CircuitElement.Kind

var elements: Array[CircuitElement] = []
var node_count := 0
var ground_nodes := PackedInt32Array()
var _graph: CircuitGraph
var _node_of := {}                   ## net root key -> node index
var _internal := {}
var _inst: ComponentInstance


func _init(graph: CircuitGraph) -> void:
	_graph = graph


func begin(inst: ComponentInstance) -> void:
	_inst = inst


## Node index of a terminal of the current component.
func node(pin: String) -> int:
	return node_of_key(_inst.key(pin))


func node_of_key(k: String) -> int:
	var root := _graph.net_root(k)
	if not _node_of.has(root):
		_node_of[root] = node_count
		node_count += 1
	return _node_of[root]


func has_node(k: String) -> bool:
	return _node_of.has(_graph.net_root(k))


func internal(tag: String) -> int:
	var k := _inst.id + "#" + tag
	if not _internal.has(k):
		_internal[k] = node_count
		node_count += 1
	return _internal[k]


## True when at least one wire or lead is attached to the terminal.
func wired(pin: String) -> bool:
	return _graph.is_connected_key(_inst.key(pin))


func mark_ground(pin: String) -> void:
	ground_nodes.append(node(pin))


func _add(kind: CircuitElement.Kind, a: int, b: int, value: float, c := -1) -> CircuitElement:
	var e := CircuitElement.new()
	e.kind = kind
	e.a = a
	e.b = b
	e.c = c
	e.value = value
	e.owner_id = _inst.id if _inst else ""
	elements.append(e)
	return e


func resistor(a: int, b: int, ohms: float) -> CircuitElement:
	return _add(K.RESISTOR, a, b, maxf(ohms, 1e-6))


## A resistor that exists in both the DC and the mains (phasor) network, used
## for contacts, breakers, fuses, terminal strips and incandescent loads.
func any_resistor(a: int, b: int, ohms: float) -> CircuitElement:
	var e := resistor(a, b, ohms)
	e.domain = CircuitElement.Domain.ANY
	return e


func contact(a: int, b: int, closed: bool, ohms := 0.02) -> CircuitElement:
	var e := any_resistor(a, b, ohms)
	e.enabled = closed
	return e


func ideal_source(a: int, b: int, volts: float) -> CircuitElement:
	return _add(K.VSOURCE, a, b, volts)


func source(a: int, b: int, volts: float, r: float) -> CircuitElement:
	var e := _add(K.VSOURCE_R, a, b, volts)
	e.r = r
	return e


func current_source(a: int, b: int, amps: float) -> CircuitElement:
	return _add(K.ISOURCE, a, b, amps)


func limited_source(a: int, b: int, volts: float, ilim: float, r := 0.005) -> CircuitElement:
	var e := _add(K.LIMITED_SOURCE, a, b, volts)
	e.r = r
	e.i_limit = ilim
	return e


func capacitor(a: int, b: int, farads: float, v0 := 0.0) -> CircuitElement:
	var e := _add(K.CAPACITOR, a, b, farads)
	e.v_prev = v0
	return e


func inductor(a: int, b: int, henries: float, i0 := 0.0) -> CircuitElement:
	var e := _add(K.INDUCTOR, a, b, henries)
	e.i_prev = i0
	return e


## Diode calibrated so that it drops vf at current i_at with ideality n.
func diode(a: int, b: int, vf: float, i_at: float, n: float, vz := 0.0) -> CircuitElement:
	var e := _add(K.DIODE, a, b, 0.0)
	e.n_ideality = n
	e.i_sat = i_at / (exp(vf / (n * CircuitElement.VT)) - 1.0)
	e.v_breakdown = vz
	return e


func bjt(collector: int, base: int, emitter: int, npn: bool, beta: float) -> CircuitElement:
	var e := _add(K.BJT, collector, base, 0.0, emitter)
	e.polarity = 1.0 if npn else -1.0
	e.beta_f = beta
	return e


func mosfet(drain: int, gate: int, src: int, nmos: bool, vth: float, k: float) -> CircuitElement:
	var e := _add(K.MOSFET, drain, gate, 0.0, src)
	e.polarity = 1.0 if nmos else -1.0
	e.v_threshold = vth
	e.k_gain = k
	return e


func regulator(vin: int, vout: int, gnd: int, vset: float, mode: CircuitElement.RegMode, dropout: float, ilim: float) -> CircuitElement:
	var e := _add(K.REGULATOR, vin, vout, vset, gnd)
	e.reg_mode = mode
	e.v_dropout = dropout
	e.i_limit = ilim
	e.r = 0.03
	return e


func ac_source(a: int, b: int, vrms: float, phase_deg: float, r := 0.05) -> CircuitElement:
	var e := _add(K.AC_SOURCE, a, b, vrms)
	e.phase = phase_deg
	e.r = r
	e.domain = CircuitElement.Domain.AC
	return e


func ac_load(a: int, b: int, r: float, x: float) -> CircuitElement:
	var e := _add(K.AC_LOAD, a, b, 0.0)
	e.r = r
	e.x = x
	e.domain = CircuitElement.Domain.AC
	return e
