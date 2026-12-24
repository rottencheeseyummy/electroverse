class_name ComponentDef
extends Resource
## Static description of a component type. Loaded from data/components/*.json by
## [ComponentLibrary]; nothing in here changes at runtime.

@export var id := ""
@export var display_name := ""
@export var category := ""
@export var description := ""
@export var ref_prefix := "U"
@export var model := ""                ## behaviour class key, see ModelRegistry
@export var level := 1                 ## career level that unlocks it
@export var mount := "bench"           ## breadboard | bench | panel
@export var mesh := ""                 ## glb name in assets/models
@export var symbol := "box"            ## schematic symbol
@export var size := Vector3(10, 5, 10) ## mm, used for picking and collision
@export var pins: Array[Dictionary] = []      ## [{n, p: Vector3 (mm), label}]
@export var params: Dictionary = {}    ## name -> {v, unit, min, max, label, choices, step}
@export var footprint: Array = []      ## breadboard offsets [column, row] per pin
@export var controls: Array = []       ## interactive controls [{name, type, ...}]
@export var hidden := false            ## not listed in the parts bin
@export var extra: Dictionary = {}

var _pin_index := {}


static func from_dict(d: Dictionary) -> ComponentDef:
	var c := ComponentDef.new()
	c.id = d.id
	c.display_name = d.get("name", c.id)
	c.category = d.get("category", "Misc")
	c.description = d.get("desc", "")
	c.ref_prefix = d.get("ref", "U")
	c.model = d.get("model", c.id)
	c.level = int(d.get("level", 1))
	c.mount = d.get("mount", "bench")
	c.mesh = d.get("mesh", c.id)
	c.symbol = d.get("symbol", "box")
	c.hidden = d.get("hidden", false)
	c.params = d.get("params", {})
	c.footprint = d.get("footprint", [])
	c.controls = d.get("controls", [])
	c.extra = d.get("extra", {})
	var sz: Array = d.get("size", [10, 5, 10])
	c.size = Vector3(sz[0], sz[1], sz[2])
	for p in d.get("pins", []):
		c._add_pin(p.n, Vector3(p.p[0], p.p[1], p.p[2]), p.get("label", p.n))
	for row in d.get("pinrows", []):
		var at := Vector3(row.at[0], row.at[1], row.at[2])
		var step := Vector3(row.step[0], 0.0, row.step[1])
		var k := 0
		for nm: String in row.names:
			if nm != "":
				c._add_pin(nm, at + step * k, nm.get_slice("~", 0))
			k += 1
	return c


func _add_pin(n: String, p: Vector3, label: String) -> void:
	_pin_index[n] = pins.size()
	pins.append({"n": n, "p": p, "label": label})


func has_pin(n: String) -> bool:
	return _pin_index.has(n)


func pin_pos(n: String) -> Vector3:
	return pins[_pin_index[n]].p if _pin_index.has(n) else Vector3.ZERO


func pin_names() -> PackedStringArray:
	var out := PackedStringArray()
	for p in pins:
		out.append(p.n)
	return out


func default_params() -> Dictionary:
	var out := {}
	for k in params:
		out[k] = params[k].v
	return out
