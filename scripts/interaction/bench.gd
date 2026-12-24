class_name Bench
extends RefCounted
## One workplace: a circuit, its surroundings and the objects lying on it.
## Pure logic without nodes; [Workstation] is the 3D view of a Bench.
## Coordinates are millimetres on the work surface: x right, y out of the
## surface, z towards the user (down on a vertical panel).

signal changed
signal objects_changed
signal notice(msg: String, sev: int)

const RAIL_PARTS := ["mcb1", "mcb3", "contactor", "aux_block", "overload_relay", "psu24", "relay24", "plc", "terminal_block"]
const LEG_LENGTH := 5.5
## Objects that influence sensors: size in mm, what they act on
const OBJECTS := {
	"target_block": ["Target block", Vector3(120, 124, 70), "Distance target for ultrasonic and IR sensors"],
	"rfid_card": ["RFID card", Vector3(86, 3, 54), "Hold it on an RC522 reader"],
	"magnet": ["Magnet", Vector3(54, 14, 66), "Switches Hall-effect sensors"],
	"flashlight": ["Flashlight", Vector3(42, 38, 136), "Lights up light sensors in front of it"],
	"plant_pot": ["Potted plant", Vector3(118, 180, 118), "Its soil is measured by the moisture sensor"],
	"watering_can": ["Watering can", Vector3(130, 150, 130), "Waters the plant next to it"],
	"heat_gun": ["Heat gun", Vector3(70, 190, 190), "Warms temperature sensors in front of it"],
}

var id := ""
var title := ""
var kind := "bench"                  ## bench | panel
var room := ""
var area := Vector2(1500, 600)
var sim := CircuitSimulation.new(CircuitGraph.new())
var objects: Array[Dictionary] = []  ## {id, type, x, z, rot, on}
var overrides := {}                  ## environment values fixed by the player
var room_light := 420.0
var part_present := 0.0
var player_motion := 0.0
var soil := 28.0
var air := 24.5
var last_error := ""
var _undo: Array[Dictionary] = []
var _env_t := 0.0
var _obj_seq := 1


func _init(p_id := "", p_title := "", p_kind := "bench", p_room := "", p_area := Vector2(1500, 600)) -> void:
	id = p_id
	title = p_title
	kind = p_kind
	room = p_room
	area = p_area
	sim.graph.name = p_title


# --- geometry -----------------------------------------------------------------

static func quarter(rot: int) -> Basis:
	return Basis(Vector3.UP, -PI * 0.5 * rot)


## Pose of a component on the surface in millimetres.
func pose(inst: ComponentInstance) -> Transform3D:
	var p := inst.placement
	if p.get("mode", "") == "breadboard":
		var bb := sim.graph.get_component(p.bb)
		if bb:
			return pose(bb) * Transform3D(quarter(int(p.rot)), Breadboard.hole_pos(p.hole))
	var lift := LEG_LENGTH if inst.def.mount == "breadboard" else 0.0
	return Transform3D(quarter(int(p.get("rot", 0))), Vector3(p.get("x", 0.0), lift, p.get("z", 0.0)))


func terminal_pos(key: String) -> Vector3:
	var inst := sim.graph.get_component(CircuitGraph.key_component(key))
	if inst == null:
		return Vector3.ZERO
	var pin := CircuitGraph.key_pin(key)
	var local := Breadboard.hole_pos(pin) if inst.def.model == "breadboard" else inst.def.pin_pos(pin)
	return pose(inst) * local


## Footprint rectangle on the surface. The body may be offset from the origin
## (breadboard parts have their origin at pin 1).
static func local_rect(def: ComponentDef) -> Rect2:
	if def.mount == "breadboard" and not def.pins.is_empty():
		var r := Rect2(def.pins[0].p.x, def.pins[0].p.z, 0, 0)
		for p in def.pins:
			r = r.expand(Vector2(p.p.x, p.p.z))
		var c := r.get_center()
		var half := Vector2(maxf(def.size.x, r.size.x), maxf(def.size.z, r.size.y)) * 0.5
		return Rect2(c - half, half * 2.0)
	return Rect2(-def.size.x * 0.5, -def.size.z * 0.5, def.size.x, def.size.z)


static func rect_at(def: ComponentDef, x: float, z: float, rot: int) -> Rect2:
	var r := local_rect(def)
	var b := quarter(rot)
	var a := b * Vector3(r.position.x, 0, r.position.y)
	var c := b * Vector3(r.end.x, 0, r.end.y)
	return Rect2(minf(a.x, c.x) + x, minf(a.z, c.z) + z, absf(a.x - c.x), absf(a.z - c.z))


