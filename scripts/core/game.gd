extends Node
## Autoload "Game": owns the running state (network, benches, career, disk) and
## drives the simulations at a fixed rate, independent of rendering.

signal notify(text: String, sev: int)            ## 0 info, 1 warning, 2 error, 3 success
signal stock_changed
signal state_loaded
signal carry_requested(bench: Bench, object_id: String)
signal open_app_requested(app: String, arg: Variant)

enum Mode { MENU, CAREER, FREE }

const SLOT := "career"
const SLOT_FREE := "practice"
const BENCHES := [
	["basic_a", "Basic bench A", "bench", "basic_lab"], ["basic_b", "Basic bench B", "bench", "basic_lab"],
	["adv_a", "Advanced bench A", "bench", "advanced_lab"], ["adv_b", "Advanced bench B", "bench", "advanced_lab"],
	["iot_a", "IoT bench A", "bench", "iot_lab"], ["iot_b", "IoT bench B", "bench", "iot_lab"],
	["install_a", "Installation wall", "panel", "installation"], ["ind_a", "Control cabinet", "panel", "industrial"],
]
const START_OBJECTS := {
	"basic_a": [["flashlight", 600, -180, 2.6]], "basic_b": [["flashlight", 600, -180, 2.6]],
	"adv_a": [["flashlight", 620, -200, 2.6], ["target_block", 640, 120, 0.0], ["magnet", 560, 240, 0.3]],
	"adv_b": [["heat_gun", 640, -160, -1.2]],
	"iot_a": [["plant_pot", 640, -200, 0.0], ["watering_can", 660, 60, 3.0], ["rfid_card", 520, 250, 0.2], ["heat_gun", -640, 160, 1.6], ["target_block", 480, -230, 0.0]],
	"iot_b": [["plant_pot", 640, -200, 0.0], ["watering_can", 660, 60, 3.0], ["rfid_card", 520, 250, 0.2], ["flashlight", -640, 160, 1.9], ["magnet", 420, 260, 0.3]],
}

var mode := Mode.MENU
var network := NetworkSim.new()
var benches := {}                    ## id -> Bench
var career := Career.new()
var stock := {}
var disk := VirtualDisk.new()
var dashboard := DashboardModel.new()
var solder := SolderBench.new()
var missions: MissionRunner
var player_state := {}
var os_state := {}
var room_states := {}                ## room id -> lights on
var running := false                 ## simulation clock enabled
var sim_time := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	missions = MissionRunner.new()
	reset()


## Fresh state for a new game or for tests.
func reset() -> void:
	network = NetworkSim.new()
	benches.clear()
	for b: Array in BENCHES:
		var area := Vector2(1500, 600)
		if b[2] == "panel":
			area = Vector2(1220, 930) if b[0] == "ind_a" else Vector2(1660, 1260)
		var bench := Bench.new(b[0], b[1], b[2], b[3], area)
		bench.sim.network = network
		bench.notice.connect(func(m: String, s: int) -> void: notify.emit(m, s))
		bench.sim.component_failed.connect(_on_component_failed.bind(bench))
		for o: Array in START_OBJECTS.get(b[0], []):
			bench.add_object(o[0], o[1], o[2], o[3])
		benches[b[0]] = bench
	career = Career.new()
	career.level_up.connect(_on_level_up)
	stock = {}
	disk = VirtualDisk.new()
	dashboard = DashboardModel.new()
	dashboard.setup(network)
	dashboard.alert.connect(func(t: String) -> void: notify.emit("Dashboard alert: " + t, 1))
	solder = SolderBench.new()
	install_examples()
	player_state = {}
	os_state = {}
	room_states = {}
	missions.reset()
	_grant_kits()


func start(m: Mode) -> void:
	mode = m
	running = true
	get_tree().paused = false


func stop() -> void:
	mode = Mode.MENU
	running = false
	get_tree().paused = false


func _physics_process(dt: float) -> void:
	if running:
		step(minf(dt, 0.05))


## One simulation step for everything. Also called directly by headless tests.
func step(dt: float) -> void:
	sim_time += dt
	career.stats.play_time += dt
	network.tick(dt)
	dashboard.tick(dt)
	for b: Bench in benches.values():
		b.tick(dt)
	missions.tick(dt)


# --- parts --------------------------------------------------------------------------

func unlimited() -> bool:
	return mode != Mode.CAREER


func is_unlocked(def: ComponentDef) -> bool:
	return unlimited() or def.level <= career.level() or missions.allows(def.id)


func has_stock(type: String) -> bool:
	return unlimited() or int(stock.get(type, 0)) > 0


