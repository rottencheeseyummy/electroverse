extends Node
## Autoload "Settings": user preferences, key bindings and their application.
## Stored in user://settings.cfg, independent of save games.

signal changed(key: String)

const PATH := "user://settings.cfg"
const DEFAULTS := {
	"resolution": "1600x900", "fullscreen": false, "vsync": true, "max_fps": 0,
	"quality": 1, "shadows": 1, "sensitivity": 0.22, "invert_y": false, "fov": 72.0, "head_bob": true,
	"vol_master": 0.8, "vol_sfx": 0.9, "vol_ambience": 0.55, "vol_ui": 0.7,
	"ui_scale": 1.0, "show_fps": false, "wire_values": true,
}
const RESOLUTIONS := ["1280x720", "1366x768", "1600x900", "1920x1080", "1920x1200", "2560x1080", "2560x1440", "3440x1440", "3840x2160"]
const QUALITY := ["Low", "Medium", "High", "Ultra"]
## action -> [label, default physical key or mouse button code (negative)]
const ACTIONS := {
	"move_forward": ["Move forward", KEY_W], "move_back": ["Move back", KEY_S], "move_left": ["Move left", KEY_A],
	"move_right": ["Move right", KEY_D], "sprint": ["Sprint", KEY_SHIFT], "crouch": ["Crouch", KEY_C], "jump": ["Jump", KEY_SPACE],
	"interact": ["Interact", KEY_E], "primary": ["Primary action", -MOUSE_BUTTON_LEFT], "secondary": ["Secondary action", -MOUSE_BUTTON_RIGHT],
	"rotate": ["Rotate object", KEY_R], "inventory": ["Inventory", KEY_TAB], "pause": ["Pause / close", KEY_ESCAPE],
	"journal": ["Assignment journal", KEY_J], "delete_item": ["Remove part or wire", KEY_DELETE],
	"tool_1": ["Tool: hand", KEY_1], "tool_2": ["Tool: wire", KEY_2], "tool_3": ["Tool: meter probes", KEY_3],
	"tool_4": ["Tool: scope probes", KEY_4], "tool_5": ["Tool: cutter", KEY_5], "undo": ["Undo on bench", KEY_Z],
}

var values := DEFAULTS.duplicate()
var bindings := {}                   ## action -> int (key, or -mouse button)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in ACTIONS:
		bindings[a] = ACTIONS[a][1]
	load_file()
	apply_bindings()
	for bus: String in ["Sfx", "Ambience", "Ui"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	apply_all()


func get_value(k: String) -> Variant:
	return values.get(k, DEFAULTS.get(k))


func set_value(k: String, v: Variant) -> void:
	if values.get(k) == v:
		return
	values[k] = v
	apply(k)
	save_file()
	changed.emit(k)


func load_file() -> void:
	var cf := ConfigFile.new()
	var err := cf.load(PATH)
	if err != OK:
		if err != ERR_FILE_NOT_FOUND:
			push_warning("Settings file is unreadable (%s); defaults are used." % error_string(err))
		return
	for k: String in DEFAULTS:
		var v: Variant = cf.get_value("settings", k, DEFAULTS[k])
		if typeof(v) == typeof(DEFAULTS[k]):
			values[k] = v
	for a: String in ACTIONS:
		bindings[a] = int(cf.get_value("bindings", a, bindings[a]))


func save_file() -> void:
	var cf := ConfigFile.new()
	for k: String in values:
		cf.set_value("settings", k, values[k])
	for a: String in bindings:
		cf.set_value("bindings", a, bindings[a])
	var err := cf.save(PATH)
	if err != OK:
		push_error("Settings could not be saved: " + error_string(err))


func reset() -> void:
	values = DEFAULTS.duplicate()
	for a in ACTIONS:
		bindings[a] = ACTIONS[a][1]
	apply_bindings()
	apply_all()
	save_file()
	changed.emit("")


# --- key bindings -----------------------------------------------------------

static func _event_for(code: int) -> InputEvent:
	if code < 0:
		var mb := InputEventMouseButton.new()
		mb.button_index = (-code) as MouseButton
		return mb
	var k := InputEventKey.new()
	k.physical_keycode = code as Key
	return k


func apply_bindings() -> void:
	for a: String in ACTIONS:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		InputMap.action_erase_events(a)
		InputMap.action_add_event(a, _event_for(bindings[a]))


## Rebinds an action. A code already used by another action is swapped.
func rebind(action: String, code: int) -> String:
	var note := ""
	for other: String in bindings:
		if other != action and bindings[other] == code:
			bindings[other] = bindings[action]
			note = "%s was swapped with %s" % [ACTIONS[action][0], ACTIONS[other][0]]
	bindings[action] = code
	apply_bindings()
	save_file()
	changed.emit("bindings")
	return note


static func code_name(code: int) -> String:
	if code < 0:
		return ["", "LMB", "RMB", "MMB", "Wheel up", "Wheel down", "", "", "Mouse 4", "Mouse 5"][mini(-code, 9)]
	return OS.get_keycode_string(code)


func key_name(action: String) -> String:
	return code_name(bindings.get(action, 0))


# --- application ------------------------------------------------------------

func apply_all() -> void:
	for k in ["resolution", "vsync", "max_fps", "vol_master", "vol_sfx", "vol_ambience", "vol_ui", "ui_scale", "quality"]:
		apply(k)


func apply(k: String) -> void:
	match k:
		"resolution", "fullscreen":
			_apply_window()
		"vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)
		"max_fps":
			Engine.max_fps = int(values.max_fps)
		"vol_master":
			_volume("Master", values[k])
		"vol_sfx":
			_volume("Sfx", values[k])
		"vol_ambience":
			_volume("Ambience", values[k])
		"vol_ui":
			_volume("Ui", values[k])
		"ui_scale":
			get_tree().root.content_scale_factor = clampf(float(values.ui_scale), 0.7, 1.6)
		"quality":
			var vp := get_viewport()
			vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][int(values.quality)]
			vp.scaling_3d_scale = [0.77, 1.0, 1.0, 1.0][int(values.quality)]
			vp.use_debanding = true


func _apply_window() -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("editor_hint") or "--fixed-window" in OS.get_cmdline_user_args():
		return
	if values.fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var p: PackedStringArray = String(values.resolution).split("x")
	var want := Vector2i(int(p[0]), int(p[1]))
	var scr := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var sz := Vector2i(mini(want.x, scr.size.x), mini(want.y, scr.size.y))
	DisplayServer.window_set_size(sz)
	DisplayServer.window_set_position(scr.position + (scr.size - sz) / 2)


func _volume(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.001)
