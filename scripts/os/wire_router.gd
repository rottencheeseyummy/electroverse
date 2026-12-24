class_name WireRouter
extends RefCounted
## Orthogonal wire routing for schematics: A* on the 10 unit grid with costs
## for bends, crossings and running on top of foreign nets.

const G := 10.0
const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const TURN := 6
const CROSS := 5
const OVERLAP := 40
const MAX_STEPS := 14000

var _blocked := {}                   ## cell -> true (inside a symbol)
var _soft := {}                      ## cell -> true (captions, avoided if possible)
var _pins := {}                      ## cell -> net, other nets keep off
var _used := {}                      ## cell -> {net: axis bit mask}


static func cell(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x / G), roundi(p.y / G))


func block(r: Rect2) -> void:
	var a := Vector2i(ceili(r.position.x / G), ceili(r.position.y / G))
	var b := Vector2i(floori(r.end.x / G), floori(r.end.y / G))
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			_blocked[Vector2i(x, y)] = true


func caption(r: Rect2) -> void:
	for x in range(ceili(r.position.x / G), floori(r.end.x / G) + 1):
		for y in range(ceili(r.position.y / G), floori(r.end.y / G) + 1):
			_soft[Vector2i(x, y)] = true


func pin(p: Vector2, net: String) -> void:
	_pins[cell(p)] = net


## Path from a to b, both on the grid. da and db point away from the symbols.
## Returns an empty array when no route was found.
func route(a: Vector2, da: Vector2, b: Vector2, db: Vector2, net: String) -> PackedVector2Array:
	var s := cell(a)
	var goal := cell(b)
	var d0 := DIRS.find(Vector2i(da))
	var d1 := DIRS.find(Vector2i(-db))
	var lim := Rect2i(s, Vector2i.ZERO).expand(goal).grow(28)
	var cost := {}
	var from := {}
	var open: Array = []                       # bucket queue, index = f cost
	var start := Vector3i(s.x, s.y, maxi(d0, 0))
	cost[start] = 0
	_push(open, _h(s, goal), start)
	var f := 0
	var steps := 0
	while f < open.size():
		if open[f] == null or open[f].is_empty():
			f += 1
			continue
		var n: Vector3i = open[f].pop_back()
		var c: int = cost[n]
		var at := Vector2i(n.x, n.y)
		if c + _h(at, goal) < f:
			continue                       # outdated entry
		if at == goal:
			return _trace(from, n, net)
		steps += 1
		if steps > MAX_STEPS:
			break
		for d in 4:
			if d == (n.z + 2) % 4 or (at == s and d0 >= 0 and d != d0):
				continue
			var q: Vector2i = at + DIRS[d]
			if not lim.has_point(q) or (q != goal and (_blocked.has(q) or _pins.get(q, net) != net)):
				continue
			if q == goal and d1 >= 0 and d != d1:
				continue
			var k := c + 1 + (TURN if d != n.z else 0)
			if _soft.has(q):
				k += 7
			if _used.has(q):
				var axis := 1 << (d % 2)
				for o: String in _used[q]:
					if o != net:
						k += OVERLAP if _used[q][o] & axis else CROSS
			var m := Vector3i(q.x, q.y, d)
			if k < int(cost.get(m, 1 << 30)):
				cost[m] = k
				from[m] = n
				_push(open, k + _h(q, goal), m)
	return PackedVector2Array()


static func _h(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


static func _push(open: Array, f: int, n: Vector3i) -> void:
	while open.size() <= f:
		open.append(null)
	if open[f] == null:
		open[f] = []
	open[f].append(n)


func _trace(from: Dictionary, end: Vector3i, net: String) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := end
	var last := -1
	while true:
		var p := Vector2i(n.x, n.y)
		if not _used.has(p):
			_used[p] = {}
		_used[p][net] = int(_used[p].get(net, 0)) | (1 << (n.z % 2))
		if n.z != last or not from.has(n):
			pts.append(Vector2(p) * G)          # corner or end point
		last = n.z
		if not from.has(n):
			break
		n = from[n]
	pts.reverse()
	return pts
