class_name BoardProfiles
extends RefCounted
## Logical pin maps and electrical limits of the simulated boards.
## See docs/GPIO_MAPPING.md.

static var _cache := {}


static func get_profile(id: String) -> Dictionary:
	if not _cache.has(id):
		match id:
			"mega": _cache[id] = _avr("Arduino Mega 2560", 54, 16, [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 44, 45, 46], 8192, 253952, 20, 21, {"SCK": 52, "MOSI": 51, "MISO": 50}, 53)
			"esp32": _cache[id] = _esp32()
			_: _cache[id] = _avr("Arduino Uno R3", 14, 6, [3, 5, 6, 9, 10, 11], 2048, 32256, 18, 19, {"SCK": 13, "MOSI": 11, "MISO": 12}, 10)
	return _cache[id]


static func _avr(nm: String, digital: int, analog: int, pwm: Array, ram: int, flash: int, sda: int, scl: int, spi: Dictionary, ss: int) -> Dictionary:
	var names := {}
	var consts := {"LED_BUILTIN": 13, "SDA": sda, "SCL": scl, "SS": ss, "MOSI": spi.MOSI, "MISO": spi.MISO, "SCK": spi.SCK}
	for k in digital:
		names[k] = str(k)
	var adc := {}
	for k in analog:
		names[digital + k] = "A%d" % k
		consts["A%d" % k] = digital + k
		adc[digital + k] = k
	return {"id": "mega" if digital > 14 else "uno", "name": nm, "int_bits": 16, "vio": 5.0, "ram": ram, "flash": flash, "pin_names": names, "pwm": pwm, "adc": adc,
		"adc_max": 1023, "consts": consts, "wifi": false, "input_only": [], "dac": [], "i2c": [sda, scl], "spi": spi, "led": 13, "i_max": 0.04, "r_on": 25.0,
		"rail5": "5V", "bod": 4.0, "idle_ma": 45.0, "us_per_op": 4.0, "pwm_freq": 490.0, "adc2": [], "pullup": 35000.0, "vmax_pin": 5.5, "digital": digital}


static func _esp32() -> Dictionary:
	var names := {}
	var consts := {"LED_BUILTIN": 2, "SDA": 21, "SCL": 22, "SS": 5, "MOSI": 23, "MISO": 19, "SCK": 18, "A0": 36, "A3": 39, "A4": 32, "A5": 33, "A6": 34, "A7": 35}
	var adc := {}
	for k in [36, 39, 34, 35, 32, 33, 25, 26, 27, 14, 12, 13, 23, 22, 1, 3, 21, 19, 18, 5, 17, 16, 4, 2, 15]:
		names[k] = "IO%d" % k
		if k in [32, 33, 34, 35, 36, 39, 0, 2, 4, 12, 13, 14, 15, 25, 26, 27]:
			adc[k] = k
	var pwm := []
	for k in names:
		if k < 34:
			pwm.append(k)
	return {"id": "esp32", "name": "ESP32 DevKit V1", "int_bits": 32, "vio": 3.3, "ram": 327680, "flash": 1310720, "pin_names": names, "pwm": pwm, "adc": adc,
		"adc_max": 4095, "consts": consts, "wifi": true, "input_only": [34, 35, 36, 39], "dac": [25, 26], "i2c": [21, 22], "spi": {"SCK": 18, "MOSI": 23, "MISO": 19}, "led": 2,
		"i_max": 0.04, "r_on": 30.0, "rail5": "VIN", "bod": 2.9, "idle_ma": 80.0, "us_per_op": 2.5, "pwm_freq": 1000.0, "adc2": [0, 2, 4, 12, 13, 14, 15, 25, 26, 27],
		"pullup": 45000.0, "vmax_pin": 3.6, "digital": 40}
