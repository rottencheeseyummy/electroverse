class_name Career
extends RefCounted
## Player progress: experience, level, credits, results and unlocked parts.

signal changed
signal level_up(level: int)

const LEVELS := ["Electrical Fundamentals", "Electronics", "Microcontrollers", "Internet of Things", "Industrial Automation", "Engineering Projects"]
const THRESHOLDS := [0, 320, 800, 1500, 2350, 3300]
const KIT := {"resistor": 12, "led": 8, "capacitor_ceramic": 5, "capacitor_electrolytic": 4, "diode": 4, "push_button": 4, "npn": 4, "breadboard": 2,
	"fuse": 4, "terminal_block": 4, "pilot_lamp": 4, "mcb1": 3, "pb_start": 3, "pb_stop": 3, "contactor": 3, "relay24": 3}
const PRICES := {"Prototyping": 25, "Basic": 5, "Power": 40, "Instruments": 120, "Theory": 0, "Microcontrollers": 60, "Output": 20, "Sensors": 20, "Industrial": 80, "Installation": 30}

var xp := 0
var credits := 100
var results := {}                    ## mission id -> {score, best_time, hints, count}
var lessons := {}                    ## lesson id -> true
var kits := 0                        ## levels whose starter kit was handed out
var stats := {"wires": 0, "parts": 0, "failures": 0, "uploads": 0, "play_time": 0.0}


func level() -> int:
	var l := 1
	for k in THRESHOLDS.size():
		if xp >= THRESHOLDS[k]:
			l = k + 1
	return l


func level_name() -> String:
	return LEVELS[level() - 1]


## Progress inside the current level, 0..1.
func level_progress() -> float:
	var l := level()
	if l >= THRESHOLDS.size():
		return 1.0
	return inverse_lerp(float(THRESHOLDS[l - 1]), float(THRESHOLDS[l]), float(xp))


func add_xp(n: int) -> void:
	var before := level()
	xp += maxi(n, 0)
	changed.emit()
	for l in range(before + 1, level() + 1):
		level_up.emit(l)


static func kit_count(type: String) -> int:
	return KIT.get(type, 2)


static func price(def: ComponentDef) -> int:
	return int(PRICES.get(def.category, 20))


func to_dict() -> Dictionary:
	return {"xp": xp, "credits": credits, "results": results.duplicate(true), "lessons": lessons.duplicate(), "kits": kits, "stats": stats.duplicate()}


func from_dict(d: Dictionary) -> void:
	xp = int(d.get("xp", 0))
	credits = int(d.get("credits", 0))
	results = (d.get("results", {}) as Dictionary).duplicate(true)
	lessons = (d.get("lessons", {}) as Dictionary).duplicate()
	kits = int(d.get("kits", 0))
	stats.merge(d.get("stats", {}), true)
	changed.emit()
