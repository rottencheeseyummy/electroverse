class_name ComponentVisual
extends Node3D
## 3D view of one component. Every animated part follows model.visual(), i.e.
## the solved circuit; nothing here decides whether something is on.

const COLORS := {"red": Color(1.0, 0.09, 0.05), "green": Color(0.1, 1.0, 0.22), "blue": Color(0.10, 0.25, 1.0),
	"yellow": Color(1.0, 0.72, 0.05), "white": Color(0.95, 0.97, 1.0), "orange": Color(1.0, 0.42, 0.05)}
const BAND := ["#0b0b0c", "#5a2d12", "#c4161c", "#e56a12", "#e8c11c", "#1c8a3a", "#1c4fb0", "#7a3fa0", "#7d8086", "#efefec"]
const PRESS_DEPTH := {"push_button": 0.0009, "estop": 0.006, "pb_start": 0.003, "pb_stop": 0.003, "overload_relay": 0.0015, "contactor": 0.003}

const SEGMENTS := ["a", "b", "c", "d", "e", "f", "g", "dp"]

var inst: ComponentInstance
var mesh: Node3D
var controls := {}                   ## control name -> Node3D hot spot
var _nodes := {}
var _rest := {}
var _mats := {}
var _light: OmniLight3D
var _snd: AudioStreamPlayer3D
var _labels := {}
var _last := {}
var _smoke: GPUParticles3D
var _scope: ScopeScreen


func setup(p_inst: ComponentInstance) -> void:
	inst = p_inst
	name = "Vis_" + inst.id
	mesh = AssetLib.spawn("components/" + inst.def.mesh)
	add_child(mesh)
	for n: Node3D in mesh.find_children("dyn_*", "Node3D", true, false):
		_nodes[String(n.name)] = n
		_rest[String(n.name)] = n.transform
	for m: MeshInstance3D in mesh.find_children("*", "MeshInstance3D", true, false):
		m.lod_bias = 2.0
		m.visibility_range_end = 14.0 if inst.def.size.length() < 60.0 else 30.0
	_map_controls()
	_build_displays()
	_param_look()


func _map_controls() -> void:
	for c: Dictionary in inst.def.controls:
		var n := ""
		match c.type:
			"momentary":
				n = "dyn_press" if c.name in ["press", "reset"] else ""
			"toggle":
				n = "dyn_lever" if c.name != "latched" else "dyn_press"
				if inst.def.model == "dip_switch":
					n = "dyn_bit" + c.name
				elif c.name == "jam":
					n = ""
			"knob":
				n = "dyn_knob_" + c.name
			"select":
				n = "dyn_lever" if c.name == "pos" else "dyn_knob_" + c.name
		if inst.def.model == "oscilloscope":
			n = "dyn_knob_" + {"v1": "s52", "v2": "s92", "tdiv": "s134", "pos1": "p52", "pos2": "p92", "trig": "p134"}.get(c.name, "")
		if _nodes.has(n):
			controls[c.name] = _nodes[n]


func _own_material(node: Node3D, surface := 0) -> StandardMaterial3D:
	var k := "%s#%d" % [node.name, surface]
	if not _mats.has(k):
		var mi := node as MeshInstance3D
		var m := (mi.get_surface_override_material(surface) as StandardMaterial3D).duplicate() as StandardMaterial3D
		mi.set_surface_override_material(surface, m)
		_mats[k] = m
	return _mats[k]


# --- displays ---------------------------------------------------------------------

func _screen_label(key: String, node: Node3D, size_px: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER, off := Vector2.ZERO) -> Label3D:
	var box := (node as MeshInstance3D).get_aabb()
	var flat := box.size.y < box.size.z          # lies on the bench, faces up
	var l := Label3D.new()
	l.font = UiKit.font("mono")
	l.font_size = size_px
	l.pixel_size = 0.0001
	l.outline_size = 0
	l.modulate = color
	l.shaded = false
	l.horizontal_alignment = align
	l.no_depth_test = false
	l.position = box.get_center() + (Vector3(off.x, box.size.y * 0.5 + 0.0005, off.y) if flat else Vector3(off.x, -off.y, box.size.z * 0.5 + 0.0005))
	if flat:
		l.rotation.x = -PI / 2.0
	l.visibility_range_end = 5.0
	node.add_child(l)
	_labels[key] = l
	return l


