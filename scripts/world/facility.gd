class_name Facility
extends Node3D
## Builds the training centre from data/world/*.json: shell, doors, lights,
## furniture, signs. Objects with a function are reported through signals.

signal use_requested(what: String, info: Dictionary)

const H := 3.2

var rooms := {}                       ## id -> {name, rect, lights_on, lamps, panels}
var workstations := {}                ## bench id -> Workstation
var monitors: Array[MeshInstance3D] = []
var screens := {}                     ## screen id -> MeshInstance3D
var _clock_hands: Array = []
var _lamp_off: StandardMaterial3D
var _doors: Array[Door] = []
var _fans: Array[Vector3] = []


func build() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/facility.json"))
	var shell := AssetLib.spawn("building/facility")
	add_child(shell)
	for g: MeshInstance3D in shell.find_children("glass_*", "MeshInstance3D", true, false):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for r: Dictionary in data.rooms:
		rooms[r.id] = {"id": r.id, "name": r.name, "rect": Rect2(r.rect[0], r.rect[1], r.rect[2] - r.rect[0], r.rect[3] - r.rect[1]),
			"on": true, "lamps": [], "panels": []}
	_build_doors(data.walls)
	_build_occluders(data.walls)
	_build_props(JSON.parse_string(FileAccess.get_file_as_string("res://data/world/props.json")))
	_hazard_sign("VIRTUAL 400 V TRAINING SYSTEM", Vector3(33.6, 1.93, 8.6), PI)
	_hazard_sign("VIRTUAL 230 V TRAINING WALL", Vector3(28.0, 2.15, 8.47), PI)
	_build_lights()
	_build_environment()
	_build_ambience()


func room_at(p: Vector3) -> String:
	for id: String in rooms:
		if rooms[id].rect.has_point(Vector2(p.x, p.z)):
			return id
	return ""


# --- doors and signs ----------------------------------------------------------

func _build_doors(walls: Array) -> void:
	for w: Dictionary in walls:
		if w.axis != "x":
			continue
		for o: Array in w.open:
			var north: bool = w.at < 0.0
			var cx: float = (o[1] + o[2]) * 0.5
			if o[0] == "d":
				var d := Door.new()
				add_child(d)
				d.position = Vector3(o[1] + 0.05, 0, w.at)
				d.setup(o[2] - o[1] - 0.1, 2 if o[2] - o[1] > 1.4 else 1)
				_doors.append(d)
			if o[0] in ["d", "o"]:
				var id := room_at(Vector3(cx, 0, w.at + (-1.0 if north else 1.0)))
				_sign(rooms[id].name, Vector3(cx, 2.40 if o[0] == "d" else 2.8, w.at + (0.085 if north else -0.085)), 0.0 if north else PI)


## Solid wall parts hide whole rooms from the renderer. Interior windows and
## doorways stay open; closed doors carry their own occluder.
func _build_occluders(walls: Array) -> void:
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	for w: Dictionary in walls:
		var spans: Array[Vector2] = []
		var at := float(w.from)
		var open: Array = (w.open as Array).filter(func(o: Array) -> bool: return o[0] != "w")
		open.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
		for o: Array in open:
			spans.append(Vector2(at, o[1]))
			at = o[2]
		spans.append(Vector2(at, w.to))
		for sp in spans:
			var base := v.size()
			for c: Vector2 in [Vector2(sp.x, 0), Vector2(sp.y, 0), Vector2(sp.y, H), Vector2(sp.x, H)]:
				v.append(Vector3(c.x, c.y, w.at) if w.axis == "x" else Vector3(w.at, c.y, c.x))
			ix.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(v, ix)
	var oi := OccluderInstance3D.new()
	oi.occluder = occ
	add_child(oi)


