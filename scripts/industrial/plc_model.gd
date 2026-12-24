class_name PlcModel
extends PoweredModel
## Compact PLC: 8 digital inputs (24 V, sinking to 1M), 6 relay outputs in two
## groups (1L: Q0-Q2, 2L: Q3-Q5). Scan: read inputs, solve ladder, write outputs.

signal scanned

const INPUT_OHMS := 4700.0
var program := LadderProgram.new()
var running := false
var inputs: Array[CircuitElement] = []
var outputs: Array[CircuitElement] = []
var in_state := {}
var out_state := {}


func setup() -> void:
	program = LadderProgram.from_dict(inst.state.get("program", {}))


func after_load() -> void:
	setup()
	running = inst.state.get("run", false)


func before_save() -> void:
	inst.state["program"] = program.to_dict()
	inst.state["run"] = running


func build_module(b: NetBuilder) -> void:
	inputs.clear()
	outputs.clear()
	for k in 8:
		inputs.append(b.resistor(b.node("I%d" % k), b.node("1M"), INPUT_OHMS))
	for k in 6:
		outputs.append(b.contact(b.node("1L" if k < 3 else "2L"), b.node("Q%d" % k), out_state.get("Q%d" % k, false)))


## Downloads a program. Returns validation messages; errors do not start it.
func load_program(p: LadderProgram) -> Array[Dictionary]:
	var issues := p.validate()
	program = LadderProgram.from_dict(p.to_dict())
	inst.state["program"] = program.to_dict()
	program.reset_memory()
	return issues


func set_control(cname: String, value: Variant) -> void:
	if cname == "run":
		running = bool(value)
		inst.state["run"] = running
		if running:
			program.reset_memory()


func get_control(_cname: String) -> Variant:
	return running


func module_tick(dt: float) -> void:
	for k in 8:
		# IEC 61131-2 type 1: logic 1 above 15 V
		in_state["I%d" % k] = powered and absf(inputs[k].v) > 15.0
	var q := {}
	if powered and running:
		q = program.scan(in_state, dt)
	for k in 6:
		var on: bool = q.get("Q%d" % k, false)
		if out_state.get("Q%d" % k, false) != on:
			out_state["Q%d" % k] = on
			outputs[k].set_enabled(on)
			sim.event.emit(inst.id, "relay")
	if powered and running:
		scanned.emit()


func readouts() -> Array:
	var i := ""
	var o := ""
	for k in 8:
		i += "1" if in_state.get("I%d" % k, false) else "0"
	for k in 6:
		o += "1" if out_state.get("Q%d" % k, false) else "0"
	return supply_readout() + [["Mode", "RUN" if running else "STOP"], ["Inputs I0-I7", i], ["Outputs Q0-Q5", o], ["Program", "%d rungs" % program.rungs.size()]]


func visual() -> Dictionary:
	return {"power": powered, "run": running and powered, "in": in_state, "out": out_state}
