class_name VirtualDisk
extends RefCounted
## File system of ELECTRO OS. Lives inside the save game; it never touches the
## player's real files. Paths look like "/Projects/blink.ino".

signal changed(path: String)

const FOLDERS := ["/Projects", "/Circuits", "/PLC", "/Examples", "/Documents"]
const MAX_FILE := 200_000

var files := {}                      ## path -> {text, time}
var folders := {}


func _init() -> void:
	for f: String in FOLDERS:
		folders[f] = true


static func dir_of(p: String) -> String:
	var d := p.get_base_dir()
	return d if d != "" else "/"


static func valid_name(n: String) -> bool:
	return n.strip_edges() != "" and n.length() < 64 and n.is_valid_filename()


func exists(p: String) -> bool:
	return files.has(p) or folders.has(p) or p == "/"


func read(p: String) -> String:
	return files[p].text if files.has(p) else ""


## Returns an error text or "".
func write(p: String, text: String) -> String:
	if not valid_name(p.get_file()):
		return "'%s' is not a valid file name" % p.get_file()
	if dir_of(p) != "/" and not folders.has(dir_of(p)):
		return "Folder %s does not exist" % dir_of(p)
	if text.length() > MAX_FILE:
		return "The file is larger than %d kB" % (MAX_FILE / 1000)
	files[p] = {"text": text, "time": int(Time.get_unix_time_from_system())}
	changed.emit(p)
	return ""


func make_folder(p: String) -> String:
	if not valid_name(p.get_file()):
		return "'%s' is not a valid folder name" % p.get_file()
	if exists(p):
		return "%s already exists" % p
	folders[p] = true
	changed.emit(p)
	return ""


func remove(p: String) -> void:
	files.erase(p)
	if folders.has(p) and not FOLDERS.has(p):
		folders.erase(p)
		for k: String in files.keys():
			if k.begins_with(p + "/"):
				files.erase(k)
	changed.emit(p)


func rename(p: String, to: String) -> String:
	if files.has(to) or folders.has(to):
		return "%s already exists" % to
	if not valid_name(to.get_file()):
		return "'%s' is not a valid name" % to.get_file()
	if files.has(p):
		files[to] = files[p]
		files.erase(p)
	elif folders.has(p) and not FOLDERS.has(p):
		folders.erase(p)
		folders[to] = true
		for k: String in files.keys():
			if k.begins_with(p + "/"):
				files[to + k.substr(p.length())] = files[k]
				files.erase(k)
	else:
		return "%s cannot be renamed" % p
	changed.emit(to)
	return ""


## Entries of a folder: [{name, path, dir, size, time}], folders first.
func list(dir: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dirs: Array = folders.keys()
	dirs.sort()
	for f: String in dirs:
		if dir_of(f) == dir:
			out.append({"name": f.get_file(), "path": f, "dir": true, "size": 0, "time": 0})
	var fs: Array = files.keys()
	fs.sort()
	for f: String in fs:
		if dir_of(f) == dir:
			out.append({"name": f.get_file(), "path": f, "dir": false, "size": (files[f].text as String).length(), "time": files[f].time})
	return out


## First unused name such as "sketch2.ino".
func unique(p: String) -> String:
	if not exists(p):
		return p
	var n := 2
	while exists("%s%d.%s" % [p.get_basename(), n, p.get_extension()]):
		n += 1
	return "%s%d.%s" % [p.get_basename(), n, p.get_extension()]


func to_dict() -> Dictionary:
	return {"files": files.duplicate(true), "folders": folders.keys()}


func from_dict(d: Dictionary) -> void:
	files = (d.get("files", {}) as Dictionary).duplicate(true)
	folders.clear()
	for f: String in FOLDERS:
		folders[f] = true
	for f: String in d.get("folders", []):
		folders[f] = true
	changed.emit("/")