func _sign(text: String, pos: Vector3, yaw: float) -> void:
	var s := AssetLib.spawn("props/room_sign")
	s.position = pos
	s.rotation.y = yaw
	s.scale = Vector3(3.1, 1.7, 1.0)
	add_child(s)
	var l := Label3D.new()
	l.text = text
	l.font = UiKit.font("bold")
	l.font_size = 64
	l.pixel_size = 0.0012
	l.outline_size = 0
	l.modulate = Color(0.93, 0.96, 1.0)
	l.position = Vector3(0, 0, 0.014).rotated(Vector3.UP, yaw) + pos
	l.rotation.y = yaw
	l.width = 960
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.shaded = true
	l.line_spacing = -14
	var chars := text.length()
	l.font_size = 64 if chars < 26 else 52
	add_child(l)


## Yellow notice: everything on this installation is simulated.
func _hazard_sign(text: String, pos: Vector3, yaw: float) -> void:
	var plate := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 0.16, 0.008)
	plate.mesh = box
	plate.material_override = MaterialLib.get_material("safety_yellow")
	plate.position = pos
	plate.rotation.y = yaw
	plate.visibility_range_end = 25.0
	add_child(plate)
	var l := Label3D.new()
	l.text = text
	l.font = UiKit.font("bold")
	l.font_size = 48
	l.outline_size = 0
	l.pixel_size = 0.0009
	l.modulate = Color(0.06, 0.06, 0.07)
	l.shaded = true
	l.position = pos + Vector3(0, 0, 0.006).rotated(Vector3.UP, yaw)
	l.rotation.y = yaw
	add_child(l)


# --- furniture and equipment ----------------------------------------------------

func _build_props(list: Array) -> void:
	for p: Array in list:
		var asset: String = p[0]
		var ex: Dictionary = p[5]
		var n := AssetLib.spawn("props/" + asset)
		n.position = Vector3(p[1], p[2], p[3])
		n.rotation.y = deg_to_rad(p[4])
		add_child(n)
		if ex.has("print"):
			(AssetLib.find_node(n, "dyn_print") as MeshInstance3D).set_surface_override_material(0, MaterialLib.get_material("T_faces/" + String(ex.print)))
		if ex.has("screen"):
			screens[ex.screen] = AssetLib.find_node(n, "dyn_screen")
		if asset == "monitor":
			monitors.append(AssetLib.find_node(n, "dyn_screen"))
		if asset == "wall_clock":
			_clock_hands.append([AssetLib.find_node(n, "dyn_hour"), AssetLib.find_node(n, "dyn_minute")])
		if ex.get("fan", false):
			_fans.append(n.position + Vector3.UP * 0.2)
		if ex.has("bench"):
			var ws := Workstation.new()
			ws.name = "Workstation_" + String(ex.bench)
			add_child(ws)
			ws.setup(Game.benches[ex.bench], n, asset)
			ws.focus_requested.connect(func() -> void: use_requested.emit("bench", {"id": ws.bench.id}))
			workstations[ex.bench] = ws
		if ex.has("motor") or ex.has("conveyor"):
			var m := MachineProp.new()
			add_child(m)
			m.setup(Game.benches[ex.get("motor", ex.get("conveyor"))], n, "motor" if ex.has("motor") else "conveyor")
		if ex.has("use"):
			_make_usable(n, asset, ex.use)


const USES := {
	"computer": ["computer", "Use", Vector3(0.6, 0.55, 0.35), Vector3(0, 0.26, 0.05)],
	"career": ["career desk", "Open", Vector3(2.7, 1.3, 1.0), Vector3(0, 0.6, -0.2)],
	"lesson": ["lesson console", "Open", Vector3(0.7, 0.7, 0.6), Vector3(0, 1.05, 0)],
	"present": ["project presentation", "Open", Vector3(0.7, 0.7, 0.6), Vector3(0, 1.05, 0)],
	"storage": ["parts store", "Open", Vector3(0.95, 0.95, 0.5), Vector3(0, 0.45, 0)],
	"solder": ["soldering station", "Use", Vector3(0.9, 0.5, 0.6), Vector3(0, 0.2, 0)],
	"router": ["Wi-Fi router", "Inspect", Vector3(0.3, 0.3, 0.25), Vector3(0, 0.1, 0)],
	"broker": ["MQTT broker", "Inspect", Vector3(0.35, 0.2, 0.35), Vector3(0, 0.05, 0)],
}


