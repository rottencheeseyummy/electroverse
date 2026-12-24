class_name Workstation
extends Node3D
## 3D view of a [Bench]. Creates visuals for parts, wires, probes and lab
## objects, keeps them in step with the circuit graph and answers pick queries.
## The child node "surface" has x right, y out of the work surface, z towards
## the user, in metres.

signal focus_requested

const LEAD_RADIUS := 0.0013             ## m, half a breadboard pitch
const MM := 0.001
const PROBE_COLORS := {"RED": Color(0.75, 0.05, 0.04), "COM": Color(0.03, 0.03, 0.035), "CH1": Color(0.85, 0.65, 0.05),
	"CH2": Color(0.05, 0.45, 0.75), "GND": Color(0.03, 0.03, 0.035)}

var bench: Bench
var surface := Node3D.new()
var visuals := {}                    ## component id -> ComponentVisual
var wires := {}                      ## connection uid -> WireVisual
var probes := {}                     ## probe key -> Node3D
var objects := {}                    ## object id -> Node3D
var focused := false
var _dirty_wires := true
var _t := 0.0
var _env_link := {}


func setup(b: Bench, furniture: Node3D, asset: String) -> void:
	bench = b
	add_child(surface)
	surface.name = "Surface"
	var local := Transform3D(Basis.IDENTITY, Vector3(0, 0.7648, 0.06))
	match asset:
		"control_cabinet":
			local = Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(0, 1.32, 0.0))
		"install_wall":
			local = Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(0, 1.35, -0.003))
	surface.global_transform = furniture.global_transform * local
	var it := Interactable.box(Vector3(b.area.x * MM, 0.28, b.area.y * MM), Vector3(0, 0.13, 0), b.title, "Work at")
	it.prompt_fn = _fp_prompt
	it.used.connect(_on_used)
	surface.add_child(it)
	var g := b.sim.graph
	g.component_added.connect(_on_added)
	g.component_removed.connect(_on_removed)
	g.component_changed.connect(_on_changed)
	g.connection_added.connect(func(_c: Dictionary) -> void: _dirty_wires = true)
	g.connection_removed.connect(func(_c: Dictionary) -> void: _dirty_wires = true)
	b.objects_changed.connect(_sync_objects)
	b.sim.event.connect(_on_sim_event)
	b.sim.component_failed.connect(_on_failed)
	for id: String in g.components:
		_on_added(id)
	_sync_objects()


func _on_sim_event(id: String, what: String) -> void:
	Sfx.sim_event(what, component_center(id) if visuals.has(id) else surface.global_position)


func _on_failed(id: String, reason: String) -> void:
	Sfx.play_at("pop" if reason.to_lower().contains("destroyed") or reason.to_lower().contains("fuse") else "burn", component_center(id))


func component_center(id: String) -> Vector3:
	if not visuals.has(id):
		return surface.global_position
	var v: ComponentVisual = visuals[id]
	return v.global_transform * v.body_box().get_center()


# --- synchronisation with the graph ---------------------------------------------

func _on_added(id: String) -> void:
	var v := ComponentVisual.new()
	surface.add_child(v)
	v.setup(bench.sim.graph.get_component(id))
	visuals[id] = v
	_place(id)


func _on_removed(id: String) -> void:
	if visuals.has(id):
		visuals[id].queue_free()
		visuals.erase(id)
	_dirty_wires = true


func _on_changed(id: String) -> void:
	if visuals.has(id):
		visuals[id].params_changed()
		_place(id)
	_dirty_wires = true


func _place(id: String) -> void:
	var p := bench.pose(bench.sim.graph.get_component(id))
	visuals[id].transform = Transform3D(p.basis, p.origin * MM)


func terminal_m(key: String) -> Vector3:
	return bench.terminal_pos(key) * MM


func _rebuild_wires() -> void:
	_dirty_wires = false
	var alive := {}
	var alive_probes := {}
	for c in bench.sim.graph.connections:
		if c.kind == "lead":
			continue
		alive[c.uid] = true
		var a := terminal_m(c.a)
		var b := terminal_m(c.b)
		var sig := [a, b, c.color]
		if wires.has(c.uid) and wires[c.uid].get_meta("sig") == sig:
			if c.kind == "probe":
				alive_probes[c.a] = true
			continue
		if wires.has(c.uid):
			wires[c.uid].queue_free()
		var w := WireVisual.new()
		if c.kind == "probe":
			var pin := CircuitGraph.key_pin(c.a)
			alive_probes[c.a] = true
			_probe_node(c.a, pin).position = b
			w.setup(a, b + _lean(pin) * 0.108, PROBE_COLORS.get(pin, Color.BLACK), 0.0017, c.uid)
		else:
			var thick := 0.0013 if bench.kind == "panel" else 0.00085
			w.setup(a, b, CircuitGraph.WIRE_COLORS.get(c.color, Color.RED), thick, c.uid, bench.kind == "panel", _duct_path(c))
			for e in [[a, c.a], [b, c.b]]:
				_plug_end(w, e[0], bench.sim.graph.is_breadboard(CircuitGraph.key_component(e[1])))
		w.set_meta("sig", sig)
		surface.add_child(w)
		wires[c.uid] = w
	for uid: int in wires.keys():
		if not alive.has(uid):
			wires[uid].queue_free()
			wires.erase(uid)
	for k: String in probes.keys():
		if not alive_probes.has(k):
			probes[k].queue_free()
			probes.erase(k)


