class_name SolderBench
extends RefCounted
## Soldering exercise: a small board with a supply, resistor and LED. Each
## joint has a thermal model (iron, pad, solder) and ends up as a resistance
## in a real circuit, so a cold joint fails electrically and not by decree.
##
## Simplifications: one lumped temperature per joint, solder Sn63Pb37 with a
## sharp melting point, flux expressed as a single 0..1 activity value.

const AMBIENT := 25.0
const MELT := 183.0
const IDEAL := 2.4                   ## mm3 of solder for a full fillet
const BRIDGE := 5.2
const PAD_LIMIT := 330.0             ## adhesive of the copper pad weakens above
const HOT := 250.0
const HOT_TIME := 8.0                ## seconds at soldering temperature a pad tolerates
## joint -> [part that must be in place, position on the board in mm, net label]
const JOINTS := {
	"W+": ["wire_p", Vector2(8, 12), "supply wire"], "R1a": ["R1", Vector2(20, 12), "resistor, left"], "R1b": ["R1", Vector2(30, 12), "resistor, right"],
	"LA": ["LED1", Vector2(41, 12), "LED anode"], "LK": ["LED1", Vector2(43.5, 12), "LED cathode"], "W-": ["wire_n", Vector2(56, 12), "return wire"],
}


class Joint:
	extends RefCounted
	var temp := AMBIENT
	var volume := 0.0                ## molten and wetted solder, mm3
	var cold := 0.0                  ## solder melted on the tip only, not wetted
	var wet := 0.0                   ## 0..1 wetting of pad and lead
	var flux := 0.0
	var damage := 0.0                ## 1 = pad lifted
	var peak := AMBIENT
	var hot := 0.0                   ## seconds above HOT, prolonged heat also loosens the pad

	func molten() -> bool:
		return temp > MELT

	func to_dict() -> Dictionary:
		return {"v": volume, "c": cold, "w": wet, "d": damage, "p": peak, "h": hot}

	func from_dict(d: Dictionary) -> void:
		volume = d.get("v", 0.0)
		cold = d.get("c", 0.0)
		wet = d.get("w", 0.0)
		damage = d.get("d", 0.0)
		peak = d.get("p", AMBIENT)
		hot = d.get("h", 0.0)


var set_temp := 330.0
var tip_temp := AMBIENT
var station_on := false
var tip_clean := 1.0                 ## oxidised tips transfer less heat
var placed := {"R1": false, "LED1": false, "wire_p": false, "wire_n": false}
var led_rot := 0                     ## 0 = anode left (correct), 1 = reversed
var stripped := {"wire_p": 0.0, "wire_n": 0.0}   ## mm of bare copper
var joints := {}
var sim: CircuitSimulation
var _key := ""


func _init() -> void:
	reset()


func reset() -> void:
	for k in placed:
		placed[k] = false
	stripped = {"wire_p": 0.0, "wire_n": 0.0}
	led_rot = 0
	joints.clear()
	for k: String in JOINTS:
		joints[k] = Joint.new()
	_key = ""


## Reason why a joint cannot be soldered yet, or "".
func why_not(j: String) -> String:
	var part: String = JOINTS[j][0]
	if not placed[part]:
		return "Insert %s first" % {"R1": "the resistor", "LED1": "the LED"}.get(part, "the wire")
	return ""


## Wires only fit into the hole with 3 to 7 mm of stripped insulation.
func place(part: String) -> String:
	if part.begins_with("wire"):
		var mm: float = stripped[part]
		if mm < 2.5:
			return "Strip about 5 mm of insulation first"
		if mm > 8.0:
			return "Too much bare copper, it could short to the next track. Cut the end and strip again."
	placed[part] = true
	return ""


## touch = joint in contact with the tip ("" = none), feed = joint that
## receives solder wire. contact 0..1 is the quality of the tip position.
func tick(dt: float, touch := "", feed := "", contact := 1.0) -> void:
	var goal := set_temp if station_on else AMBIENT
	var rate := 0.55 if station_on and tip_temp < goal else 0.06
	tip_temp += (goal - tip_temp) * (1.0 - exp(-rate * dt)) + (signf(goal - tip_temp) * minf(8.0 * dt, absf(goal - tip_temp)) if station_on else 0.0)
	tip_clean = maxf(tip_clean - dt * (0.004 if tip_temp > 200.0 else 0.0) * (1.0 + maxf(tip_temp - 350.0, 0.0) * 0.04), 0.15)
	for id: String in joints:
		var j: Joint = joints[id]
		if id == touch and why_not(id) == "":
			var bridge := 1.0 + minf(j.volume, 1.5) * 0.9      # molten solder carries heat
			var q := (tip_temp - j.temp) * 0.85 * contact * tip_clean * bridge
			j.temp += q * dt
			tip_temp -= q * dt * 0.10
		j.temp += (AMBIENT - j.temp) * 0.16 * dt
		j.peak = maxf(j.peak, j.temp)
		if id == feed and why_not(id) == "":
			if j.molten():
				j.volume += 1.9 * dt
				j.flux = minf(j.flux + 1.6 * dt, 1.0)
			elif id == touch and tip_temp > MELT + 10.0:
				j.cold += 1.5 * dt                      # melts on the tip, pad still cold
				j.flux = minf(j.flux + 0.6 * dt, 1.0)
		if j.molten():
			if j.cold > 0.0:                         # reflow absorbs a cold blob
				var m := minf(j.cold, 2.0 * dt)
				j.cold -= m
				j.volume += m
			if j.volume > 0.05:
				j.wet = minf(j.wet + dt * (0.35 + 0.75 * j.flux) * clampf((j.temp - MELT) / 40.0, 0.1, 1.2), 1.0)
			j.flux = maxf(j.flux - dt * 0.22 * (1.0 + maxf(j.temp - 260.0, 0.0) * 0.03), 0.0)
		if j.temp > PAD_LIMIT:
			j.damage = minf(j.damage + dt * (j.temp - PAD_LIMIT) * 0.012, 1.0)
		if j.temp > HOT:
			j.hot += dt
			if j.hot > HOT_TIME:
				j.damage = minf(j.damage + dt * 0.05, 1.0)


