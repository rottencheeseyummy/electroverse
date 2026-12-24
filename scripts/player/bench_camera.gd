class_name BenchCamera
extends Camera3D
## Camera used while working at a bench: orbits a point on the work surface and
## blends smoothly from and to the player's eyes.

var station: Workstation
var target := Vector3.ZERO           ## surface space, metres
var yaw := 0.0
var pitch := 0.95
var dist := 0.72
var blend := 0.0                     ## 0 = player eyes, 1 = bench view
var _goal := 0.0
var _from: Camera3D
var _t := Vector3.ZERO
var _y := 0.0
var _p := 0.95
var _d := 0.72


func focus(ws: Workstation, from: Camera3D) -> void:
	station = ws
	_from = from
	focus_home()
	_t = target
	_y = yaw
	_p = pitch
	_d = dist
	_goal = 1.0
	blend = 0.0
	near = 0.01
	fov = 50.0
	global_transform = from.global_transform
	make_current()


func focus_home() -> void:
	var panel := station.bench.kind == "panel"
	target = Vector3(0, 0, 0.02) if panel else Vector3(0, 0, 0.06)
	yaw = 0.0
	pitch = 1.42 if panel else 0.92
	dist = 1.25 if panel else 0.78


func release() -> void:
	_goal = 0.0


func is_released() -> bool:
	return _goal == 0.0 and blend <= 0.01


func frame(point: Vector3, d := 0.32) -> void:
	target = point
	dist = d


func orbit(rel: Vector2) -> void:
	yaw = clampf(yaw - rel.x * 0.006, -1.3, 1.3)
	pitch = clampf(pitch + rel.y * 0.006, 0.12, 1.56)


func pan(rel: Vector2) -> void:
	var k := dist * 0.0013
	var r := Basis(Vector3.UP, yaw)
	target += r * Vector3(-rel.x, 0, -rel.y) * k
	_clamp()


func zoom(steps: float) -> void:
	dist = clampf(dist * pow(0.88, steps), 0.10, 1.7)


func _clamp() -> void:
	var a := station.bench.area * 0.0005
	target.x = clampf(target.x, -a.x, a.x)
	target.z = clampf(target.z, -a.y, a.y)


func _process(dt: float) -> void:
	if station == null:
		return
	var k := 1.0 - exp(-14.0 * dt)
	_t = _t.lerp(target, k)
	_y = lerpf(_y, yaw, k)
	_p = lerpf(_p, pitch, k)
	_d = lerpf(_d, dist, k)
	blend = move_toward(blend, _goal, dt * 2.6)
	var off := Vector3(sin(_y) * cos(_p), sin(_p), cos(_y) * cos(_p)) * _d
	var up := Vector3.UP if _p < 1.3 else Vector3(-sin(_y), 0.02, -cos(_y))
	var local := Transform3D(Basis.IDENTITY, _t + off).looking_at(_t, up)
	var goal := station.surface.global_transform * local
	var e := smoothstep(0.0, 1.0, blend)
	if _from and e < 1.0:
		global_transform = _from.global_transform.interpolate_with(goal, e)
		fov = lerpf(_from.fov, 50.0, e)
	else:
		global_transform = goal
		fov = 50.0
