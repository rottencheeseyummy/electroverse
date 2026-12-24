class_name ComponentInstance
extends RefCounted
## A placed component: parameters, persistent state and its behaviour model.

enum Health { OK, WARNING, FAILED }

var id := ""
var def: ComponentDef
var params: Dictionary = {}
var state: Dictionary = {}          ## persisted: switch positions, damage, charge...
var placement: Dictionary = {}      ## {mode, bb, hole, rot} or {mode, x, y, rot}
var sch: Dictionary = {}            ## schematic {x, y, rot}
var model: ComponentModel
var health := Health.OK
var health_msg := ""


func _init(p_id := "", p_def: ComponentDef = null) -> void:
	id = p_id
	def = p_def
	if def:
		params = def.default_params()


func key(pin: String) -> String:
	return id + "." + pin


func num(pname: String, fallback := 0.0) -> float:
	return float(params.get(pname, fallback))


func is_failed() -> bool:
	return state.get("failed", "") != ""


func fail(reason: String) -> void:
	if not is_failed():
		state["failed"] = reason
	health = Health.FAILED
	health_msg = reason


func repair() -> void:
	state.erase("failed")
	state.erase("temp")
	state.erase("damage")
	health = Health.OK
	health_msg = ""


func to_dict() -> Dictionary:
	return {"id": id, "type": def.id, "params": params.duplicate(true), "state": state.duplicate(true),
		"placement": placement.duplicate(true), "sch": sch.duplicate(true)}