## Empty string when a part may lie at this position.
func why_not_at(def: ComponentDef, x: float, z: float, rot: int, ignore := "") -> String:
	var r := rect_at(def, x, z, rot)
	if r.position.x < -area.x * 0.5 or r.end.x > area.x * 0.5 or r.position.y < -area.y * 0.5 or r.end.y > area.y * 0.5:
		return "Outside the work area"
	if id == "ind_a":
		for d in PanelRouting.DUCTS:
			if r.position.y < d + PanelRouting.HALF and r.end.y > d - PanelRouting.HALF:
				return "The wiring duct needs this space"
	for o: ComponentInstance in sim.graph.components.values():
		if o.id == ignore or o.placement.get("mode", "") == "breadboard" or o.placement.is_empty():
			continue
		if rect_at(o.def, o.placement.x, o.placement.z, o.placement.rot).grow(-0.5).intersects(r):
			return "Occupied by %s" % o.id
	return ""


func accepts(def: ComponentDef) -> String:
	if def.mount == "panel" and kind != "panel":
		return "%s belongs on a mounting panel. Use the control cabinet in the workshop or the installation wall." % def.display_name
	return ""


func snap(def: ComponentDef, x: float, z: float) -> Vector2:
	var step := 5.0
	var p := Vector2(snappedf(x, step), snappedf(z, step))
	if id == "ind_a" and def.id in RAIL_PARTS:
		for rail: float in [-330.0, 0.0, 330.0]:
			if absf(z - rail) < 70.0:
				p.y = rail
	return p


# --- editing --------------------------------------------------------------------

func push_undo() -> void:
	_undo.append(sim.to_dict())
	if _undo.size() > 25:
		_undo.pop_front()


func can_undo() -> bool:
	return not _undo.is_empty()


func undo() -> bool:
	if _undo.is_empty():
		return false
	var before := _count_types()
	var d: Dictionary = _undo.pop_back()
	sim.graph.from_dict(d.circuit)
	sim.request_rebuild()
	var after := _count_types()
	for t: String in before:
		Game.adjust_stock(t, before[t] - after.get(t, 0))
	for t: String in after:
		if not before.has(t):
			Game.adjust_stock(t, -after[t])
	changed.emit()
	return true


func _count_types() -> Dictionary:
	var out := {}
	for c: ComponentInstance in sim.graph.components.values():
		out[c.def.id] = out.get(c.def.id, 0) + 1
	return out


func _refuse(msg: String) -> ComponentInstance:
	last_error = msg
	return null


## Lays a new part on the surface. Returns null and sets last_error if refused.
func place(type: String, x: float, z: float, rot := 0, params := {}) -> ComponentInstance:
	var def := ComponentLibrary.get_def(type)
	if def == null:
		return _refuse("Unknown part " + type)
	var why := accepts(def)
	if why == "":
		var p := snap(def, x, z)
		x = p.x
		z = p.y
		why = why_not_at(def, x, z, rot)
	if why == "" and not Game.has_stock(type):
		why = "No %s left. Get more in the equipment storage." % def.display_name
	if why != "":
		return _refuse(why)
	push_undo()
	Game.adjust_stock(type, -1)
	var inst := sim.graph.add_component(type, "", params)
	inst.placement = {"mode": "bench", "x": x, "z": z, "rot": posmod(rot, 4)}
	sim.graph.component_changed.emit(inst.id)
	sim.event.emit(inst.id, "placed")
	changed.emit()
	return inst


## Inserts a new part into a breadboard.
func place_plugged(type: String, bb: String, hole: String, rot := 0, params := {}) -> ComponentInstance:
	var def := ComponentLibrary.get_def(type)
	if def == null:
		return _refuse("Unknown part " + type)
	if not Game.has_stock(type):
		return _refuse("No %s left. Get more in the equipment storage." % def.display_name)
	push_undo()
	var inst := sim.graph.add_component(type, "", params)
	var why := sim.graph.plug(inst.id, bb, hole, rot)
	if why != "":
		sim.graph.remove_component(inst.id)
		_undo.pop_back()
		return _refuse(why)
	Game.adjust_stock(type, -1)
	sim.event.emit(inst.id, "inserted")
	changed.emit()
	return inst