func _build_displays() -> void:
	var s: Node3D = _nodes.get("dyn_screen")
	if s == null:
		return
	match inst.def.id:
		"multimeter":
			_own_material(s).albedo_color = Color(0.60, 0.66, 0.56, 1.0)
			_mats["dyn_screen#0"].transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			_screen_label("text", s, 190, Color(0.05, 0.07, 0.06), HORIZONTAL_ALIGNMENT_RIGHT, Vector2(0.014, 0.002))
			_screen_label("unit", s, 70, Color(0.05, 0.07, 0.06), HORIZONTAL_ALIGNMENT_LEFT, Vector2(0.0165, 0.004))
			_screen_label("mode", s, 48, Color(0.05, 0.07, 0.06), HORIZONTAL_ALIGNMENT_LEFT, Vector2(-0.0265, -0.0095))
			_labels.mode.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		"bench_psu":
			_screen_label("volts", s, 250, Color(0.35, 1.0, 0.45), HORIZONTAL_ALIGNMENT_RIGHT, Vector2(0.018, -0.011))
			_screen_label("amps", s, 250, Color(1.0, 0.62, 0.18), HORIZONTAL_ALIGNMENT_RIGHT, Vector2(0.018, 0.012))
			_screen_label("cc", s, 90, Color(1.0, 0.35, 0.2), HORIZONTAL_ALIGNMENT_LEFT, Vector2(0.026, 0.0))
		"function_generator":
			_screen_label("text", s, 100, Color(0.4, 0.85, 1.0))
		"lcd1602":
			_screen_label("text", s, 105, Color(0.92, 0.97, 1.0), HORIZONTAL_ALIGNMENT_LEFT, Vector2(-0.0292, 0))
		"oled":
			_screen_label("text", s, 26, Color(0.72, 0.92, 1.0), HORIZONTAL_ALIGNMENT_LEFT, Vector2(-0.0100, 0))
		"oscilloscope":
			_scope = ScopeScreen.new()
			_scope.setup(inst)
			var vp := SubViewport.new()
			vp.size = Vector2i(560, 360)
			vp.disable_3d = true
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			_scope.size = Vector2(560, 360)
			vp.add_child(_scope)
			add_child(vp)
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_texture = vp.get_texture()
			(s as MeshInstance3D).set_surface_override_material(0, m)


## Looks that depend on parameters: resistor bands, LED colour, capacitor size.
func _param_look() -> void:
	if inst.def.id == "resistor":
		var ohms := inst.num("ohms", 220.0)
		var e := floori(log(maxf(ohms, 0.1)) / log(10.0)) - 1
		var sig := roundi(ohms / pow(10.0, e))
		if sig >= 100:
			sig /= 10
			e += 1
		var cols := [BAND[clampi(sig / 10, 0, 9)], BAND[sig % 10], BAND[clampi(e, 0, 9)] if e >= 0 else "#c49a3a", "#c49a3a"]
		for mi: MeshInstance3D in mesh.find_children("*", "MeshInstance3D", true, false):
			for k in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(k)
				if src and src.resource_name.begins_with("band"):
					var m := (MaterialLib.get_material("band1").duplicate() as StandardMaterial3D)
					m.albedo_color = Color(cols[int(src.resource_name.substr(4)) - 1])
					mi.set_surface_override_material(k, m)
	if inst.params.has("color") and _nodes.has("dyn_lens"):
		var c: Color = COLORS.get(inst.params.color, Color.WHITE)
		var m := _own_material(_nodes.dyn_lens)
		m.albedo_color = Color(c.r * 0.8 + 0.15, c.g * 0.8 + 0.15, c.b * 0.8 + 0.15, 0.82)


func params_changed() -> void:
	_param_look()
	_last.clear()


# --- live state ---------------------------------------------------------------------

func refresh(dt: float) -> void:
	var v := inst.model.visual()
	for k: String in v:
		_apply(k, v[k], v, dt)
	if _scope:
		_scope.queue_redraw()
	_apply_damage()


func _changed(k: String, val: Variant) -> bool:
	if _last.has(k) and _last[k] == val:
		return false
	_last[k] = val
	return true


