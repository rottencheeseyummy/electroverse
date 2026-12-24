class_name ComponentLibrary
extends RefCounted
## Loads every component definition from data/components/*.json exactly once.

const DIR := "res://data/components"

static var _defs := {}
static var _order: Array[String] = []
static var load_errors: Array[String] = []


static func all() -> Dictionary:
	if _defs.is_empty():
		_load()
	return _defs


static func order() -> Array[String]:
	all()
	return _order


static func get_def(id: String) -> ComponentDef:
	return all().get(id)


static func categories() -> Array[String]:
	var out: Array[String] = []
	for id in order():
		var d: ComponentDef = _defs[id]
		if not d.hidden and not out.has(d.category):
			out.append(d.category)
	return out


static func in_category(cat: String) -> Array[ComponentDef]:
	var out: Array[ComponentDef] = []
	for id in order():
		var d: ComponentDef = _defs[id]
		if d.category == cat and not d.hidden:
			out.append(d)
	return out


static func _load() -> void:
	var files := Array(DirAccess.get_files_at(DIR))
	files.sort()
	for f: String in files:
		if not f.ends_with(".json"):
			continue
		var path := DIR + "/" + f
		var json := JSON.new()
		var err := json.parse(FileAccess.get_file_as_string(path))
		if err != OK:
			var msg := "%s line %d: %s" % [f, json.get_error_line(), json.get_error_message()]
			load_errors.append(msg)
			push_error("Component library: " + msg)
			continue
		for d: Dictionary in json.data:
			var def := ComponentDef.from_dict(d)
			if _defs.has(def.id):
				load_errors.append("Duplicate component id " + def.id)
				push_error(load_errors[-1])
			_defs[def.id] = def
			_order.append(def.id)