func move(cid: String, x: float, z: float, rot: int) -> String:
	var inst := sim.graph.get_component(cid)
	var p := snap(inst.def, x, z)
	var why := why_not_at(inst.def, p.x, p.y, rot, cid)
	if why != "":
		return why
	push_undo()
	sim.graph.unplug(cid)
	inst.placement = {"mode": "bench", "x": p.x, "z": p.y, "rot": posmod(rot, 4)}
	sim.graph.component_changed.emit(cid)
	if inst.def.model == "breadboard":
		for o: ComponentInstance in sim.graph.components.values():
			if o.placement.get("bb", "") == cid:
				sim.graph.component_changed.emit(o.id)
	changed.emit()
	return ""


func plug(cid: String, bb: String, hole: String, rot: int) -> String:
	push_undo()
	var why := sim.graph.plug(cid, bb, hole, rot)
	if why != "":
		_undo.pop_back()
	else:
		sim.event.emit(cid, "inserted")
		changed.emit()
	return why


func remove(cid: String) -> void:
	var inst := sim.graph.get_component(cid)
	if inst == null:
		return
	push_undo()
	if inst.is_failed():
		notice.emit("%s is destroyed and goes to the scrap bin: %s" % [cid, inst.health_msg], 1)
	else:
		Game.adjust_stock(inst.def.id, 1)
	sim.graph.remove_component(cid)
	changed.emit()


func connect_wire(a: String, b: String, color: String) -> String:
	var why := sim.graph.why_not_connect(a, b)
	if why != "":
		return why
	push_undo()
	sim.graph.connect_terminals(a, b, color)
	sim.event.emit("", "wire")
	changed.emit()
	return ""


func remove_wire(uid: int) -> void:
	push_undo()
	sim.graph.remove_connection(uid)
	sim.event.emit("", "wire")
	changed.emit()


func clear() -> void:
	push_undo()
	for t: String in _count_types():
		Game.adjust_stock(t, _count_types()[t])
	sim.graph.clear()
	changed.emit()


## Finds room for a part and places it (used by the Circuit Designer and kits).
func place_auto(type: String, params := {}) -> ComponentInstance:
	var def := ComponentLibrary.get_def(type)
	if def == null:
		return _refuse("Unknown part " + type)
	var z := -area.y * 0.5 + def.size.z * 0.5 + 5.0
	while z < area.y * 0.5:
		var x := -area.x * 0.5 + def.size.x * 0.5 + 5.0
		while x < area.x * 0.5:
			var p := snap(def, x, z)
			if why_not_at(def, p.x, p.y, 0) == "":
				return place(type, p.x, p.y, 0, params)
			x += 20.0
		z += 20.0
	return _refuse("There is no free space on %s" % title)


# --- lab objects and environment --------------------------------------------------

func add_object(type: String, x: float, z: float, rot := 0.0) -> Dictionary:
	var o := {"id": "%s_%d" % [type, _obj_seq], "type": type, "x": x, "z": z, "rot": rot, "on": false}
	_obj_seq += 1
	objects.append(o)
	objects_changed.emit()
	return o


func object(oid: String) -> Dictionary:
	for o in objects:
		if o.id == oid:
			return o
	return {}


func remove_object(oid: String) -> void:
	objects = objects.filter(func(o: Dictionary) -> bool: return o.id != oid)
	objects_changed.emit()


func _nearest(type: String, p: Vector3) -> Dictionary:
	var best := {}
	var bd := INF
	for o in objects:
		if o.type == type:
			var d := Vector2(o.x - p.x, o.z - p.z).length()
			if d < bd:
				bd = d
				best = o
	return best


func _sensor_pose(types: Array) -> Variant:
	for t: String in types:
		var l := sim.graph.of_type(t)
		if not l.is_empty():
			return pose(l[0])
	return null


## Cone test: distance in mm from an emitter to a point, or INF when outside.
static func _in_cone(o: Dictionary, p: Vector3, half_deg: float) -> float:
	var d := Vector2(p.x - o.x, p.z - o.z)
	var dir := Vector2(sin(o.rot), cos(o.rot))
	if d.length() < 1.0:
		return 1.0
	return d.length() if absf(rad_to_deg(dir.angle_to(d))) < half_deg else INF