func _apply(k: String, val: Variant, v: Dictionary, dt: float) -> void:
	match k:
		"brightness":
			var lens: Node3D = _nodes.get("dyn_filament", _nodes.get("dyn_lens"))
			if lens and _changed(k, snappedf(float(val), 0.01)):
				_glow(lens, v.get("color", Color.WHITE), float(val), {"led": 0.35, "rgb_led": 0.35, "pilot_lamp": 0.45}.get(inst.def.id, 2.6))
		"knob":
			for c: String in controls:
				if String(controls[c].name).begins_with("dyn_knob"):
					_turn(c, lerpf(-135.0, 135.0, float(val)))
		"mode_index":
			_turn("mode", -100.0 + 200.0 * float(val) / 7.0)
		"set_v":
			_turn("volts", -140.0 + 280.0 * float(val) / 30.0)
		"set_i":
			_turn("limit", -140.0 + 280.0 * float(val) / 5.0)
		"pressed":
			_press(bool(val), dt)
		"bits":
			for i in 4:
				var n: Node3D = _nodes.get("dyn_bit%d" % (i + 1))
				if n:
					n.position.z = (_rest[String(n.name)] as Transform3D).origin.z + (-0.0014 if (int(val) >> i) & 1 else 0.0014)
		"rpm":
			_spin(float(val), dt)
		"angle":
			if _nodes.has("dyn_horn"):
				_nodes.dyn_horn.rotation.y = deg_to_rad(float(val) - 90.0)
		"segments":
			for i in 8:
				var n: Node3D = _nodes.get("dyn_seg_" + SEGMENTS[i])
				var lit: float = snappedf(float(val[i]), 0.02) if i < (val as PackedFloat32Array).size() else 0.0
				if n and _changed("seg%d" % i, lit):
					var m := _own_material(n)
					m.albedo_color = Color(0.16, 0.07, 0.07).lerp(Color(1, 0.12, 0.08), clampf(lit, 0, 1))
					m.emission_enabled = lit > 0.02
					m.emission = Color(1, 0.08, 0.05)
					m.emission_energy_multiplier = 2.2 * lit
		"power", "on", "run", "led", "tx", "rx", "wifi":
			_state(k, bool(val))
		"in", "out":
			for a: String in val:
				_indicator("dyn_%s%s" % [k, a.substr(1)], bool(val[a]), COLORS.green)
		"pos":
			if _nodes.has("dyn_lever") and inst.def.id == "selector":
				_nodes.dyn_lever.rotation.y = deg_to_rad([40.0, 0.0, -40.0][int(val)])
		"freq":
			_buzz(float(val))
		"temp":
			_heat(float(val))
		"volts", "amps", "text", "unit", "cc":
			_display(k, val, v)
		"mode":
			if _labels.has("mode"):
				_labels.mode.text = String(val) if val != "OFF" else ""
		"beep":
			_buzz(2000.0 if val else 0.0)
		"backlight":
			if _nodes.has("dyn_screen") and _changed(k, val):
				var m := _own_material(_nodes.dyn_screen)
				m.albedo_color = Color(0.06, 0.22, 0.75) if val else Color(0.05, 0.10, 0.16)
				m.emission_enabled = bool(val)
				m.emission = Color(0.03, 0.14, 0.62)
				m.emission_energy_multiplier = 0.8
		"tripped":
			_indicator("dyn_ind_trip", bool(val), COLORS.red)


func _display(k: String, val: Variant, v: Dictionary) -> void:
	if not _labels.has(k):
		return
	var t := ""
	match k:
		"volts": t = ("%05.2f V" % float(val)) if v.get("on", false) else "%05.2f V" % float(v.get("set_v", 0.0))
		"amps": t = ("%05.3f A" % float(val)) if v.get("on", false) else "%05.3f A" % float(v.get("set_i", 0.0))
		"cc": t = ("C.C" if val else "C.V") if v.get("on", false) else "OFF"
		_: t = String(val)
	if k == "text" and v.get("power", true) == false:
		t = ""
	var l: Label3D = _labels[k]
	if l.text != t:
		l.text = t
	if k == "cc":
		l.modulate = Color(1.0, 0.35, 0.2) if val and v.get("on", false) else Color(0.45, 0.85, 1.0)


