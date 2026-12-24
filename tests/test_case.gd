class_name TestCase
extends RefCounted
## Minimal assertion helper. Suites extend this and define test_* methods.

var passed := 0
var failures: Array[String] = []
var current := ""
var scene_tree: SceneTree


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failures.append("%s: %s" % [current, msg])


func near(actual: float, expected: float, tol: float, msg: String) -> void:
	check(absf(actual - expected) <= tol, "%s - expected %s ±%s, got %s" % [msg, expected, tol, actual])


func equal(actual: Variant, expected: Variant, msg: String) -> void:
	check(actual == expected, "%s - expected '%s', got '%s'" % [msg, expected, actual])


func sim_new() -> CircuitSimulation:
	return CircuitSimulation.new(CircuitGraph.new())


func run_for(sim: CircuitSimulation, seconds: float, dt := 1.0 / 60.0) -> void:
	for k in roundi(seconds / dt):
		if sim.network:
			sim.network.tick(dt)
		sim.tick(dt)


## Adds parts given as {id: [type, params]} and connections [[a, b], ...].
func wire_up(sim: CircuitSimulation, parts: Dictionary, conns: Array) -> void:
	for id: String in parts:
		var d: Array = parts[id]
		if sim.graph.add_component(d[0], id, d[1] if d.size() > 1 else {}) == null:
			check(false, "component %s could not be created" % id)
	for c in conns:
		var why := sim.graph.why_not_connect(c[0], c[1])
		if why != "":
			check(false, "connect %s - %s: %s" % [c[0], c[1], why])
		sim.graph.connect_terminals(c[0], c[1])
