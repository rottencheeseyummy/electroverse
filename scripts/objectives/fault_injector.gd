class_name FaultInjector
extends RefCounted
## Turns a working circuit into a troubleshooting exercise. The faults act on
## the same graph, parameters, programs and network the player works with.
##
## {op: "open", a, b}              removes the wire between two terminals
## {op: "move", a, b, to}          re-plugs the end at b to another terminal
## {op: "flip", id}                turns a plugged part by 180 degrees
## {op: "swap", a1, b1, a2, b2}    exchanges the far ends of two wires
## {op: "param", id, name, value}  wrong value
## {op: "state", id, name, value}  switch, knob or damage state
## {op: "short", a, b}             adds a wire that must not be there
## {op: "source", id, find, put}   edits the program and uploads it again
## {op: "source_draft", id, find, put}  leaves a broken draft, board not flashed
## {op: "ladder", id, rung, cell, type, addr}  changes one ladder element
## {op: "network", what, value}    ssid, password, router or broker state


static func apply(b: Bench, f: Dictionary) -> String:
	var g := b.sim.graph
	match String(f.op):
		"open":
			var uid := find_wire(g, f.a, f.b)
			if uid < 0:
				return "no wire %s - %s" % [f.a, f.b]
			g.remove_connection(uid)
		"move":
			var uid := find_wire(g, f.a, f.b)
			if uid < 0:
				return "no wire %s - %s" % [f.a, f.b]
			var col: String = g.connection(uid).color
			g.remove_connection(uid)
			if g.connect_terminals(f.a, f.to, col).is_empty():
				return g.why_not_connect(f.a, f.to)
		"swap":
			var u1 := find_wire(g, f.a1, f.b1)
			var u2 := find_wire(g, f.a2, f.b2)
			if u1 < 0 or u2 < 0:
				return "swap: wire not found"
			var c1: String = g.connection(u1).color
			var c2: String = g.connection(u2).color
			g.remove_connection(u1)
			g.remove_connection(u2)
			g.connect_terminals(f.a1, f.b2, c1)
			g.connect_terminals(f.a2, f.b1, c2)
		"flip":
			var inst := g.get_component(f.id)
			var holes := PackedStringArray()
			for c in g.connections:
				if c.kind == "lead" and CircuitGraph.key_component(c.a) == String(f.id):
					holes.append(CircuitGraph.key_pin(c.b))
			var bb: String = inst.placement.bb
			g.unplug(f.id)
			var why := g.plug(f.id, bb, holes[holes.size() - 1], (int(inst.placement.rot) + 2) % 4)
			if why != "":
				return why
		"param":
			g.set_param(f.id, f.name, f.value)
		"state":
			var inst := g.get_component(f.id)
			if f.name == "failed":
				inst.fail(f.value)
			else:
				inst.model.set_control(f.name, f.value)
		"short":
			if g.connect_terminals(f.a, f.b, f.get("color", "yellow")).is_empty():
				return g.why_not_connect(f.a, f.b)
		"source", "source_draft":
			var inst := g.get_component(f.id)
			var src: String = inst.state.get("source", "")
			if not src.contains(f.find):
				return "source text '%s' not found" % f.find
			src = src.replace(f.find, f.put)
			if f.op == "source":
				var r: Dictionary = (inst.model as McuModel).upload(src, inst.state.get("file", "sketch.ino"))
				if not r.ok:
					return "faulty program does not compile: " + String(r.errors[0].msg)
			else:
				inst.state["source"] = src
				inst.model.program = null
				inst.model.reset_board()
		"ladder":
			var inst := g.get_component(f.id)
			var p: LadderProgram = inst.model.program
			var cell: Dictionary = p.rungs[int(f.rung)].cells[f.cell]
			cell.t = f.get("type", cell.t)
			cell.a = f.get("addr", cell.a)
			inst.model.load_program(p)
		"network":
			var r := Game.network.routers[0]
			match String(f.what):
				"ssid": Game.network.configure_router(r, f.value, r.password)
				"password": Game.network.configure_router(r, r.ssid, f.value)
				"router": Game.network.set_router_power(r, bool(f.value))
				"broker": Game.network.broker.running = bool(f.value)
				"auth": Game.network.broker.require_auth = bool(f.value)
		_:
			return "unknown fault operation '%s'" % f.op
	b.sim.request_rebuild()
	return ""


static func find_wire(g: CircuitGraph, a: String, b: String) -> int:
	for c in g.connections:
		if c.kind == "wire" and ((c.a == a and c.b == b) or (c.a == b and c.b == a)):
			return c.uid
	return -1
