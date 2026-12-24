class_name Player
extends CharacterBody3D
## First-person body: acceleration-based movement, crouch, sprint, jump, head
## motion, footsteps, an interaction ray and carrying of lab objects.

signal prompt_changed(text: String)

const WALK := 2.5
const SPRINT := 4.4
const CROUCH := 1.3
const JUMP := 3.6
const REACH := 2.3
const STAND_H := 1.78
const CROUCH_H := 1.15

var head := Node3D.new()
var camera := Camera3D.new()
var ray := RayCast3D.new()
var active := true                   ## accepts input
var target: Interactable
var speed_now := 0.0
var _shape := CapsuleShape3D.new()
var _col := CollisionShape3D.new()
var _crouched := false
var _bob := 0.0
var _step := 0.0
var _look := Vector2.ZERO            ## yaw, pitch goal
var _smooth := Vector2.ZERO
var _prompt := ""
var _land := 0.0
var _air := false
var _held: Node3D
var _held_type := ""
var _held_rot := 0.0


func _init() -> void:
	name = "Player"
	collision_layer = 2
	collision_mask = 1
	_shape.radius = 0.28
	_shape.height = STAND_H
	_col.shape = _shape
	_col.position.y = STAND_H * 0.5
	add_child(_col)
	head.position.y = STAND_H - 0.12
	add_child(head)
	head.add_child(camera)
	camera.near = 0.03
	camera.far = 140.0
	ray.target_position = Vector3(0, 0, -REACH)
	ray.collision_mask = 1 | Interactable.LAYER
	ray.collide_with_areas = false
	camera.add_child(ray)
	floor_snap_length = 0.25
	var hand := OmniLight3D.new()          # faint fill so held objects stay readable
	hand.light_energy = 0.06
	hand.omni_range = 1.6
	hand.shadow_enabled = false
	camera.add_child(hand)


func _ready() -> void:
	camera.fov = Settings.get_value("fov")
	Settings.changed.connect(func(k: String) -> void:
		if k == "fov" or k == "":
			camera.fov = Settings.get_value("fov"))


func set_look(yaw: float, pitch: float) -> void:
	_look = Vector2(yaw, pitch)
	_smooth = _look
	rotation.y = yaw
	head.rotation.x = pitch


func look_angles() -> Vector2:
	return _look


func set_active(on: bool) -> void:
	active = on
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if not on:
		_set_prompt("")


func _unhandled_input(ev: InputEvent) -> void:
	if not active:
		return
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s := float(Settings.get_value("sensitivity")) * 0.01
		_look.x -= ev.screen_relative.x * s
		_look.y -= ev.screen_relative.y * s * (-1.0 if Settings.get_value("invert_y") else 1.0)
		_look.y = clampf(_look.y, -1.45, 1.45)
	elif ev.is_action_pressed("interact"):
		if target:
			target.use("interact")
	elif ev.is_action_pressed("primary"):
		if _held:
			_put_down()
		elif target:
			target.use("primary")
	elif ev.is_action_pressed("secondary"):
		if _held:
			_toggle_held()
		elif target:
			target.use("secondary")
	elif ev.is_action_pressed("rotate") and _held:
		_held_rot += PI / 8.0


func _physics_process(dt: float) -> void:
	var wish := Vector2.ZERO
	if active:
		wish = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var crouch := active and Input.is_action_pressed("crouch")
	if _crouched and not crouch and test_move(global_transform, Vector3.UP * (STAND_H - CROUCH_H)):
		crouch = true                       # no room to stand up
	_crouched = crouch
	var h := lerpf(_shape.height, CROUCH_H if crouch else STAND_H, 1.0 - exp(-12.0 * dt))
	_shape.height = h
	_col.position.y = h * 0.5
	var top := WALK
	if crouch:
		top = CROUCH
	elif active and Input.is_action_pressed("sprint") and wish.y < 0.1:
		top = SPRINT
	var dir := (transform.basis * Vector3(wish.x, 0, wish.y))
	var flat := Vector3(velocity.x, 0, velocity.z)
	var accel := 14.0 if is_on_floor() else 3.0
	if wish == Vector2.ZERO and is_on_floor():
		accel = 18.0
	flat = flat.move_toward(dir * top, accel * top * 0.55 * dt)
	velocity.x = flat.x
	velocity.z = flat.z
	if is_on_floor():
		if _air:
			_air = false
			_land = 1.0
			Sfx.play_at("step1", global_position, -4.0, 0.85)
		if active and Input.is_action_just_pressed("jump") and not crouch:
			velocity.y = JUMP
	else:
		_air = true
		velocity.y -= 9.8 * dt
	move_and_slide()
	speed_now = Vector2(velocity.x, velocity.z).length()
	_animate(dt, h)
	_update_target()
	if global_position.y < -5.0:              # safety net outside the building
		global_position = Vector3(1.8, 0.1, 0)
		velocity = Vector3.ZERO