## Wires of the control cabinet run through its ducts, all others hang freely.
func _duct_path(c: Dictionary) -> PackedVector3Array:
	if bench.id != "ind_a":
		return PackedVector3Array()
	var dirs := []
	for k: String in [c.a, c.b]:
		var inst := bench.sim.graph.get_component(CircuitGraph.key_component(k))
		var mid := Bench.rect_at(inst.def, inst.placement.x, inst.placement.z, inst.placement.rot).get_center().y if inst.placement.has("z") else 0.0
		dirs.append(-1 if bench.terminal_pos(k).z < mid else 1)
	var p := PanelRouting.route(bench.terminal_pos(c.a), dirs[0], bench.terminal_pos(c.b), dirs[1], c.uid)
	for k in p.size():
		p[k] *= MM
	return p


static var _end_mesh: CylinderMesh
static var _ferrule: CylinderMesh

func _plug_end(w: Node3D, at: Vector3, dupont: bool) -> void:
	if _end_mesh == null:
		_end_mesh = CylinderMesh.new()
		_end_mesh.top_radius = 0.0011
		_end_mesh.bottom_radius = 0.0012
		_end_mesh.height = 0.0085
		_end_mesh.radial_segments = 8
		_end_mesh.rings = 1
		_end_mesh.material = MaterialLib.get_material("plastic_black")
		_ferrule = CylinderMesh.new()
		_ferrule.top_radius = 0.0017
		_ferrule.bottom_radius = 0.0012
		_ferrule.height = 0.007
		_ferrule.radial_segments = 8
		_ferrule.rings = 1
		_ferrule.material = MaterialLib.get_material("solder")
	var m := MeshInstance3D.new()
	m.mesh = _end_mesh if dupont else _ferrule
	m.position = at + Vector3(0, 0.0045, 0)
	m.visibility_range_end = 5.0
	w.add_child(m)


## The two probes of an instrument lean away from each other and from the
## viewer, so the touched pins stay visible.
static func _lean(pin: String) -> Vector3:
	return Vector3(-0.62 if pin in ["RED", "CH1"] else 0.62, 0.74, -0.26).normalized()


func _probe_node(key: String, pin: String) -> Node3D:
	if not probes.has(key):
		var p := AssetLib.spawn("props/" + ("probe_red" if pin in ["RED", "CH1"] else ("probe_blue" if pin == "CH2" else "probe_black")))
		var up := _lean(pin)
		p.basis = Basis(up.cross(Vector3.BACK).normalized(), up, up.cross(Vector3.BACK).normalized().cross(up))
		surface.add_child(p)
		probes[key] = p
	return probes[key]


func _sync_objects() -> void:
	var alive := {}
	for o in bench.objects:
		alive[o.id] = true
		if not objects.has(o.id):
			var n := AssetLib.spawn("props/" + String(o.type))
			surface.add_child(n)
			objects[o.id] = n
			if o.type == "flashlight":
				var s := SpotLight3D.new()
				s.name = "Beam"
				s.position = Vector3(0, 0.018, 0.06)
				s.rotation.y = PI
				s.spot_range = 2.5
				s.spot_angle = 22.0
				s.light_energy = 3.0
				s.light_color = Color(1.0, 0.96, 0.86)
				s.shadow_enabled = false
				n.add_child(s)
	for id: String in objects.keys():
		if not alive.has(id):
			objects[id].queue_free()
			objects.erase(id)
	refresh_objects()


func refresh_objects() -> void:
	for o in bench.objects:
		var n: Node3D = objects.get(o.id)
		if n == null:
			continue
		n.position = Vector3(o.x * MM, o.get("lift", 0.0) * MM, o.z * MM)
		n.rotation = Vector3(0, o.rot, 0)
		if bench.kind == "panel":
			n.visible = false
		match o.type:
			"flashlight":
				(n.get_node("Beam") as SpotLight3D).visible = o.on
			"watering_can":
				n.rotation.z = -0.65 if o.on else 0.0
			"plant_pot":
				var soil := AssetLib.find_node(n, "dyn_soil") as MeshInstance3D
				if soil:
					var m := StandardMaterial3D.new()
					var k := clampf(bench.soil / 80.0, 0.0, 1.0)
					m.albedo_color = Color(0.42, 0.29, 0.18).lerp(Color(0.12, 0.075, 0.045), k)
					m.roughness = lerpf(0.98, 0.45, k)
					soil.material_override = m


