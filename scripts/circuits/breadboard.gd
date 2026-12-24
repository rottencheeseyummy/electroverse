class_name Breadboard
extends RefCounted
## Topology and geometry of a standard 830-point solderless breadboard.
##
## Terminal strips: columns 1-63, rows a-e (upper half) and f-j (lower half).
## The five holes a-e of one column are one node, f-j another; the centre
## channel separates them. Rails: tp / tn (top + and -), bp / bn (bottom),
## 50 holes each, continuous over the full length.

const COLUMNS := 63
const RAIL_HOLES := 50
const PITCH := 2.54
const ROWS := "abcdefghij"
const RAILS := ["tp", "tn", "bp", "bn"]
## z offset (mm) of each row from the board centre, 7.62 mm across the channel
const ROW_Z := {"a": -13.97, "b": -11.43, "c": -8.89, "d": -6.35, "e": -3.81,
	"f": 3.81, "g": 6.35, "h": 8.89, "i": 11.43, "j": 13.97}
const RAIL_Z := {"tn": -24.13, "tp": -21.59, "bp": 21.59, "bn": 24.13}
const TOP_Y := 8.5


static func is_hole(h: String) -> bool:
	if h.length() < 2:
		return false
	if h.substr(0, 2) in RAILS:
		var n := h.substr(2)
		return n.is_valid_int() and int(n) >= 1 and int(n) <= RAIL_HOLES
	var c := h.substr(1)
	return ROWS.contains(h[0]) and c.is_valid_int() and int(c) >= 1 and int(c) <= COLUMNS


## Internal node name shared by all electrically common holes.
static func strip_of(h: String) -> String:
	if h.substr(0, 2) in RAILS:
		return "#" + h.substr(0, 2)
	return "#%s%s" % ["U" if ROWS.find(h[0]) < 5 else "L", h.substr(1)]


static func hole_pos(h: String) -> Vector3:
	if h.substr(0, 2) in RAILS:
		var n := int(h.substr(2)) - 1
		# rails are grouped in blocks of five with a gap
		var x := -PITCH * 29.0 + PITCH * (n + n / 5)
		return Vector3(x, TOP_Y, RAIL_Z[h.substr(0, 2)])
	return Vector3((int(h.substr(1)) - 32) * PITCH, TOP_Y, ROW_Z[h[0]])


static func nearest_hole(local_mm: Vector3) -> String:
	var best := ""
	var bd := 1.9
	for rail: String in RAILS:
		if absf(local_mm.z - RAIL_Z[rail]) < bd:
			var fx := (local_mm.x + PITCH * 29.0) / PITCH
			for g in [floori(fx), ceili(fx)]:
				if g < 0 or g % 6 == 5:
					continue
				var n: int = g - g / 6 + 1
				if n < 1 or n > RAIL_HOLES:
					continue
				var h := rail + str(n)
				var d := Vector2(hole_pos(h).x - local_mm.x, hole_pos(h).z - local_mm.z).length()
				if d < bd:
					bd = d
					best = h
	var col := roundi(local_mm.x / PITCH) + 32
	if col >= 1 and col <= COLUMNS:
		for rw in ROWS:
			var d := Vector2((col - 32) * PITCH - local_mm.x, ROW_Z[rw] - local_mm.z).length()
			if d < bd:
				bd = d
				best = rw + str(col)
	return best


## Row index including the 2-pitch wide centre channel (e = 4, f = 7).
static func _row_slot(rw: String) -> int:
	var k := ROWS.find(rw)
	return k if k < 5 else k + 2


static func _slot_row(s: int) -> String:
	if s >= 0 and s < 5:
		return ROWS[s]
	if s >= 7 and s < 12:
		return ROWS[s - 2]
	return ""


## Holes used by a footprint anchored at a hole and rotated in 90 degree steps.
## Returns an empty array when any leg would miss a hole.
static func footprint_holes(anchor: String, footprint: Array, rot: int) -> PackedStringArray:
	var out := PackedStringArray()
	if not is_hole(anchor) or anchor.substr(0, 2) in RAILS:
		return out
	var col := int(anchor.substr(1))
	var slot := _row_slot(anchor[0])
	for off in footprint:
		var dc := int(off[0])
		var dr := int(off[1])
		for k in posmod(rot, 4):
			var t := dc
			dc = -dr
			dr = t
		var rw := _slot_row(slot + dr)
		var cc := col + dc
		if rw == "" or cc < 1 or cc > COLUMNS:
			return PackedStringArray()
		out.append(rw + str(cc))
	return out
