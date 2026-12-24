class_name ProjectReview
extends RefCounted
## Technical review of whatever is built on a bench. Every point comes from
## the running simulation, not from a checklist the player fills in.


## [{text, points, max, note}]
static func evaluate(b: Bench) -> Array[Dictionary]:
	var g := b.sim.graph
	var out: Array[Dictionary] = []
	var parts: Array = g.components.values().filter(func(c: ComponentInstance) -> bool: return c.def.model != "breadboard")
	var kinds := {}
	for c: ComponentInstance in parts:
		kinds[c.def.id] = true
	_add(out, "Scope", mini(kinds.size() * 2, 15), 15, "%d parts of %d kinds" % [parts.size(), kinds.size()])
	var sev := b.sim.worst_severity()
	_add(out, "Fault-free operation", [20, 9, 0][clampi(sev, 0, 2)], 20, "no faults reported" if sev == 0 else str(b.sim.faults[0].msg))
	var bad := parts.filter(func(c: ComponentInstance) -> bool: return c.health != ComponentInstance.Health.OK).size()
	_add(out, "Component stress", 15 if bad == 0 else maxi(15 - bad * 6, 0), 15, "all parts within their ratings" if bad == 0 else "%d parts overloaded or destroyed" % bad)
	var act := 0
	var acts := 0
	for c: ComponentInstance in parts:
		var v: Dictionary = c.model.visual()
		if v.has("brightness") or v.has("rpm") or v.has("on") or v.has("angle") or v.has("freq"):
			acts += 1
			if float(v.get("brightness", 0.0)) > 0.05 or absf(float(v.get("rpm", 0.0))) > 1.0 or bool(v.get("on", false)) or float(v.get("angle", 0.0)) > 1.0 or float(v.get("freq", 0.0)) > 0.0:
				act += 1
	_add(out, "Working outputs", mini(act * 5, 15), 15, "%d of %d outputs active right now" % [act, acts])
	var ctl := 0
	var note := "no programmed controller"
	for c in g.of_model("mcu"):
		var m: McuModel = c.model
		if m.powered and m.program and m.vm.state != McuVm.State.FAULT:
			ctl = maxi(ctl, 12 + (3 if m.serial_text != "" else 0))
			note = "%s runs %s" % [c.id, c.state.get("file", "a program")]
	for c in g.of_model("plc"):
		if c.model.powered and c.model.running and not c.model.program.rungs.is_empty():
			ctl = 15
			note = "%s in RUN with %d rungs" % [c.id, c.model.program.rungs.size()]
	_add(out, "Control program", ctl, 15, note)
	var net := 0
	var nnote := "not networked"
	for c in g.of_model("mcu"):
		if c.model.net_dev and c.model.net_dev.is_online():
			net = 5
			nnote = "%s online at %s" % [c.id, c.model.net_dev.ip]
			for s: NetworkSim.MqttSession in Game.network.broker.sessions.values():
				if s.device == c.model.net_dev:
					net = 7 + mini(s.sent, 3)
					nnote = "%s, %d messages sent, %d received" % [nnote, s.sent, s.received]
	_add(out, "Networking", net, 10, nnote)
	var prot := 0
	for id in ["fuse", "mcb1", "mcb3", "overload_relay", "estop"]:
		if not g.of_type(id).is_empty():
			prot += 5
	var psu := g.of_model("bench_psu")
	if not psu.is_empty() and float(psu[0].model.get_control("limit")) <= 1.0:
		prot += 5
	_add(out, "Protection", mini(prot, 10), 10, "fuses, breakers, E-stop or a sensible current limit" if prot > 0 else "no protective device found")
	return out


static func _add(out: Array[Dictionary], t: String, p: int, m: int, n: String) -> void:
	out.append({"text": t, "points": p, "max": m, "note": n})


static func total(items: Array[Dictionary]) -> int:
	var s := 0
	for i in items:
		s += i.points
	return s