# --- per frame --------------------------------------------------------------------

func _process(dt: float) -> void:
	if _dirty_wires:
		_rebuild_wires()
	var cam := get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(surface.global_position) if cam else 0.0
	_t += dt
	if d > 14.0 or (d > 5.0 and _t < 0.1):       # distant benches refresh at 10 Hz or not at all
		return
	for v: ComponentVisual in visuals.values():
		v.refresh(_t)
	_t = 0.0
	if Engine.get_process_frames() % 20 == 0 and not bench.objects.is_empty():
		refresh_objects()


# --- picking (rays in world space) ---------------------------------------------------

func _to_local(from: Vector3, dir: Vector3) -> Array:
	var inv := surface.global_transform.affine_inverse()
	return [inv * from, (inv.basis * dir).normalized()]


## Point on the plane y = height (metres) hit by the ray, or null.
func plane_hit(from: Vector3, dir: Vector3, height := 0.0) -> Variant:
	var r := _to_local(from, dir)
	return Plane(Vector3.UP, height).intersects_ray(r[0], r[1])


## Nearest component body under the ray: {id, d, pos} or {}.
func pick_component(from: Vector3, dir: Vector3) -> Dictionary:
	var r := _to_local(from, dir)
	var best := {}
	for id: String in visuals:
		var v: ComponentVisual = visuals[id]
		var inv := v.transform.affine_inverse()
		var lf: Vector3 = inv * r[0]
		var ld: Vector3 = inv.basis * r[1]
		var hit: Variant = v.body_box().grow(0.0008).intersects_ray(lf, ld)
		if hit == null:
			continue
		var d: float = lf.distance_to(hit)
		# small parts win over the breadboard they are plugged into
		var rank := d + (0.03 if v.inst.def.model == "breadboard" else 0.0)
		if best.is_empty() or rank < best.rank:
			best = {"id": id, "d": d, "rank": rank, "pos": v.transform * (hit as Vector3)}
	return best


func pick_control(from: Vector3, dir: Vector3) -> Dictionary:
	var r := _to_local(from, dir)
	var best := {}
	for id: String in visuals:
		var v: ComponentVisual = visuals[id]
		if v.controls.is_empty():
			continue
		var inv := v.transform.affine_inverse()
		var lf: Vector3 = inv * r[0]
		if v.body_box().grow(0.02).intersects_ray(lf, inv.basis * r[1]) == null:
			continue
		var c := v.control_at(lf, (inv.basis * r[1]).normalized())
		if c != "":
			var d: float = (v.transform * v.transform_to_self(v.controls[c]).origin).distance_to(r[0])
			if best.is_empty() or d < best.d:
				best = {"id": id, "control": c, "d": d}
	return best


## Terminal closest to the ray: breadboard holes by plane hit, pins by distance.
func pick_terminal(from: Vector3, dir: Vector3, radius := 0.0045, probing := false) -> String:
	var r := _to_local(from, dir)
	var best := ""
	var bd := radius
	for id: String in visuals:
		var v: ComponentVisual = visuals[id]
		if v.inst.def.model == "breadboard":
			continue
		var inv := v.transform.affine_inverse()
		if v.body_box().grow(0.02).intersects_ray(inv * r[0], inv.basis * r[1]) == null:
			continue
		var plugged: bool = v.inst.placement.get("mode", "") == "breadboard"
		if plugged and not probing:
			continue
		for p: Dictionary in v.inst.def.pins:
			var pos := v.transform * ((p.p as Vector3) * MM)
			var t: float = (pos - r[0]).dot(r[1])
			if t <= 0.0:
				continue
			var d: float = (r[0] + r[1] * t).distance_to(pos)
			if d < bd and (d < LEAD_RADIUS or not plugged):    # the hole next to a lead stays reachable
				bd = d
				best = v.inst.key(p.n)
	if best != "":
		return best
	for id: String in visuals:
		var v: ComponentVisual = visuals[id]
		if v.inst.def.model != "breadboard":
			continue
		var h := hole_at(id, from, dir)
		if h != "":
			return id + "." + h
	return ""


func hole_at(bb: String, from: Vector3, dir: Vector3) -> String:
	var r := _to_local(from, dir)
	var inv := (visuals[bb] as ComponentVisual).transform.affine_inverse()
	var hit: Variant = Plane(Vector3.UP, Breadboard.TOP_Y * MM).intersects_ray(inv * r[0], inv.basis * r[1])
	return Breadboard.nearest_hole((hit as Vector3) / MM) if hit != null else ""