func _glow(n: Node3D, c: Color, b: float, light_range: float) -> void:
	var m := _own_material(n)
	m.emission_enabled = b > 0.005
	m.emission = c
	m.emission_energy_multiplier = (2.6 if light_range < 1.0 else 6.0) * pow(b, 0.6)
	if b > 0.02:
		if _light == null:
			_light = OmniLight3D.new()
			_light.shadow_enabled = false
			_light.distance_fade_enabled = true
			_light.distance_fade_begin = 7.0
			_light.distance_fade_length = 2.0
			n.add_child(_light)
			_light.position = Vector3(0, 0.012, 0)
		_light.visible = true
		_light.light_color = c
		_light.omni_range = light_range
		_light.light_energy = (0.05 if light_range < 1.0 else 1.6) * b
	elif _light:
		_light.visible = false


func _indicator(node: String, on: bool, c: Color) -> void:
	var n: Node3D = _nodes.get(node)
	if n == null or not _changed(node, on):
		return
	var m := _own_material(n)
	m.albedo_color = c if on else Color(c.r * 0.25 + 0.05, c.g * 0.25 + 0.05, c.b * 0.25 + 0.05)
	m.emission_enabled = on
	m.emission = c
	m.emission_energy_multiplier = 3.0


func _state(k: String, on: bool) -> void:
	match k:
		"power":
			_indicator("dyn_ind_pwr", on, COLORS.red if inst.def.model != "plc" else COLORS.green)
			if inst.def.id == "oled" and _changed("oledp", on):
				_own_material(_nodes.dyn_screen).albedo_color = Color(0.01, 0.01, 0.02)
		"on":
			_indicator("dyn_ind_on", on, COLORS.green)
			_indicator("dyn_ind_pwr", on, COLORS.green)
			_lever(on)
			if inst.def.model == "contactor" and _nodes.has("dyn_press"):
				_nodes.dyn_press.position.y = (_rest.dyn_press as Transform3D).origin.y - (0.003 if on else 0.0)
		"run":
			_indicator("dyn_ind_run", on, COLORS.green)
			if inst.def.model == "plc":
				_lever(on)
		"led":
			_indicator("dyn_ind_led", on, COLORS.yellow if inst.def.id != "esp32" else COLORS.blue)
		"tx", "rx":
			_indicator("dyn_ind_" + k, on, COLORS.yellow)


## Lever pose per device: rockers tilt, rotary isolators turn, breakers flip.
func _lever(on: bool) -> void:
	var n: Node3D = _nodes.get("dyn_lever")
	if n == null or not _changed("lever", on):
		return
	var r: Transform3D = _rest.dyn_lever
	match inst.def.id:
		"supply_3ph", "supply_1ph":
			n.rotation.y = 0.0 if on else PI * 0.5
		"mcb1", "mcb3":
			n.rotation.x = -0.45 if on else 0.55
		"limit_switch":
			n.rotation.x = 0.35 if on else 0.0
		"toggle_switch":
			n.rotation.z = 0.35 if on else -0.35
		"wall_switch", "wall_switch_2way":
			n.rotation.x = -0.07 if on else 0.07
		"plc":
			n.position.z = r.origin.z + (-0.003 if on else 0.003)
		"battery_holder":
			n.position.x = r.origin.x + (0.002 if on else -0.002)
		_:
			n.rotation.x = -0.18 if on else 0.18


func _press(down: bool, dt: float) -> void:
	var n: Node3D = _nodes.get("dyn_press")
	if n:
		var depth: float = PRESS_DEPTH.get(inst.def.id, 0.001)
		var y: float = (_rest.dyn_press as Transform3D).origin.y - (depth if down else 0.0)
		n.position.y = lerpf(n.position.y, y, 1.0 - exp(-40.0 * dt))


func _turn(control: String, deg: float) -> void:
	var n: Node3D = controls.get(control)
	if n == null or not _changed("turn" + control, snappedf(deg, 0.5)):
		return
	var b: Transform3D = _rest[String(n.name)]
	var on_top := inst.def.id not in ["bench_psu", "function_generator", "oscilloscope"]
	n.basis = b.basis * Basis(Vector3.UP if on_top else Vector3.BACK, deg_to_rad(-deg))


func _spin(rpm: float, dt: float) -> void:
	var n: Node3D = _nodes.get("dyn_rotor")
	if n == null:
		return
	var axis := Vector3.UP if inst.def.id in ["water_pump", "motor3"] else Vector3.BACK
	n.rotate_object_local(axis, clampf(rpm, -2400.0, 2400.0) / 60.0 * TAU * dt)
	if inst.def.id == "motor3":
		return                                     # the floor machine makes the sound
	if absf(rpm) > 60.0:
		_sound("motor_small", clampf(absf(rpm) / 6000.0, 0.35, 1.8), -12.0)
	elif _snd and _snd.playing and _snd.get_meta("n") == "motor_small":
		_snd.stop()


