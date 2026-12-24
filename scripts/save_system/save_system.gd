class_name SaveSystem
extends RefCounted
## Versioned save files with checksum, atomic replace and automatic backup.
## File layout: one JSON object {format, version, checksum, payload} where
## payload is the JSON text of the game state and checksum its SHA-256.

const FORMAT := "ELECTROVERSE-SAVE"
const VERSION := 2
static var dir := "user://saves"      ## the tests use their own folder

static var last_error := ""
static var used_backup := false


static func path(slot: String) -> String:
	return "%s/%s.json" % [dir, slot.validate_filename()]


static func exists(slot: String) -> bool:
	return FileAccess.file_exists(path(slot)) or FileAccess.file_exists(path(slot) + ".bak")


static func write(slot: String, state: Dictionary) -> bool:
	last_error = ""
	DirAccess.make_dir_recursive_absolute(dir)
	var payload := JSON.stringify(state, "", true, true)
	var doc := JSON.stringify({"format": FORMAT, "version": VERSION, "checksum": payload.sha256_text(),
		"saved_at": Time.get_datetime_string_from_system(false, true), "payload": payload})
	var p := path(slot)
	var f := FileAccess.open(p + ".tmp", FileAccess.WRITE)
	if f == null:
		last_error = "Cannot write save file: " + error_string(FileAccess.get_open_error())
		return false
	f.store_string(doc)
	f.close()
	# read back before the old file is touched
	if _parse(p + ".tmp").is_empty():
		last_error = "The save file could not be verified after writing: " + last_error
		return false
	if FileAccess.file_exists(p):
		if FileAccess.file_exists(p + ".bak"):
			DirAccess.remove_absolute(p + ".bak")
		DirAccess.rename_absolute(p, p + ".bak")
	var err := DirAccess.rename_absolute(p + ".tmp", p)
	if err != OK:
		last_error = "Cannot replace save file: " + error_string(err)
		return false
	return true


## Returns the state, or {} with last_error set. Falls back to the backup.
static func read(slot: String) -> Dictionary:
	last_error = ""
	used_backup = false
	var p := path(slot)
	var s := _parse(p)
	if s.is_empty():
		var first := last_error
		s = _parse(p + ".bak")
		if s.is_empty():
			last_error = first
			return {}
		used_backup = true
		last_error = "The save file was damaged (%s). The previous backup was loaded." % first
	return s


static func info(slot: String) -> Dictionary:
	var f := FileAccess.open(path(slot), FileAccess.READ)
	if f == null:
		return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	return {"saved_at": d.get("saved_at", ""), "version": d.get("version", 0)} if d is Dictionary else {}


static func delete(slot: String) -> void:
	for ext: String in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path(slot) + ext):
			DirAccess.remove_absolute(path(slot) + ext)


static func _parse(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		last_error = "file not found"
		return {}
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		last_error = error_string(FileAccess.get_open_error())
		return {}
	var j := JSON.new()
	if j.parse(f.get_as_text()) != OK or not j.data is Dictionary:
		last_error = "not valid JSON"
		return {}
	var d: Dictionary = j.data
	if d.get("format", "") != FORMAT:
		last_error = "unknown file format"
		return {}
	var payload: String = d.get("payload", "")
	if payload.sha256_text() != d.get("checksum", ""):
		last_error = "checksum mismatch"
		return {}
	var v := int(d.get("version", 0))
	if v > VERSION:
		last_error = "written by a newer game version (%d)" % v
		return {}
	var state: Variant = JSON.parse_string(payload)
	if not state is Dictionary:
		last_error = "damaged payload"
		return {}
	return migrate(state, v)


## Upgrades older saves step by step.
static func migrate(state: Dictionary, from: int) -> Dictionary:
	if from < 2:
		# version 1 kept parts in "inventory" and had no virtual disk
		if state.has("inventory") and not state.has("stock"):
			state["stock"] = state.inventory
			state.erase("inventory")
		if not state.has("disk"):
			state["disk"] = {}
	return state