func tick_environment(dt: float) -> void:
	_env_t += dt
	var pumping := false
	for m in sim.graph.of_type("water_pump"):
		if absf(m.model.visual().get("rpm", 0.0)) > 200.0:
			pumping = true
	soil = clampf(soil + ((9.0 if pumping else 0.0) - (0.35 if soil > 12.0 else 0.0)) * dt, 0.0, 100.0)
	for o in objects:
		if o.type == "watering_can" and o.on:
			var plant := _nearest("plant_pot", Vector3(o.x, 0, o.z))
			if not plant.is_empty() and Vector2(plant.x - o.x, plant.z - o.z).length() < 320.0:
				soil = minf(soil + 16.0 * dt, 100.0)
	if _env_t < 0.1:
		return
	var h := _env_t
	_env_t = 0.0
	var v := {}
	v["soil"] = soil
	v["part"] = part_present
	v["motion"] = 1.0 if player_motion > 0.25 else 0.0
	# temperature: first-order response of the air around the sensor
	var target := 24.5
	var tp: Variant = _sensor_pose(["dht22", "dht11", "lm35", "humidity_sensor"])
	var tpos: Vector3 = tp.origin if tp != null else Vector3.ZERO
	for o in objects:
		if o.type == "heat_gun" and o.on:
			var d := _in_cone(o, tpos, 28.0)
			if d < 600.0:
				target += 46.0 * clampf(1.0 - d / 600.0, 0.0, 1.0)
	air += (target - air) * (1.0 - exp(-h / 7.0))
	v["temperature"] = air
	v["humidity"] = clampf(55.0 - (air - 24.5) * 1.1, 8.0, 95.0)
	# illuminance: room lighting plus inverse-square flashlight beam
	var lx := room_light
	var lp: Variant = _sensor_pose(["ldr", "light_sensor"])
	if lp != null:
		for o in objects:
			if o.type == "flashlight" and o.on:
				var d := _in_cone(o, lp.origin, 20.0)
				if d < 2000.0:
					lx += minf(38.0 / pow(maxf(d, 90.0) / 1000.0, 2.0), 1500.0)
	v["light"] = lx
	# distance: nearest target inside the 15 degree beam of the sensor
	v["distance"] = _target_distance("hcsr04", 400.0)
	v["obstacle"] = minf(_target_distance("ir_obstacle", 30.0), 30.0)
	var mt := 0.0
	var hp: Variant = _sensor_pose(["hall_sensor"])
	if hp != null:
		var mg := _nearest("magnet", hp.origin)
		if not mg.is_empty():
			var d := maxf(Vector2(mg.x - hp.origin.x, mg.z - hp.origin.z).length() - 33.0, 4.0)
			mt = minf(90.0 * pow(10.0 / d, 3.0) * 8.0, 100.0)
	v["magnet"] = mt
	var card := ""
	var rp: Variant = _sensor_pose(["rfid_rc522"])
	if rp != null:
		for o in objects:
			if o.type == "rfid_card" and Vector2(o.x - rp.origin.x, o.z - rp.origin.z).length() < 60.0:
				card = o.get("uid", "DE AD BE EF")
	v["rfid_card"] = card
	for k: String in v:
		sim.env.set_value(k, overrides.get(k, v[k]))
	for k: String in overrides:
		if not v.has(k):
			sim.env.set_value(k, overrides[k])


## Sensors look along their local -z axis.
func _target_distance(sensor: String, none: float) -> float:
	var sp: Variant = _sensor_pose([sensor])
	if sp == null:
		return none
	var best := none
	var fwd: Vector3 = sp.basis * Vector3(0, 0, -1)
	for o in objects:
		var info: Array = OBJECTS[o.type]
		if o.type in ["rfid_card", "magnet"]:
			continue
		var d := Vector3(o.x, 0, o.z) - Vector3(sp.origin.x, 0, sp.origin.z)
		var along := d.dot(fwd)
		if along <= 0.0:
			continue
		var side := (d - fwd * along).length()
		if side < info[1].x * 0.5 + along * tan(deg_to_rad(7.5)):
			best = minf(best, maxf(along - 15.0, 5.0) / 10.0)
	return best


func tick(dt: float) -> void:
	tick_environment(dt)
	if not sim.graph.components.is_empty():
		sim.tick(dt)


# --- persistence ------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"sim": sim.to_dict(), "objects": objects.duplicate(true), "overrides": overrides.duplicate(), "soil": soil, "seq": _obj_seq}


func from_dict(d: Dictionary) -> PackedStringArray:
	var problems := sim.from_dict(d.get("sim", {}))
	objects.assign((d.get("objects", []) as Array).duplicate(true))
	overrides = (d.get("overrides", {}) as Dictionary).duplicate()
	soil = d.get("soil", 28.0)
	_obj_seq = int(d.get("seq", objects.size() + 1))
	_undo.clear()
	objects_changed.emit()
	changed.emit()
	return problems