func clean_tip() -> void:
	tip_clean = 1.0


## Desoldering braid: removes solder from a hot joint only.
func wick(id: String, dt: float) -> void:
	var j: Joint = joints[id]
	if j.molten():
		j.volume = maxf(j.volume - 2.6 * dt, 0.0)
		j.cold = 0.0


func total(id: String) -> float:
	return joints[id].volume + joints[id].cold


## {state, text, ohms, ok}
func inspect(id: String) -> Dictionary:
	var j: Joint = joints[id]
	if j.damage >= 1.0:
		return {"state": "lifted", "text": "The pad lifted from the board: too hot for too long.", "ohms": INF, "ok": false}
	if total(id) < 0.15:
		return {"state": "empty", "text": "No solder yet.", "ohms": INF, "ok": false}
	if j.cold > j.volume * 0.6 or j.wet < 0.25:
		return {"state": "cold", "text": "Cold joint: dull ball that only sits on the pad. Heat pad and lead first, then feed the solder.", "ohms": 400.0 + 4000.0 * (1.0 - j.wet), "ok": false}
	if j.volume < IDEAL * 0.45:
		return {"state": "starved", "text": "Too little solder: the hole is not filled all around.", "ohms": 0.4 / maxf(j.volume, 0.1), "ok": false}
	if j.volume > BRIDGE:
		return {"state": "excess", "text": "Too much solder: the blob reaches the neighbouring pad.", "ohms": 0.003, "ok": false}
	if j.wet < 0.75:
		return {"state": "poor", "text": "Incomplete wetting. Reheat for a moment with a little fresh solder.", "ohms": 0.3 * (1.0 - j.wet) + 0.02, "ok": false}
	if j.volume > IDEAL * 1.7:
		return {"state": "heavy", "text": "Works, but the fillet is bulky. Use less solder.", "ohms": 0.002, "ok": true}
	return {"state": "good", "text": "Good joint: smooth concave fillet, pad and lead fully wetted.", "ohms": 0.002, "ok": true}


func good_joints() -> int:
	var n := 0
	for id: String in joints:
		if inspect(id).ok:
			n += 1
	return n


func bridged() -> bool:
	return joints["LA"].volume + joints["LK"].volume > BRIDGE + 1.6 or joints["LA"].volume > BRIDGE or joints["LK"].volume > BRIDGE


## Builds the electrical circuit that the joints really form and solves it.
func test_circuit() -> CircuitSimulation:
	var key := ""
	for id: String in joints:
		var i := inspect(id)
		key += "%s%.3f%s;" % [i.state, i.ohms if i.ohms < INF else -1.0, joints[id].molten()]
	key += str(placed) + str(led_rot) + str(bridged())
	if key == _key and sim:
		return sim
	_key = key
	sim = CircuitSimulation.new(CircuitGraph.new())
	var g := sim.graph
	g.add_component("ideal_vsource", "V1", {"volts": 5.0})
	g.add_component("ground", "GND1")
	g.connect_terminals("V1.-", "GND1.GND")
	if placed.R1:
		g.add_component("resistor", "R1", {"ohms": 220.0})
	if placed.LED1:
		g.add_component("led", "LED1")
	var ends := {"W+": ["V1.+", "T1"], "R1a": ["T1", "R1.1"], "R1b": ["R1.2", "T2"], "LA": ["T2", "LED1.K" if led_rot else "LED1.A"], "LK": ["LED1.A" if led_rot else "LED1.K", "T3"], "W-": ["T3", "V1.-"]}
	for t in ["T1", "T2", "T3"]:            # copper tracks as named nodes
		g.add_component("terminal_block", t)
	for id: String in ends:
		var i := inspect(id)
		if i.ohms == INF or why_not(id) != "":
			continue
		var r := g.add_component("resistor", "J_" + id.replace("+", "p").replace("-", "n"), {"ohms": maxf(i.ohms, 0.001), "power": 5.0})
		g.connect_terminals(_term(ends[id][0]), r.key("1"))
		g.connect_terminals(r.key("2"), _term(ends[id][1]))
	if bridged() and placed.LED1:
		g.connect_terminals("LED1.A", "LED1.K")
	for k in 10:                            # settle and average the LED current
		sim.tick(0.02)
	return sim


static func _term(k: String) -> String:
	return k if k.contains(".") else k + "." + ComponentLibrary.get_def("terminal_block").pins[0].n


func led_ma() -> float:
	var s := test_circuit()
	var l := s.graph.get_component("LED1")
	return float(l.model.i_avg) * 1000.0 if l else 0.0


func to_dict() -> Dictionary:
	var js := {}
	for k: String in joints:
		js[k] = joints[k].to_dict()
	return {"placed": placed.duplicate(), "led_rot": led_rot, "stripped": stripped.duplicate(), "joints": js, "set_temp": set_temp}


func from_dict(d: Dictionary) -> void:
	reset()
	placed.merge(d.get("placed", {}), true)
	led_rot = int(d.get("led_rot", 0))
	stripped.merge(d.get("stripped", {}), true)
	set_temp = d.get("set_temp", 330.0)
	for k: String in d.get("joints", {}):
		if joints.has(k):
			joints[k].from_dict(d.joints[k])