func _make_usable(n: Node3D, _asset: String, use: Dictionary) -> void:
	var u: Array = USES[use.type]
	var it := Interactable.box(u[2], u[3], u[0], u[1])
	n.add_child(it)
	it.used.connect(func(_k: String) -> void: use_requested.emit(use.type, {"node": n}))


# --- lighting -------------------------------------------------------------------

func _build_lights() -> void:
	_lamp_off = (MaterialLib.get_material("lamp_emit").duplicate() as StandardMaterial3D)
	_lamp_off.emission_enabled = false
	_lamp_off.albedo_color = Color(0.62, 0.64, 0.66)
	for id: String in rooms:
		var r: Rect2 = rooms[id].rect
		var shop: bool = id in ["industrial", "installation", "storage"]
		var nx := maxi(1, roundi(r.size.x / (5.0 if id == "corridor" else 3.2)))
		var nz := maxi(1, roundi(r.size.y / 3.4))
		for i in nx:
			for j in nz:
				var c := Vector3(r.position.x + r.size.x * (i + 0.5) / nx, H, r.position.y + r.size.y * (j + 0.5) / nz)
				var fix := AssetLib.spawn("props/" + ("workshop_light" if shop else "ceiling_light"))
				fix.position = c
				add_child(fix)
				rooms[id].panels.append(AssetLib.find_node(fix, "lamp"))
				var l := AreaLight3D.new()
				l.area_size = Vector2(1.2, 0.3)
				l.area_range = 7.5
				l.light_color = Color(1.0, 0.965, 0.92)
				l.light_energy = 2.4 if not shop else 2.8
				l.area_attenuation = 1.0
				l.rotation.x = -PI / 2.0
				l.position = c - Vector3(0, 0.05 if not shop else 0.37, 0)
				l.distance_fade_enabled = true
				l.distance_fade_begin = 22.0
				l.distance_fade_length = 6.0
				l.shadow_blur = 1.5
				add_child(l)
				rooms[id].lamps.append(l)
		# light returned by floor and walls; keeps the ceiling from going dark
		var bx := maxi(1, roundi(r.size.x / 7.0))
		for i in bx:
			var o := OmniLight3D.new()
			o.position = Vector3(r.position.x + r.size.x * (i + 0.5) / bx, 0.55, r.get_center().y)
			o.omni_range = 6.0
			o.omni_attenuation = 0.7
			o.light_energy = 0.55
			o.light_specular = 0.0
			o.light_color = Color(1.0, 0.97, 0.93)
			o.distance_fade_enabled = true
			o.distance_fade_begin = 16.0
			o.distance_fade_length = 5.0
			add_child(o)
			rooms[id].lamps.append(o)
		var probe := ReflectionProbe.new()
		probe.size = Vector3(r.size.x + 0.1, H + 0.2, r.size.y + 0.1)
		probe.position = Vector3(r.get_center().x, H * 0.5, r.get_center().y)
		probe.interior = true
		probe.box_projection = true
		probe.enable_shadows = false
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		probe.ambient_color = Color(0.86, 0.90, 0.97)
		probe.ambient_color_energy = 0.42
		probe.blend_distance = 0.3
		add_child(probe)
		_light_switch(id)


## Every room has a working light switch next to its entrance. The state feeds
## the ambient illuminance of the sensors on the benches in that room.
func _light_switch(id: String) -> void:
	if id == "corridor":
		return
	var r: Rect2 = rooms[id].rect
	var north := r.position.y < 0.0
	var x := r.position.x + 0.55
	for d in _doors:
		if r.has_point(Vector2(d.position.x + 0.4, d.position.z + (-0.5 if north else 0.5))):
			x = d.position.x - 0.3
	var sw := AssetLib.spawn("components/wall_switch")
	sw.position = Vector3(x, 1.12, -1.482 if north else 1.482)
	sw.rotation = Vector3(-PI / 2.0 if north else PI / 2.0, 0, PI if north else 0.0)
	add_child(sw)
	var it := Interactable.box(Vector3(0.16, 0.16, 0.16), Vector3.ZERO, "lights", "Switch")
	it.position = sw.position
	it.prompt_fn = func() -> String: return "[%s]  Lights %s" % [Settings.key_name("interact"), "off" if rooms[id].on else "on"]
	it.used.connect(func(_k: String) -> void: set_room_lights(id, not rooms[id].on))
	add_child(it)


