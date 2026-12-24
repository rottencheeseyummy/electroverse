class_name Door
extends Node3D
## Hinged door leaf with collision. Opens away from the person using it.

var _angle := 0.0
var _target := 0.0
var _leaves: Array[Node3D] = []
var _normal_axis_z := true
var is_open := false


## width: clear opening. leaves: 1 or 2. The node origin sits at the hinge side.
func setup(width: float, leaves: int) -> void:
	for k in leaves:
		var pivot := Node3D.new()
		add_child(pivot)
		var leaf := AssetLib.spawn("props/door_leaf")
		var w := width / leaves
		leaf.scale.x = w / 1.05
		pivot.add_child(leaf)
		if k == 1:
			pivot.position.x = width
			leaf.rotation.y = PI
		_leaves.append(pivot)
	var it := Interactable.box(Vector3(width, 2.1, 0.3), Vector3(width * 0.5, 1.05, 0), "door", "Open")
	it.prompt_fn = func() -> String: return "[%s]  %s door" % [Settings.key_name("interact"), "Close" if is_open else "Open"]
	it.used.connect(func(_k: String) -> void: toggle(get_viewport().get_camera_3d().global_position))
	add_child(it)
	set_physics_process(false)


func toggle(from: Vector3) -> void:
	is_open = not is_open
	if is_open:
		_target = 1.65 if to_local(from).z > 0.0 else -1.65
	else:
		_target = 0.0
	Sfx.play_at("door_open" if is_open else "door_close", global_position + Vector3.UP)
	set_physics_process(true)


func set_open(angle: float) -> void:
	is_open = angle != 0.0
	_target = angle
	_angle = angle
	_pose()


func _physics_process(dt: float) -> void:
	_angle = lerpf(_angle, _target, 1.0 - exp(-6.0 * dt))
	if absf(_angle - _target) < 0.002:
		_angle = _target
		set_physics_process(false)
	_pose()


func _pose() -> void:
	for k in _leaves.size():
		_leaves[k].rotation.y = _angle if k == 0 else -_angle
