class_name PoweredModel
extends ComponentModel
## Base for modules with a supply input: models the supply load, brown-out,
## overvoltage and reversed polarity. def.extra: vcc, gnd, vmin, vmax, ma.

var supply: CircuitElement
var vcc := 0.0
var powered := false


func build(b: NetBuilder) -> void:
	var x := inst.def.extra
	var vnom := float(x.get("vnom", 5.0))
	supply = b.resistor(b.node(x.get("vcc", "VCC")), b.node(x.get("gnd", "GND")), vnom / (float(x.get("ma", 2.0)) * 1e-3))
	if inst.is_failed():
		supply.enabled = false
	build_module(b)


func build_module(_b: NetBuilder) -> void:
	pass


func check_supply(dt: float) -> void:
	vcc = supply.v if supply.enabled else 0.0
	var x := inst.def.extra
	var vmin := float(x.get("vmin", 3.0))
	var vmax := float(x.get("vmax", 5.5))
	powered = vcc >= vmin and vcc <= vmax * 1.1 and not inst.is_failed()
	if inst.is_failed():
		return
	if vcc < -0.7 or vcc > vmax * 1.1:
		var over := absf(vcc) / vmax
		inst.state["damage"] = float(inst.state.get("damage", 0.0)) + dt * maxf(over, 0.3) * 0.8
		if vcc < 0.0:
			warn("reverse", "%s has reversed supply polarity (%s)." % [inst.id, fmt(vcc, "V")])
		else:
			warn("overvoltage", "%s is supplied with %s, its maximum is %s." % [inst.id, fmt(vcc, "V"), fmt(vmax, "V")])
		if float(inst.state.damage) > 1.0:
			fail("destroyed", "Module destroyed by reversed supply polarity." if vcc < 0.0 else "Module destroyed by overvoltage (%s, max %s)." % [fmt(vcc, "V"), fmt(vmax, "V")])
	elif vcc > 0.4 and vcc < vmin:
		warn("undervoltage", "%s has insufficient power: %s, needs at least %s." % [inst.id, fmt(vcc, "V"), fmt(vmin, "V")])
	else:
		clear_warning()


func on_tick(dt: float) -> void:
	check_supply(dt)
	module_tick(dt)


func module_tick(_dt: float) -> void:
	pass


func supply_readout() -> Array:
	return [["Supply", fmt(vcc, "V") + ("" if powered else "  (not operating)")]]


func readouts() -> Array:
	return supply_readout()
