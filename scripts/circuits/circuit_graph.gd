class_name CircuitGraph
extends RefCounted
## The single source of truth for connectivity: components, wires and leads.
## Both the 3D benches and the Circuit Designer edit instances of this class.
##
## Terminals are addressed by the string key "<component id>.<pin>".
## A connection only exists when it is registered here between two real
## terminals; geometry in the 3D view never creates connectivity.

signal topology_changed
signal component_added(id: String)
signal component_removed(id: String)
signal component_changed(id: String)
signal connection_added(conn: Dictionary)
signal connection_removed(conn: Dictionary)

const WIRE_COLORS := {
	"red": Color(0.80, 0.07, 0.06), "black": Color(0.05, 0.05, 0.055), "yellow": Color(0.93, 0.74, 0.08),
	"blue": Color(0.07, 0.25, 0.78), "green": Color(0.07, 0.52, 0.18), "white": Color(0.88, 0.88, 0.86),
	"orange": Color(0.92, 0.38, 0.05), "brown": Color(0.33, 0.17, 0.08), "grey": Color(0.45, 0.46, 0.48),
	"pe": Color(0.45, 0.70, 0.10),
}

var components := {}                 ## id -> ComponentInstance
var connections: Array[Dictionary] = []   ## {uid, a, b, color, kind: wire|lead, solder}
var name := "circuit"
var _uid := 1
var _parent := {}
var _degree := {}                    ## canonical key -> number of connections
var _occupied := {}                  ## breadboard hole key -> connection uid
var _dirty := true


# --- components -------------------------------------------------------------

func add_component(type: String, id := "", params := {}) -> ComponentInstance:
	var def := ComponentLibrary.get_def(type)
	if def == null:
		push_error("Unknown component type '%s'" % type)
		return null
	if id == "" or components.has(id):
		id = next_id(def.ref_prefix)
	var inst := ComponentInstance.new(id, def)
	inst.params.merge(params, true)
	inst.model = ModelRegistry.create(def.model)
	inst.model.inst = inst
	inst.model.setup()
	components[id] = inst
	_touch()
	component_added.emit(id)
	return inst


func next_id(prefix: String) -> String:
	var n := 1
	while components.has(prefix + str(n)):
		n += 1
	return prefix + str(n)


func remove_component(id: String) -> void:
	if not components.has(id):
		return
	var inst: ComponentInstance = components[id]
	if is_breadboard(id):
		for other: ComponentInstance in components.values().duplicate():
			if other.placement.get("bb", "") == id:
				unplug(other.id)
				other.placement = {}
				component_changed.emit(other.id)
	for c in connections.duplicate():
		if key_component(c.a) == id or key_component(c.b) == id:
			remove_connection(c.uid)
	components.erase(id)
	inst.model.dispose()
	_touch()
	component_removed.emit(id)


func get_component(id: String) -> ComponentInstance:
	return components.get(id)


func of_type(type: String) -> Array[ComponentInstance]:
	var out: Array[ComponentInstance] = []
	for c: ComponentInstance in components.values():
		if c.def.id == type:
			out.append(c)
	return out


func of_model(model: String) -> Array[ComponentInstance]:
	var out: Array[ComponentInstance] = []
	for c: ComponentInstance in components.values():
		if c.def.model == model:
			out.append(c)
	return out


func set_param(id: String, pname: String, value: Variant) -> void:
	var inst := get_component(id)
	if inst == null or inst.params.get(pname) == value:
		return
	inst.params[pname] = value
	inst.model.on_params_changed(pname)
	component_changed.emit(id)


func is_breadboard(id: String) -> bool:
	return components.has(id) and components[id].def.model == "breadboard"


# --- terminals and connections ---------------------------------------------

static func key_component(k: String) -> String:
	return k.get_slice(".", 0)


static func key_pin(k: String) -> String:
	return k.substr(k.find(".") + 1)