func set_room_lights(id: String, on: bool) -> void:
	rooms[id].on = on
	Sfx.play_at("switch", Vector3(rooms[id].rect.get_center().x, 1.5, rooms[id].rect.get_center().y))
	for l: Light3D in rooms[id].lamps:
		l.visible = on
	for m: MeshInstance3D in rooms[id].panels:
		m.set_surface_override_material(0, MaterialLib.get_material("lamp_emit") if on else _lamp_off)
	for b: Bench in Game.benches.values():
		if b.room == id:
			b.room_light = 420.0 if on else 35.0


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.30, 0.47, 0.72)
	sm.sky_horizon_color = Color(0.74, 0.80, 0.86)
	sm.ground_horizon_color = Color(0.66, 0.68, 0.68)
	sm.ground_bottom_color = Color(0.35, 0.36, 0.36)
	sm.sun_angle_max = 8.0
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.86, 0.90, 0.97)
	e.ambient_light_energy = 0.42
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 0.94
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.08
	e.adjustment_saturation = 1.16
	e.glow_enabled = true
	e.glow_intensity = 0.35
	e.glow_bloom = 0.0
	for lv in 7:                     # narrow halo, wide levels wash out close-ups
		e.set_glow_level(lv, [0.0, 1.0, 0.7, 0.25, 0.0, 0.0, 0.0][lv])
	e.glow_hdr_threshold = 1.3
	we.environment = e
	we.name = "WorldEnvironment"
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-38, 152, 0)
	sun.light_energy = 1.3
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.directional_shadow_max_distance = 20.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	apply_quality()
	Settings.changed.connect(func(k: String) -> void:
		if k in ["quality", "shadows", ""]:
			apply_quality())


func apply_quality() -> void:
	var q: int = Settings.get_value("quality")
	var sh: int = Settings.get_value("shadows")
	var e: Environment = (get_node("WorldEnvironment") as WorldEnvironment).environment
	e.ssao_enabled = q >= 1
	e.ssao_radius = 0.7
	e.ssao_intensity = 1.8
	e.ssil_enabled = q >= 3
	e.ssr_enabled = q >= 3
	e.glow_enabled = q >= 1
	RenderingServer.environment_set_ssao_quality([RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_MEDIUM, RenderingServer.ENV_SSAO_QUALITY_HIGH][q], q < 3, 0.5, 2, 30.0, 45.0)
	(get_node("Sun") as DirectionalLight3D).shadow_enabled = sh >= 1
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096, 4096][sh], true)
	get_viewport().positional_shadow_atlas_size = [0, 2048, 4096, 8192][sh]
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][sh])
	for id: String in rooms:
		var k := 0
		for l: Light3D in rooms[id].lamps:
			if l is OmniLight3D:
				continue
			# one lamp in two casts shadows at medium, all of them above
			l.shadow_enabled = sh >= 2 or (sh == 1 and k % 2 == 0)
			l.distance_fade_shadow = [0.0, 7.0, 10.0, 16.0][sh]
			k += 1


func _build_ambience() -> void:
	for p in _fans:
		Sfx.loop_at("pc_fan", p, self, -14.0, 3.5)
	for id: String in ["basic_lab", "iot_lab", "industrial", "classroom", "corridor", "presentation"]:
		var c: Vector2 = rooms[id].rect.get_center()
		Sfx.loop_at("ambience", Vector3(c.x, 2.8, c.y), self, -10.0, 12.0, "Ambience")


func _process(_dt: float) -> void:
	if Engine.get_process_frames() % 60 == 0:
		var t := Time.get_time_dict_from_system()
		for h: Array in _clock_hands:
			(h[0] as Node3D).rotation.z = -TAU * (t.hour % 12 + t.minute / 60.0) / 12.0
			(h[1] as Node3D).rotation.z = -TAU * t.minute / 60.0