func adjust_stock(type: String, n: int) -> void:
	if unlimited() or n == 0:
		return
	stock[type] = maxi(int(stock.get(type, 0)) + n, 0)
	stock_changed.emit()


## Hands out the starter kit of every level reached so far.
func _grant_kits() -> void:
	while career.kits < career.level():
		career.kits += 1
		for id in ComponentLibrary.order():
			var def := ComponentLibrary.get_def(id)
			if def.level == career.kits and not def.hidden:
				stock[id] = int(stock.get(id, 0)) + Career.kit_count(id)
	stock_changed.emit()


## Tops the stock up so that a mission can always be built.
func ensure_stock(needs: Dictionary) -> void:
	for t: String in needs:
		if int(stock.get(t, 0)) < int(needs[t]):
			stock[t] = int(needs[t])
	stock_changed.emit()


func buy(type: String) -> String:
	var def := ComponentLibrary.get_def(type)
	var p := Career.price(def)
	if not is_unlocked(def):
		return "%s unlocks at level %d" % [def.display_name, def.level]
	if career.credits < p:
		return "Not enough credits (%d needed)" % p
	career.credits -= p
	adjust_stock(type, 1)
	career.changed.emit()
	return ""


func _on_level_up(l: int) -> void:
	_grant_kits()
	Sfx.ui("levelup")
	notify.emit("Level %d reached: %s. New parts were added to your inventory." % [l, Career.LEVELS[l - 1]], 3)


func _on_component_failed(id: String, reason: String, bench: Bench) -> void:
	career.stats.failures += 1
	notify.emit("%s, %s: %s" % [bench.title, id, reason], 2)


# --- boards -------------------------------------------------------------------------

## Every USB-connected board in the building: [{port, bench, inst, model}]
func boards() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n := 3
	for b: Bench in benches.values():
		for inst in b.sim.graph.of_model("mcu"):
			out.append({"port": "COM%d" % n, "bench": b, "inst": inst, "model": inst.model, "key": b.id + "/" + inst.id})
			n += 1
	return out


func board_by_key(key: String) -> Dictionary:
	for b in boards():
		if b.key == key:
			return b
	return {}


# --- examples -----------------------------------------------------------------------

func install_examples() -> void:
	var dir := "res://data/projects/examples"
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in ["ino", "py", "ladder", "circuit"]:
			disk.files["/Examples/" + f] = {"text": FileAccess.get_file_as_string(dir + "/" + f), "time": 0}


# --- persistence ----------------------------------------------------------------------

func to_dict() -> Dictionary:
	var bs := {}
	for id: String in benches:
		bs[id] = benches[id].to_dict()
	return {"mode": int(mode), "career": career.to_dict(), "stock": stock.duplicate(), "benches": bs, "network": network.to_dict(), "dashboard": dashboard.to_dict(), "solder": solder.to_dict(),
		"disk": disk.to_dict(), "player": player_state.duplicate(true), "os": os_state.duplicate(true), "mission": missions.to_dict(),
		"rooms": room_states.duplicate(), "sim_time": sim_time}


func from_dict(d: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	reset()
	mode = int(d.get("mode", Mode.CAREER)) as Mode
	career.from_dict(d.get("career", {}))
	stock = {}
	for t: String in d.get("stock", {}):
		if ComponentLibrary.get_def(t):
			stock[t] = int(d.stock[t])
	_grant_kits()
	network.from_dict(d.get("network", {}))
	dashboard.from_dict(d.get("dashboard", {}))
	solder.from_dict(d.get("solder", {}))
	var bs: Dictionary = d.get("benches", {})
	for id: String in bs:
		if benches.has(id):
			problems.append_array(benches[id].from_dict(bs[id]))
		else:
			problems.append("Bench '%s' no longer exists" % id)
	disk.from_dict(d.get("disk", {}))
	install_examples()
	player_state = d.get("player", {})
	os_state = d.get("os", {})
	room_states = d.get("rooms", {})
	sim_time = d.get("sim_time", 0.0)
	missions.from_dict(d.get("mission", {}))
	state_loaded.emit()
	return problems


func save_game() -> bool:
	var ok := SaveSystem.write(SLOT if mode == Mode.CAREER else SLOT_FREE, to_dict())
	if not ok:
		notify.emit(SaveSystem.last_error, 2)
	return ok


func load_game(slot: String) -> bool:
	var d := SaveSystem.read(slot)
	if d.is_empty():
		notify.emit("Loading failed: " + SaveSystem.last_error, 2)
		return false
	if SaveSystem.used_backup:
		notify.emit(SaveSystem.last_error, 1)
	for p in from_dict(d):
		notify.emit("Restore: " + p, 1)
	return true