func terminal_exists(k: String) -> bool:
	var inst := get_component(key_component(k))
	if inst == null:
		return false
	var pin := key_pin(k)
	if inst.def.model == "breadboard":
		return Breadboard.is_hole(pin)
	return inst.def.has_pin(pin)


## Maps a terminal to its electrically identical representative inside the
## component (breadboard strips, commoned GND header pins).
func canonical(k: String) -> String:
	var id := key_component(k)
	var inst: ComponentInstance = components.get(id)
	if inst == null:
		return k
	var pin := key_pin(k)
	if inst.def.model == "breadboard":
		return id + "." + Breadboard.strip_of(pin) if not pin.begins_with("#") else k
	var common: Dictionary = inst.def.extra.get("common", {})
	if common.has(pin):
		return id + "." + String(common[pin])
	return k


## Empty string when the connection is allowed, otherwise the reason.
func why_not_connect(a: String, b: String, kind := "wire") -> String:
	if not terminal_exists(a):
		return "%s is not a terminal" % a
	if not terminal_exists(b):
		return "%s is not a terminal" % b
	if a == b:
		return "A wire needs two different terminals"
	for k in [a, b]:
		if kind != "probe" and _occupied.has(k):
			return "Hole %s is already occupied" % key_pin(k)
	for c in connections:
		if (c.a == a and c.b == b) or (c.a == b and c.b == a):
			return "These terminals are already connected"
	return ""


func connect_terminals(a: String, b: String, color := "red", kind := "wire") -> Dictionary:
	if why_not_connect(a, b, kind) != "":
		return {}
	var c := {"uid": _uid, "a": a, "b": b, "color": color, "kind": kind}
	_uid += 1
	connections.append(c)
	for k in [a, b]:
		if kind != "probe" and is_breadboard(key_component(k)):
			_occupied[k] = c.uid
	_touch()
	connection_added.emit(c)
	return c


func remove_connection(uid: int) -> void:
	for idx in connections.size():
		if connections[idx].uid == uid:
			var c := connections[idx]
			connections.remove_at(idx)
			for k in [c.a, c.b]:
				if _occupied.get(k, -1) == uid:
					_occupied.erase(k)
			_touch()
			connection_removed.emit(c)
			return


func connection(uid: int) -> Dictionary:
	for c in connections:
		if c.uid == uid:
			return c
	return {}


func wires() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in connections:
		if c.kind == "wire":
			out.append(c)
	return out


## Touches an instrument probe to a terminal. A probe can share an occupied
## hole and always leaves its previous position.
func touch_probe(probe: String, target: String) -> Dictionary:
	lift_probe(probe)
	return connect_terminals(probe, target, "", "probe")


func lift_probe(probe: String) -> void:
	for c in connections.duplicate():
		if c.kind == "probe" and c.a == probe:
			remove_connection(c.uid)


func probe_target(probe: String) -> String:
	for c in connections:
		if c.kind == "probe" and c.a == probe:
			return c.b
	return ""


func hole_free(bb: String, hole: String) -> bool:
	return not _occupied.has(bb + "." + hole)


## Inserts the legs of a component into breadboard holes.
## Returns an empty string on success or the reason for refusal.
func plug(id: String, bb: String, hole: String, rot: int) -> String:
	var inst := get_component(id)
	if inst == null or not is_breadboard(bb):
		return "No breadboard there"
	if inst.def.footprint.is_empty():
		return "%s cannot be inserted into a breadboard" % inst.def.display_name
	var holes := Breadboard.footprint_holes(hole, inst.def.footprint, rot)
	if holes.is_empty():
		return "The legs do not line up with the holes here"
	var own := {}
	for c in connections:
		if c.kind == "lead" and key_component(c.a) == id:
			own[c.b] = true
	for h in holes:
		if not hole_free(bb, h) and not own.has(bb + "." + h):
			return "Hole %s is already occupied" % h
	unplug(id)
	for k in holes.size():
		connect_terminals(inst.key(inst.def.pins[k].n), bb + "." + holes[k], "", "lead")
	inst.placement = {"mode": "breadboard", "bb": bb, "hole": hole, "rot": posmod(rot, 4)}
	component_changed.emit(id)
	return ""