func breadboard_at(from: Vector3, dir: Vector3) -> String:
	var r := _to_local(from, dir)
	for id: String in visuals:
		var v: ComponentVisual = visuals[id]
		if v.inst.def.model == "breadboard":
			var inv := v.transform.affine_inverse()
			if v.body_box().intersects_ray(inv * r[0], inv.basis * r[1]) != null:
				return id
	return ""


func pick_wire(from: Vector3, dir: Vector3) -> int:
	var r := _to_local(from, dir)
	var best := -1
	var bd := 0.004
	for uid: int in wires:
		var d: float = wires[uid].ray_distance(r[0], r[1])
		if d < bd:
			bd = d
			best = uid
	return best


func pick_object(from: Vector3, dir: Vector3) -> String:
	var r := _to_local(from, dir)
	var best := ""
	var bd := INF
	for o in bench.objects:
		var n: Node3D = objects.get(o.id)
		if n == null or not n.visible:
			continue
		var s: Vector3 = Bench.OBJECTS[o.type][1] * MM
		var inv := n.transform.affine_inverse()
		var hit: Variant = AABB(Vector3(-s.x * 0.5, 0, -s.z * 0.5), s).intersects_ray(inv * r[0], inv.basis * r[1])
		if hit != null and (inv * r[0]).distance_to(hit) < bd:
			bd = (inv * r[0]).distance_to(hit)
			best = o.id
	return best


# --- first person use -------------------------------------------------------------------

func _cam_ray() -> Array:
	var cam := get_viewport().get_camera_3d()
	return [cam.global_position, -cam.global_basis.z]


func _fp_prompt() -> String:
	var ray := _cam_ray()
	var c := pick_control(ray[0], ray[1])
	var base := "[%s]  Work at %s" % [Settings.key_name("interact"), bench.title]
	if not c.is_empty():
		var def: Dictionary = control_def(c.id, c.control)
		return "[%s]  %s %s      %s" % [Settings.key_name("primary"), c.id, def.get("label", c.control), base]
	var o := pick_object(ray[0], ray[1])
	if o != "":
		return "[%s]  Pick up %s      %s" % [Settings.key_name("primary"), Bench.OBJECTS[bench.object(o).type][0].to_lower(), base]
	return base


func control_def(id: String, cname: String) -> Dictionary:
	for c: Dictionary in visuals[id].inst.def.controls:
		if c.name == cname:
			return c
	return {}


var _held := ""

func _on_used(kind: String) -> void:
	if kind == "interact":
		focus_requested.emit()
		return
	if kind != "primary":
		return
	var ray := _cam_ray()
	var c := pick_control(ray[0], ray[1])
	if not c.is_empty():
		operate(c.id, c.control)
		return
	var o := pick_object(ray[0], ray[1])
	if o != "":
		Game.carry_requested.emit(bench, o)


## Operates a control once: toggles flip, selectors advance, buttons pulse.
func operate(id: String, cname: String, step := 1) -> void:
	var inst := bench.sim.graph.get_component(id)
	var c := control_def(id, cname)
	match c.get("type", ""):
		"toggle":
			inst.model.set_control(cname, not bool(inst.model.get_control(cname)))
		"momentary":
			inst.model.set_control(cname, true)
			get_tree().create_timer(0.35).timeout.connect(func() -> void:
				if bench.sim.graph.get_component(id) == inst:
					inst.model.set_control(cname, false))
		"select":
			var opts: Array = c.options
			var cur: Variant = inst.model.get_control(cname)
			var i := int(cur) if inst.def.id == "selector" else opts.find(cur)
			i = clampi(i + step, 0, opts.size() - 1) if absi(step) == 1 and inst.def.id != "multimeter" else posmod(i + step, opts.size())
			inst.model.set_control(cname, i if inst.def.id == "selector" else opts[i])
		"knob":
			nudge(id, cname, step)


func nudge(id: String, cname: String, steps: int, fine := false) -> void:
	var inst := bench.sim.graph.get_component(id)
	var c := control_def(id, cname)
	if c.get("type", "") == "select":
		operate(id, cname, steps)
		return
	var lo: float = c.get("min", 0.0)
	var hi: float = c.get("max", 1.0)
	var st: float = c.get("step", 0.02)
	var cur := float(inst.model.get_control(cname))
	var inc := st if fine else maxf(st, (hi - lo) / 60.0)
	if hi / maxf(lo, 0.001) > 1000.0 and lo > 0.0:            # wide ranges move logarithmically
		cur = clampf(cur * pow(1.15 if not fine else 1.01, steps), lo, hi)
	else:
		cur = clampf(snappedf(cur + inc * steps, st), lo, hi)
	inst.model.set_control(cname, cur)
