class_name PanelRouting
extends RefCounted
## Lays the wires of the control cabinet through its wiring ducts: straight out
## of the terminal, into the nearest duct, along it, and straight to the other
## end. Different ducts are joined by the vertical ducts at both sides.
## Millimetres in the bench frame, y points out of the mounting plate.

const DUCTS: Array[float] = [-440.0, -160.0, 170.0, 440.0]     ## z of the horizontal ducts
const RISER := 616.0                  ## +-x of the vertical ducts
const HALF := 24.0                    ## half the duct width
const TOP := 37.5                     ## wires lie visibly on the lid
const LANES := 11
const LANE := 3.6
const BEND := 7.0


## z of the duct that serves a terminal. dir: -1 terminal on the upper edge of
## its device, 1 on the lower edge.
static func duct_for(z: float, dir: int) -> float:
	var best := DUCTS[0]
	var bd := INF
	for d in DUCTS:
		var dist := (d - z) * dir
		if dist < 0.0:
			dist = 2000.0 - dist
		if dist < bd:
			bd = dist
			best = d
	return best


static func route(a: Vector3, dir_a: int, b: Vector3, dir_b: int, uid: int) -> PackedVector3Array:
	var lane := (uid % LANES - LANES / 2) * LANE
	var y := TOP + (uid / LANES % 3) * 2.6
	var za := duct_for(a.z, dir_a) + lane
	var zb := duct_for(b.z, dir_b) + lane
	var pts := PackedVector3Array([a, a + Vector3(0, maxf(y - a.y, 9.0), 0)])
	pts.append(Vector3(a.x, pts[1].y, za))
	pts.append(Vector3(a.x, y, za))
	if absf(za - zb) > 1.0:
		var side := RISER if a.x + b.x > 0.0 else -RISER
		pts.append(Vector3(side + lane * 0.45, y, za))
		pts.append(Vector3(side + lane * 0.45, y, zb))
	var end := b + Vector3(0, maxf(y - b.y, 9.0), 0)
	pts.append(Vector3(b.x, y, zb))
	pts.append(Vector3(b.x, end.y, zb))
	pts.append(end)
	pts.append(b)
	return smooth(pts)


## Rounds the corners of a polyline.
static func smooth(p: PackedVector3Array) -> PackedVector3Array:
	var q := PackedVector3Array([p[0]])
	for v in p:
		if v.distance_to(q[q.size() - 1]) > 0.5:
			q.append(v)
	var out := PackedVector3Array([q[0]])
	for k in range(1, q.size() - 1):
		var u := q[k - 1] - q[k]
		var w := q[k + 1] - q[k]
		var r := minf(BEND, minf(u.length(), w.length()) * 0.45)
		var s := q[k] + u.normalized() * r
		var e := q[k] + w.normalized() * r
		for t: float in [0.0, 0.33, 0.67, 1.0]:
			out.append(s.lerp(q[k], t).lerp(q[k].lerp(e, t), t))
	out.append(q[q.size() - 1])
	return out
