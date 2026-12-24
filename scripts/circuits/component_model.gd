class_name ComponentModel
extends RefCounted
## Behaviour of one component. Subclasses expand themselves into primitives in
## [method build] and react to solved values in [method on_step]/[method on_tick].

const AMBIENT := 25.0

var inst: ComponentInstance
var sim: CircuitSimulation
var wants_steps := false             ## receive on_step after every solved interval


func setup() -> void:
	pass


func dispose() -> void:
	sim = null


## Create primitives. Called after every topology or structural change.
func build(_b: NetBuilder) -> void:
	pass


## Called after each solved sub-interval of h seconds (for averaging).
func on_step(_h: float) -> void:
	pass


## Called once per simulation tick, after solving.
func on_tick(_dt: float) -> void:
	pass


func on_params_changed(_pname: String) -> void:
	if sim:
		sim.request_rebuild()


func before_save() -> void:
	pass


func after_load() -> void:
	pass


## Player operated a control (button, knob, switch) on the part.
func set_control(_cname: String, _value: Variant) -> void:
	pass


func get_control(_cname: String) -> Variant:
	return null


## Live values for tooltips and inspectors: [[label, text], ...]
func readouts() -> Array:
	return []


## State used by the 3D view and the schematic (brightness, angle, text...).
func visual() -> Dictionary:
	return {}


## First order thermal model. Returns the case temperature in Celsius.
func heat(dt: float, power: float, rth: float, tau: float) -> float:
	var t: float = inst.state.get("temp", AMBIENT)
	var target := AMBIENT + power * rth
	t += (target - t) * (1.0 - exp(-dt / tau))
	if absf(t - AMBIENT) < 0.05 and power < 1e-6:
		inst.state.erase("temp")
		return AMBIENT
	inst.state["temp"] = t
	return t


func warn(code: String, msg: String) -> void:
	if inst.health != ComponentInstance.Health.FAILED:
		inst.health = ComponentInstance.Health.WARNING
		inst.health_msg = msg
	if sim:
		sim.report(inst.id, 1, code, msg)


func fail(code: String, msg: String) -> void:
	if not inst.is_failed():
		inst.fail(msg)
		if sim:
			sim.component_failed.emit(inst.id, msg)
			sim.request_rebuild()
	if sim:
		sim.report(inst.id, 2, code, msg)


func clear_warning() -> void:
	if inst.health == ComponentInstance.Health.WARNING:
		inst.health = ComponentInstance.Health.OK
		inst.health_msg = ""


static func fmt(value: float, unit: String) -> String:
	var m := absf(value)
	if m < 1e-12:
		return "0 " + unit
	for s in [[1e6, "M"], [1e3, "k"], [1.0, ""], [1e-3, "m"], [1e-6, "u"], [1e-9, "n"], [1e-12, "p"]]:
		if m >= float(s[0]) * 0.9995:
			var q := value / float(s[0])
			var dec := 0 if absf(q) >= 100.0 else (1 if absf(q) >= 10.0 else 2)
			return String.num(q, dec) + " " + String(s[1]).replace("u", "µ") + unit
	return "0 " + unit