func _animate(dt: float, h: float) -> void:
	_smooth = _smooth.lerp(_look, 1.0 - exp(-42.0 * dt))
	rotation.y = _smooth.x
	head.rotation.x = _smooth.y
	_land = move_toward(_land, 0.0, dt * 4.0)
	var bob := Vector3.ZERO
	if is_on_floor() and speed_now > 0.4:
		_bob += speed_now * dt * 2.05
		_step += speed_now * dt
		if _step > (1.15 if speed_now > 3.0 else 0.78):
			_step = 0.0
			Sfx.play_at("step%d" % randi_range(1, 4), global_position, -13.0 + speed_now * 1.6, randf_range(0.92, 1.08))
		if Settings.get_value("head_bob"):
			bob = Vector3(cos(_bob) * 0.008, absf(sin(_bob)) * 0.017, 0) * clampf(speed_now / WALK, 0.0, 1.3)
	head.position = head.position.lerp(Vector3(0, h - 0.12 - sin(_land * PI) * 0.035, 0) + bob, 1.0 - exp(-16.0 * dt))
	if _held:
		_held.position = _held.position.lerp(Vector3(0.24, -0.22, -0.5), 1.0 - exp(-14.0 * dt))
		_held.rotation = Vector3(-head.rotation.x, PI + _held_rot, 0)


func _update_target() -> void:
	var it: Interactable = null
	if active and ray.is_colliding():
		it = ray.get_collider() as Interactable
	target = it if it and it.enabled else null
	if _held:
		var where := "on the bench" if _bench_under() else "here"
		_set_prompt("[%s]  Put down %s %s      [%s]  Rotate%s" % [Settings.key_name("primary"), Bench.OBJECTS[_held_type][0].to_lower(), where,
			Settings.key_name("rotate"), "      [%s]  Switch" % Settings.key_name("secondary") if _held_type in ["flashlight", "heat_gun"] else ""])
	else:
		_set_prompt(target.prompt() if target else "")


func _set_prompt(t: String) -> void:
	if t != _prompt:
		_prompt = t
		prompt_changed.emit(t)


# --- carrying lab objects ------------------------------------------------------------

func pick_up(bench: Bench, oid: String) -> void:
	if _held:
		return
	var o := bench.object(oid)
	hold(o.type, o.on)
	bench.remove_object(oid)
	Sfx.ui("pickup")


## Puts an object into the player's hand (also used when a game is loaded).
func hold(type: String, on := false) -> void:
	_held_type = type
	_held = AssetLib.spawn("props/" + _held_type)
	_held.set_meta("on", on)
	for c in _held.find_children("*", "CollisionShape3D", true, false):
		c.queue_free()
	camera.add_child(_held)
	_held.position = Vector3(0.24, -0.5, -0.4)
	_held_rot = 0.0
	if _held_type == "flashlight":
		var s := SpotLight3D.new()
		s.name = "Beam"
		s.position = Vector3(0, 0.018, 0.06)
		s.rotation.y = PI
		s.spot_range = 9.0
		s.spot_angle = 24.0
		s.light_energy = 5.0
		s.shadow_enabled = true
		s.visible = on
		_held.add_child(s)


func is_carrying() -> bool:
	return _held != null


func held_type() -> String:
	return _held_type if _held else ""


func _toggle_held() -> void:
	if _held_type in ["flashlight", "heat_gun"]:
		var on := not bool(_held.get_meta("on"))
		_held.set_meta("on", on)
		if _held.has_node("Beam"):
			_held.get_node("Beam").visible = on
		Sfx.ui("switch")


func _bench_under() -> Workstation:
	if target == null or not target.get_parent() or not target.get_parent().get_parent() is Workstation:
		return null
	var ws := target.get_parent().get_parent() as Workstation
	return ws if ws.bench.kind == "bench" else null


func _put_down() -> void:
	var ws := _bench_under()
	if ws == null:
		Game.notify.emit("Point at a workbench to put the %s down." % Bench.OBJECTS[_held_type][0].to_lower(), 0)
		return
	var p: Variant = ws.plane_hit(camera.global_position, -camera.global_basis.z)
	if p == null:
		return
	var a := ws.bench.area * 0.5
	var o := ws.bench.add_object(_held_type, clampf(p.x * 1000.0, -a.x + 30.0, a.x - 30.0), clampf(p.z * 1000.0, -a.y + 30.0, a.y - 30.0),
		wrapf(rotation.y + PI + _held_rot - ws.surface.global_rotation.y, -PI, PI))
	o.on = _held.get_meta("on")
	ws.refresh_objects()
	_held.queue_free()
	_held = null
	Sfx.play_at("place", ws.surface.global_position)


## The object in the player's hand, for saving.
func held_state() -> Dictionary:
	return {"type": _held_type, "on": _held.get_meta("on")} if _held else {}
