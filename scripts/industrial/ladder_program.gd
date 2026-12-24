class_name LadderProgram
extends RefCounted
## Ladder logic program and its evaluator.
##
## A rung is a grid of ROWS x COLS cells. Cell: {t: type, a: address, p: preset}.
## Vertical links join the left side of a cell with the row below it.
## Power flows left to right; within one column boundary the linked rows share
## power in both directions, exactly like the wiring of a ladder diagram.
##
## Contacts: NO, NC, RISE (one-shot). Outputs: COIL, SET, RESET, TON, TOF, CTU,
## CTD, RES. WIRE is a plain connection.
## Addresses: I0-I7 inputs, Q0-Q5 outputs, M0-M63 internal relays, T0-T15
## timer done bits, C0-C15 counter done bits.

const COLS := 8
const ROWS := 4
const CONTACTS := ["NO", "NC", "RISE"]
const OUTPUTS := ["COIL", "SET", "RESET", "TON", "TOF", "CTU", "CTD", "RES"]
const RANGES := {"I": 8, "Q": 6, "M": 64, "T": 16, "C": 16}

var rungs: Array[Dictionary] = []      ## {comment, cells: {"r,c": cell}, links: {"r,c": true}}
var safety_input := ""                 ## address that must be TRUE, else all Q are forced off

# Runtime memory
var bits := {}
var timers := {}                       ## T -> {acc, done}
var counters := {}                     ## C -> {acc, done, prev}
var _edge := {}
var power := {}                        ## "rung:r,c" -> power on the left of the cell (for monitoring)
var scan_count := 0


func add_rung(comment := "") -> Dictionary:
	var r := {"comment": comment, "cells": {}, "links": {}}
	rungs.append(r)
	return r


static func put(rung: Dictionary, row: int, col: int, type: String, addr := "", preset := 0.0) -> void:
	rung.cells["%d,%d" % [row, col]] = {"t": type, "a": addr, "p": preset}


## Connects row and row+1 at the left boundary of a column (col may be COLS).
static func link(rung: Dictionary, row: int, col: int) -> void:
	rung.links["%d,%d" % [row, col]] = true


static func valid_address(addr: String) -> bool:
	if addr.length() < 2 or not RANGES.has(addr[0]):
		return false
	var n := addr.substr(1)
	return n.is_valid_int() and int(n) >= 0 and int(n) < RANGES[addr[0]]


func reset_memory() -> void:
	bits.clear()
	timers.clear()
	counters.clear()
	_edge.clear()
	power.clear()
	scan_count = 0


func bit(addr: String) -> bool:
	if addr == "":
		return false
	match addr[0]:
		"T":
			return timers.get(addr, {}).get("done", false)
		"C":
			return counters.get(addr, {}).get("done", false)
	return bits.get(addr, false)


## Checks the program. Returns [{rung, msg}].
func validate() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var coils := {}
	for ri in rungs.size():
		var rung := rungs[ri]
		var has_out := false
		var has_any := false
		for k: String in rung.cells:
			var cell: Dictionary = rung.cells[k]
			if cell.t == "WIRE":
				continue
			has_any = true
			if not valid_address(cell.a):
				out.append({"rung": ri, "msg": "'%s' is not a valid address" % cell.a})
				continue
			var kind: String = cell.a[0]
			if cell.t in OUTPUTS:
				has_out = true
				if cell.t in ["TON", "TOF"] and kind != "T":
					out.append({"rung": ri, "msg": "%s needs a timer address T0-T15" % cell.t})
				elif cell.t in ["CTU", "CTD"] and kind != "C":
					out.append({"rung": ri, "msg": "%s needs a counter address C0-C15" % cell.t})
				elif cell.t == "RES" and not kind in ["T", "C"]:
					out.append({"rung": ri, "msg": "RES resets a timer or counter"})
				elif cell.t in ["COIL", "SET", "RESET"] and not kind in ["Q", "M"]:
					out.append({"rung": ri, "msg": "%s cannot write to %s" % [cell.t, cell.a]})
				if cell.t == "COIL":
					if coils.has(cell.a):
						out.append({"rung": ri, "msg": "Double coil: %s is already written in rung %d; the last rung wins" % [cell.a, coils[cell.a] + 1]})
					coils[cell.a] = ri
				if int(k.get_slice(",", 1)) != COLS - 1:
					out.append({"rung": ri, "msg": "Outputs belong in the last column"})
		if has_any and not has_out:
			out.append({"rung": ri, "msg": "The rung has no output instruction"})
	return out


## Runs one PLC scan. Inputs are given as {"I0": bool...}; returns Q states.
func scan(inputs: Dictionary, dt: float) -> Dictionary:
	scan_count += 1
	for k in inputs:
		bits[k] = inputs[k]
	power.clear()
	for ri in rungs.size():
		_eval_rung(ri, rungs[ri], dt)
	var q := {}
	var safe: bool = safety_input == "" or bits.get(safety_input, false)
	for k in RANGES.Q:
		var addr := "Q%d" % k
		if not safe:
			bits[addr] = false        # safety overrides every control command
		q[addr] = bits.get(addr, false)
	return q


