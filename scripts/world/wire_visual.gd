class_name WireVisual
extends MeshInstance3D
## Flexible cable between two terminals: a swept tube along a sagging curve.
## Purely visual; the connection itself lives in the CircuitGraph.

const SIDES := 7
const RINGS := 22

static var _mats := {}

var uid := 0
var path := PackedVector3Array()     ## metres, surface space


static func material(color: Color) -> StandardMaterial3D:
	if not _mats.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.42
		_mats[color] = m
	return _mats[color]


## Control points in metres. lift: height of the arc above the higher end.
static func curve_between(a: Vector3, b: Vector3, seed_id: int, panel: bool) -> PackedVector3Array:
	var d := a.distance_to(b)
	var up := Vector3.UP
	var lift := clampf(0.010 + d * (0.16 if panel else 0.26), 0.010, 0.085) + 0.0025 * (seed_id % 5)
	var dir := (b - a)
	dir.y = 0.0
	var side := dir.normalized().cross(up) * (((seed_id * 7) % 11) - 5) * 0.0016 * clampf(d * 14.0, 0.5, 4.0) if dir.length() > 0.001 else Vector3.ZERO
	var c := Curve3D.new()
	var stub := up * minf(0.011, lift * 0.7)
	c.add_point(a, Vector3.ZERO, stub)
	var top := maxf(a.y, b.y) + lift
	var m1 := a.lerp(b, 0.28) + side
	m1.y = top
	var m2 := a.lerp(b, 0.72) + side
	m2.y = top
	var t := (m2 - m1) * 0.34
	c.add_point(m1, -t - up * 0.002, t)
	c.add_point(m2, -t, t - up * 0.002)
	c.add_point(b, stub, Vector3.ZERO)
	var out := PackedVector3Array()
	var n := clampi(int(d * 90.0) + 12, 12, RINGS)
	var total := c.get_baked_length()
	for k in n + 1:
		out.append(c.sample_baked(total * k / n, true))
	return out


func setup(a: Vector3, b: Vector3, color: Color, radius: float, p_uid: int, panel := false, route := PackedVector3Array()) -> void:
	uid = p_uid
	path = route if not route.is_empty() else curve_between(a, b, p_uid, panel)
	mesh = tube(path, radius)
	set_surface_override_material(0, material(color))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	visibility_range_end = 16.0


static func tube(p: PackedVector3Array, radius: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var ref := Vector3.RIGHT
	for k in p.size():
		var t := (p[mini(k + 1, p.size() - 1)] - p[maxi(k - 1, 0)]).normalized()
		if absf(t.dot(ref)) > 0.95:
			ref = Vector3.BACK if absf(t.dot(Vector3.BACK)) < 0.9 else Vector3.UP
		var u := (ref - t * ref.dot(t)).normalized()
		ref = u                                   # parallel transport avoids twisting
		var w := t.cross(u)
		for s in SIDES:
			var ang := TAU * s / SIDES
			var n := u * cos(ang) + w * sin(ang)
			norms.append(n)
			verts.append(p[k] + n * radius)
	for k in p.size() - 1:
		for s in SIDES:
			var a := k * SIDES + s
			var b := k * SIDES + (s + 1) % SIDES
			idx.append_array(PackedInt32Array([a, a + SIDES, b, b, a + SIDES, b + SIDES]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Distance between a ray and the cable (for picking), in metres.
func ray_distance(from: Vector3, dir: Vector3) -> float:
	var best := INF
	for k in path.size() - 1:
		var pts := Geometry3D.get_closest_points_between_segments(from, from + dir * 4.0, path[k], path[k + 1])
		best = minf(best, pts[0].distance_to(pts[1]))
	return best
