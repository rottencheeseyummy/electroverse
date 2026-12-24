class_name SimEnvironment
extends RefCounted
## Physical surroundings of a workstation. Sensors read these values; the
## world (room lights, player movement, targets on the bench) writes them.

signal changed(key: String)

const LIMITS := {
	"temperature": [-10.0, 80.0, "°C", "Air temperature"],
	"humidity": [5.0, 99.0, "%", "Relative humidity"],
	"light": [0.0, 2000.0, "lx", "Illuminance"],
	"distance": [2.0, 450.0, "cm", "Distance to target"],
	"motion": [0.0, 1.0, "", "Movement in PIR zone"],
	"obstacle": [1.0, 30.0, "cm", "Obstacle distance (IR)"],
	"soil": [0.0, 100.0, "%", "Soil moisture"],
	"rain": [0.0, 100.0, "%", "Rain intensity"],
	"gas": [100.0, 10000.0, "ppm", "Combustible gas"],
	"magnet": [0.0, 100.0, "mT", "Magnetic field"],
	"part": [0.0, 1.0, "", "Work-piece at sensor"],
}

var values := {
	"temperature": 24.5, "humidity": 55.0, "light": 350.0, "distance": 60.0, "motion": 0.0,
	"obstacle": 30.0, "soil": 28.0, "rain": 0.0, "gas": 300.0, "magnet": 0.0, "part": 0.0,
	"rfid_card": "",
}


func get_value(k: String) -> float:
	return float(values.get(k, 0.0))


func set_value(k: String, v: Variant) -> void:
	if LIMITS.has(k):
		v = clampf(float(v), LIMITS[k][0], LIMITS[k][1])
	if values.get(k) != v:
		values[k] = v
		changed.emit(k)


func to_dict() -> Dictionary:
	return values.duplicate()


func from_dict(d: Dictionary) -> void:
	for k in d:
		values[k] = d[k]