func _eval_rung(ri: int, rung: Dictionary, dt: float) -> void:
	var flow: Array[bool] = [true, false, false, false]
	# only rows that start with a cell in column 0 are tied to the left rail
	for r in ROWS:
		flow[r] = rung.cells.has("%d,0" % r)
	for c in COLS:
		_merge(rung, c, flow)
		for r in ROWS:
			var k := "%d,%d" % [r, c]
			power["%d:%s" % [ri, k]] = flow[r]
			if not rung.cells.has(k):
				flow[r] = false
				continue
			flow[r] = _eval_cell(ri, k, rung.cells[k], flow[r], dt)


func _merge(rung: Dictionary, c: int, flow: Array[bool]) -> void:
	for pass_n in 2:
		for r in ROWS - 1:
			if rung.links.has("%d,%d" % [r, c]) and flow[r] != flow[r + 1]:
				flow[r] = true
				flow[r + 1] = true
		for r in range(ROWS - 2, -1, -1):
			if rung.links.has("%d,%d" % [r, c]) and flow[r] != flow[r + 1]:
				flow[r] = true
				flow[r + 1] = true


func _eval_cell(ri: int, k: String, cell: Dictionary, on: bool, dt: float) -> bool:
	var addr: String = cell.a
	match cell.t:
		"WIRE":
			return on
		"NO":
			return on and bit(addr)
		"NC":
			return on and not bit(addr)
		"RISE":
			var ek := "%d:%s" % [ri, k]
			var now := bit(addr)
			var was: bool = _edge.get(ek, false)
			_edge[ek] = now
			return on and now and not was
		"COIL":
			bits[addr] = on
		"SET":
			if on:
				bits[addr] = true
		"RESET":
			if on:
				bits[addr] = false
		"TON":
			var t: Dictionary = timers.get_or_add(addr, {"acc": 0.0, "done": false})
			t["preset"] = float(cell.p)
			t.acc = minf(t.acc + dt, float(cell.p)) if on else 0.0
			t.done = on and t.acc >= float(cell.p) - 1e-9
		"TOF":
			var t: Dictionary = timers.get_or_add(addr, {"acc": 1e9, "done": false})
			t["preset"] = float(cell.p)
			if on:
				t.acc = 0.0
				t.done = true
			elif t.done:
				t.acc += dt
				if t.acc >= float(cell.p) - 1e-9:
					t.done = false
		"CTU", "CTD":
			var ct: Dictionary = counters.get_or_add(addr, {"acc": 0, "done": false, "prev": false})
			ct["preset"] = int(cell.p)
			var ek := "%d:%s" % [ri, k]
			var was: bool = _edge.get(ek, false)
			_edge[ek] = on
			if on and not was:
				ct.acc = ct.acc + (1 if cell.t == "CTU" else -1)
			ct.done = ct.acc >= int(cell.p)
		"RES":
			if on:
				timers.erase(addr)
				counters.erase(addr)
	return on


func to_dict() -> Dictionary:
	return {"rungs": rungs.duplicate(true), "safety_input": safety_input}


static func from_dict(d: Dictionary) -> LadderProgram:
	var p := LadderProgram.new()
	for r: Dictionary in d.get("rungs", []):
		var cells := {}
		for k: String in r.get("cells", {}):       # files may leave out address and preset
			var c: Dictionary = r.cells[k]
			cells[k] = {"t": String(c.get("t", "WIRE")), "a": String(c.get("a", "")), "p": str(c.get("p", 0.0)).to_float()}
		p.rungs.append({"comment": r.get("comment", ""), "cells": cells,
			"links": (r.get("links", {}) as Dictionary).duplicate(true)})
	p.safety_input = d.get("safety_input", "")
	return p


## The classic latching start/stop circuit. Stop and E-stop are NC contacts in
## the field, so their inputs are TRUE while everything is healthy.
static func example_start_stop() -> LadderProgram:
	var p := LadderProgram.new()
	var r := p.add_rung("Start/stop with seal-in. I0 = START (NO), I1 = STOP (NC), I2 = E-STOP (NC)")
	put(r, 0, 0, "NO", "I0")
	put(r, 0, 1, "NO", "I1")
	put(r, 0, 2, "NO", "I2")
	for c in range(3, 7):
		put(r, 0, c, "WIRE")
	put(r, 0, 7, "COIL", "Q0")
	put(r, 1, 0, "NO", "Q0")
	link(r, 0, 1)
	var r2 := p.add_rung("Stopped indication")
	put(r2, 0, 0, "NC", "Q0")
	for c in range(1, 7):
		put(r2, 0, c, "WIRE")
	put(r2, 0, 7, "COIL", "Q1")
	return p