func unplug(id: String) -> void:
	for c in connections.duplicate():
		if c.kind == "lead" and key_component(c.a) == id:
			remove_connection(c.uid)


# --- net analysis -----------------------------------------------------------

func _touch() -> void:
	_dirty = true
	topology_changed.emit()


func _rebuild_nets() -> void:
	_dirty = false
	_parent.clear()
	_degree.clear()
	for c in connections:
		var ca := canonical(c.a)
		var cb := canonical(c.b)
		_degree[ca] = _degree.get(ca, 0) + 1
		_degree[cb] = _degree.get(cb, 0) + 1
		var ra := _find(ca)
		var rb := _find(cb)
		if ra != rb:
			_parent[ra] = rb


func _find(k: String) -> String:
	if not _parent.has(k):
		_parent[k] = k
		return k
	while _parent[k] != k:
		_parent[k] = _parent[_parent[k]]
		k = _parent[k]
	return k


## Representative key of the electrical net a terminal belongs to.
func net_root(k: String) -> String:
	if _dirty:
		_rebuild_nets()
	return _find(canonical(k))


func same_net(a: String, b: String) -> bool:
	return net_root(a) == net_root(b)


func is_connected_key(k: String) -> bool:
	if _dirty:
		_rebuild_nets()
	return _degree.get(canonical(k), 0) > 0


## All component terminals (no breadboard holes) grouped by net root.
func nets() -> Dictionary:
	var out := {}
	for inst: ComponentInstance in components.values():
		if inst.def.model == "breadboard":
			continue
		for p in inst.def.pins:
			var k := inst.key(p.n)
			if not is_connected_key(k):
				continue
			var root := net_root(k)
			if not out.has(root):
				out[root] = []
			out[root].append(k)
	return out


## Component terminals that share a net with the given terminal.
func terminals_on_net(k: String) -> Array[String]:
	var out: Array[String] = []
	var root := net_root(k)
	for inst: ComponentInstance in components.values():
		if inst.def.model == "breadboard":
			continue
		for p in inst.def.pins:
			var kk := inst.key(p.n)
			if kk != k and is_connected_key(kk) and net_root(kk) == root:
				out.append(kk)
	return out


# --- persistence ------------------------------------------------------------

func clear() -> void:
	for id in components.keys().duplicate():
		remove_component(id)
	connections.clear()
	_occupied.clear()
	_touch()


func to_dict() -> Dictionary:
	var comps := []
	for inst: ComponentInstance in components.values():
		inst.model.before_save()
		comps.append(inst.to_dict())
	var conns := []
	for c in connections:
		conns.append({"a": c.a, "b": c.b, "color": c.color, "kind": c.kind})
	return {"name": name, "components": comps, "connections": conns}


## Restores a circuit. Unknown parts or terminals are skipped and reported.
func from_dict(d: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	clear()
	name = d.get("name", name)
	for cd: Dictionary in d.get("components", []):
		var inst := add_component(cd.type, cd.id, cd.get("params", {}))
		if inst == null:
			problems.append("Unknown component type '%s' was skipped" % cd.type)
			continue
		inst.state = (cd.get("state", {}) as Dictionary).duplicate(true)
		inst.placement = (cd.get("placement", {}) as Dictionary).duplicate(true)
		inst.sch = (cd.get("sch", {}) as Dictionary).duplicate(true)
		if inst.is_failed():
			inst.health = ComponentInstance.Health.FAILED
			inst.health_msg = inst.state.failed
		inst.model.after_load()
		component_changed.emit(inst.id)
	for c: Dictionary in d.get("connections", []):
		if connect_terminals(c.a, c.b, c.get("color", "red"), c.get("kind", "wire")).is_empty():
			problems.append("Connection %s - %s could not be restored" % [c.a, c.b])
	return problems