func _buzz(freq: float) -> void:
	if freq > 20.0:
		_sound("tone_1k", clampf(freq / 1000.0, 0.05, 8.0), -9.0)
	elif _snd and _snd.playing and _snd.get_meta("n") == "tone_1k":
		_snd.stop()


func _sound(n: String, pitch: float, db: float) -> void:
	if _snd == null:
		_snd = Sfx.loop_at(n, Vector3.ZERO, self, db, 3.0)
	_snd.pitch_scale = pitch
	if not _snd.playing:
		_snd.play()


## Overheated parts darken and glow slightly.
func _heat(t: float) -> void:
	if not _changed("temp", snappedf(t, 5.0)):
		return
	var k := clampf((t - 90.0) / 160.0, 0.0, 1.0)
	for m: MeshInstance3D in mesh.find_children("*_body", "MeshInstance3D", true, false):
		m.material_overlay = null
		if k > 0.02:
			var o := StandardMaterial3D.new()
			o.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			o.albedo_color = Color(0.12, 0.05, 0.02, 0.65 * k)
			o.emission_enabled = t > 160.0
			o.emission = Color(1.0, 0.25, 0.05)
			o.emission_energy_multiplier = 0.6 * k
			m.material_overlay = o


func _apply_damage() -> void:
	var bad := inst.is_failed()
	if not _changed("failed", bad):
		return
	if bad:
		for m: MeshInstance3D in mesh.find_children("*", "MeshInstance3D", true, false):
			var o := StandardMaterial3D.new()
			o.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			o.albedo_color = Color(0.03, 0.025, 0.02, 0.72)
			m.material_overlay = o
		if inst.def.model != "fuse":
			_puff()
	else:
		for m: MeshInstance3D in mesh.find_children("*", "MeshInstance3D", true, false):
			m.material_overlay = null


func _puff() -> void:
	if _smoke == null:
		_smoke = GPUParticles3D.new()
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3.UP
		pm.spread = 14.0
		pm.initial_velocity_min = 0.06
		pm.initial_velocity_max = 0.14
		pm.gravity = Vector3(0, 0.05, 0)
		pm.scale_min = 0.5
		pm.scale_max = 1.4
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(0.75, 0.75, 0.76, 0.0), Color(0.72, 0.72, 0.74, 0.32), Color(0.7, 0.7, 0.72, 0.0)])
		g.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
		var gt := GradientTexture1D.new()
		gt.gradient = g
		pm.color_ramp = gt
		_smoke.process_material = pm
		var q := QuadMesh.new()
		q.size = Vector2(0.035, 0.035)
		var m := StandardMaterial3D.new()
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var rg := GradientTexture2D.new()
		rg.fill = GradientTexture2D.FILL_RADIAL
		rg.fill_from = Vector2(0.5, 0.5)
		rg.fill_to = Vector2(0.5, 0.0)
		var g2 := Gradient.new()
		g2.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
		rg.gradient = g2
		m.albedo_texture = rg
		q.material = m
		_smoke.draw_pass_1 = q
		_smoke.amount = 26
		_smoke.lifetime = 2.2
		_smoke.one_shot = true
		_smoke.explosiveness = 0.35
		add_child(_smoke)
	_smoke.restart()


# --- picking --------------------------------------------------------------------------

## Control hit by a ray given in this node's space, or "".
func control_at(from: Vector3, dir: Vector3) -> String:
	var best := ""
	var bd := INF
	for c: String in controls:
		var n: MeshInstance3D = controls[c]
		var inv := (transform_to_self(n)).affine_inverse()
		var box := n.get_aabb().grow(0.0025)
		var hit: Variant = box.intersects_ray(inv * from, (inv.basis * dir).normalized())
		if hit != null:
			var d := (transform_to_self(n) * (hit as Vector3)).distance_to(from)
			if d < bd:
				bd = d
				best = c
	return best


func transform_to_self(n: Node3D) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != self and p is Node3D:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


func body_box() -> AABB:
	var s := inst.def.size * 0.001
	var r := Bench.local_rect(inst.def)
	return AABB(Vector3(r.position.x * 0.001, 0, r.position.y * 0.001), Vector3(r.size.x * 0.001, s.y, r.size.y * 0.001))
