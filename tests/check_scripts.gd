extends Node
## Loads every script and scene of the project and reports the ones that fail.
##   godot --headless --path . res://tests/check_scripts.tscn

func _ready() -> void:
	var bad := 0
	var n := 0
	var todo: Array[String] = ["res://scripts", "res://ui", "res://scenes", "res://tests"]
	while not todo.is_empty():
		var dir: String = todo.pop_back()
		for d in DirAccess.get_directories_at(dir):
			todo.append(dir + "/" + d)
		for f in DirAccess.get_files_at(dir):
			if f.get_extension() in ["gd", "tscn", "gdshader"]:
				n += 1
				var r: Resource = load(dir + "/" + f)
				if r == null or (r is GDScript and not (r as GDScript).can_instantiate() and not (r as GDScript).is_abstract()):
					bad += 1
					print("BAD ", dir, "/", f)
	print("checked %d files, %d bad" % [n, bad])
	get_tree().quit(1 if bad else 0)
