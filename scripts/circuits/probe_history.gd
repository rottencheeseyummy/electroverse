class_name ProbeHistory
extends RefCounted
## Ring buffers of node voltages for slow oscilloscope time bases (roll mode)
## and for plots in the Circuit Designer. One sample per simulation tick.

const LENGTH := 1200

var channels := {}      ## name -> {a, b, data: PackedFloat32Array}
var times := PackedFloat64Array()
var head := 0
var count := 0


func watch(channel: String, a: String, b: String) -> void:
	var ch: Dictionary = channels.get(channel, {})
	if ch.get("a", "") == a and ch.get("b", "") == b and not ch.is_empty():
		return
	var data := PackedFloat32Array()
	data.resize(LENGTH)
	channels[channel] = {"a": a, "b": b, "data": data}


func unwatch(channel: String) -> void:
	channels.erase(channel)


func push(sim: CircuitSimulation) -> void:
	if channels.is_empty():
		return
	if times.size() != LENGTH:
		times.resize(LENGTH)
	for nm in channels:
		var ch: Dictionary = channels[nm]
		var v := 0.0
		if ch.a != "" and ch.b != "":
			v = sim.voltage_between(ch.a, ch.b)
		ch.data[head] = v
	times[head] = sim.time
	head = (head + 1) % LENGTH
	count = mini(count + 1, LENGTH)


## Samples of the last [param span] seconds as Vector2(age, volts), oldest first.
func recent(channel: String, span: float, now: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not channels.has(channel):
		return out
	var data: PackedFloat32Array = channels[channel].data
	for k in count:
		var idx := posmod(head - count + k, LENGTH)
		var age := now - times[idx]
		if age <= span:
			out.append(Vector2(span - age, data[idx]))
	return out
