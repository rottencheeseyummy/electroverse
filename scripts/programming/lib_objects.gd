class_name LibObjects
extends RefCounted
## Implementations of the supported Arduino and MicroPython library classes.


static func create(cls: String, args: Array, vm: McuVm) -> LibObject:
	var o: LibObject
	match cls:
		"HardwareSerial": o = SerialObj.new()
		"WiFiClass": o = WifiObj.new()
		"WiFiClient", "TwoWire", "SPIClass": o = DummyObj.new()
		"PubSubClient": o = MqttObj.new()
		"DHT": o = DhtObj.new()
		"Servo": o = ServoObj.new()
		"LiquidCrystal_I2C": o = LcdObj.new()
		"Adafruit_SSD1306": o = OledObj.new()
		"MFRC522": o = RfidObj.new()
		"py.Pin": o = PyPin.new()
		"py.ADC": o = PyAdc.new()
		"py.PWM": o = PyPwm.new()
		"py.DHT11", "py.DHT22": o = PyDht.new()
		"py.WLAN": o = PyWlan.new()
		"py.MQTTClient": o = PyMqtt.new()
	if o == null:
		return null
	o.bind(vm)
	if o.has_method("init"):
		if cls.begins_with("py.DHT"):
			args = args + [11 if cls == "py.DHT11" else 22]
		o.call("init", args)
	return o if vm.state != McuVm.State.FAULT else null


## Arduino Print::print formatting.
static func print_text(a: Array) -> String:
	if a.is_empty():
		return ""
	var v: Variant = a[0]
	if v is String:
		return v
	if v is float:
		return McuVm.to_text(v, CT.F32, int(a[1]) if a.size() > 1 else 2)
	var base := int(a[1]) if a.size() > 1 else 10
	return String.num_int64(int(v), base, true) if base != 10 else str(int(v))


## Decodes the 40-bit DHT frame the way the selected driver would, so a wrong
## sensor type in the code produces the same nonsense values as on real hardware.
static func decode_dht(host: McuModel, pin: int, driver: int) -> Dictionary:
	var dev := host.device_on_pin(pin, "DATA", ["dht11", "dht22"])
	if dev == null:
		return {"ok": false}
	var r: Dictionary = (dev.model as SensorModels.BusSensorModel).read_dht(host.now())
	if not r.ok:
		return r
	var real := 11 if dev.def.extra.kind == "dht11" else 22
	if real == driver:
		return r
	if real == 11:
		return {"ok": true, "temperature": int(r.temperature) * 256 / 10.0, "humidity": int(r.humidity) * 256 / 10.0}
	return {"ok": true, "temperature": float(int(r.temperature * 10.0) >> 8), "humidity": float(int(r.humidity * 10.0) >> 8)}


class DummyObj:
	extends LibObject

	func call_method(m: String, _args: Array) -> Variant:
		return 1 if m == "connected" and host.net_dev and host.net_dev.is_online() else 0


class SerialObj:
	extends LibObject

	func type_label() -> String:
		return "Serial"

	func _w(s: String) -> int:
		host.serial_write(s)
		vm.spend_us(10.0 + s.length() * 1.5)
		return s.length()

	func m_begin(a: Array) -> Variant:
		host.serial_begin(int(a[0]))
		return 0

	func m_end(_a: Array) -> Variant:
		host.serial_baud = 0
		return 0

	func m_print(a: Array) -> Variant:
		return _w(LibObjects.print_text(a))

	func m_println(a: Array) -> Variant:
		return _w(LibObjects.print_text(a) + "\n")

	func m_printf(a: Array) -> Variant:
		return _w(vm.natives.format(a[0], a.slice(1)))

	func m_write(a: Array) -> Variant:
		return _w(char(int(a[0]) & 0xFF))

	func m_available(_a: Array) -> Variant:
		return host.serial_rx.length()

	func m_peek(_a: Array) -> Variant:
		return host.serial_rx.unicode_at(0) if host.serial_rx != "" else -1

	func m_read(_a: Array) -> Variant:
		if host.serial_rx == "":
			return -1
		var c := host.serial_rx.unicode_at(0)
		host.serial_rx = host.serial_rx.substr(1)
		return c

	func m_readString(_a: Array) -> Variant:
		var s := host.serial_rx
		host.serial_rx = ""
		return s

	func m_readStringUntil(a: Array) -> Variant:
		var k := host.serial_rx.find(char(int(a[0])))
		var s := host.serial_rx if k < 0 else host.serial_rx.substr(0, k)
		host.serial_rx = "" if k < 0 else host.serial_rx.substr(k + 1)
		return s

	func _number(f: bool) -> Variant:
		var s := host.serial_rx
		var k := 0
		while k < s.length() and not (s[k].is_valid_int() or s[k] == "-"):
			k += 1
		var e := k
		while e < s.length() and (s[e].is_valid_int() or (e == k and s[e] == "-") or (f and s[e] == ".")):
			e += 1
		host.serial_rx = s.substr(e)
		return s.substr(k, e - k).to_float() if f else s.substr(k, e - k).to_int()

	func m_parseInt(_a: Array) -> Variant:
		return _number(false)

	func m_parseFloat(_a: Array) -> Variant:
		return _number(true)

	func m_setTimeout(_a: Array) -> Variant:
		return 0

	func m_flush(_a: Array) -> Variant:
		return 0


class DhtObj:
	extends LibObject
	var pin := 0
	var type := 22

	func init(a: Array) -> void:
		pin = int(a[0])
		type = int(a[1])

	func m_begin(_a: Array) -> Variant:
		host.pin_mode(pin, 2)
		return 0

	func _read(k: String) -> float:
		vm.spend_us(4500.0)
		var r := LibObjects.decode_dht(host, pin, type)
		return r[k] if r.ok else NAN

	func m_readTemperature(a: Array) -> Variant:
		var t := _read("temperature")
		return t * 1.8 + 32.0 if not a.is_empty() and a[0] else t

	func m_readHumidity(_a: Array) -> Variant:
		return _read("humidity")

	func m_computeHeatIndex(a: Array) -> Variant:
		# Rothfusz regression, input in Celsius unless the third argument is true
		var t: float = a[0]
		var c: bool = a.size() > 2 and not a[2]
		if c:
			t = t * 1.8 + 32.0
		var h: float = a[1]
		var hi := 0.5 * (t + 61.0 + (t - 68.0) * 1.2 + h * 0.094)
		if hi > 79.0:
			hi = -42.379 + 2.04901523 * t + 10.14333127 * h - 0.22475541 * t * h - 0.00683783 * t * t - 0.05481717 * h * h \
				+ 0.00122874 * t * t * h + 0.00085282 * t * h * h - 0.00000199 * t * t * h * h
		return (hi - 32.0) / 1.8 if c else hi


class ServoObj:
	extends LibObject
	var pin := -1
	var angle := 90

	func m_attach(a: Array) -> Variant:
		pin = int(a[0])
		if not host.can_output(pin):
			vm.raise("Servo.attach(): pin %d cannot be used as an output" % pin)
			return 0
		_out(1500.0)
		return 1

	func _out(us: float) -> void:
		if pin >= 0:
			host.pwm_write(pin, us / 20000.0, 50.0)

	func m_write(a: Array) -> Variant:
		angle = clampi(int(a[0]), 0, 180)
		_out(544.0 + angle / 180.0 * 1856.0)
		return 0

	func m_writeMicroseconds(a: Array) -> Variant:
		var us := clampf(float(a[0]), 544.0, 2400.0)
		angle = roundi((us - 544.0) / 1856.0 * 180.0)
		_out(us)
		return 0

	func m_read(_a: Array) -> Variant:
		return angle

	func m_attached(_a: Array) -> Variant:
		return 1 if pin >= 0 else 0

	func m_detach(_a: Array) -> Variant:
		if pin >= 0:
			host.digital_write(pin, 0)
		pin = -1
		return 0

	func m_setPeriodHertz(_a: Array) -> Variant:
		return 0


class LcdObj:
	extends LibObject
	var addr := 0x27
	var row := 0
	var col := 0

	func init(a: Array) -> void:
		addr = int(a[0])

	func _dev() -> ActuatorModels.TextDisplayModel:
		vm.spend_us(300.0)
		var d := host.i2c_device(addr, "lcd")
		return d.model if d else null

	func m_init(_a: Array) -> Variant:
		var d := _dev()
		if d:
			d.inited = true
			d.clear()
		row = 0
		col = 0
		return 0

	func m_begin(a: Array) -> Variant:
		return m_init(a)

	func m_backlight(_a: Array) -> Variant:
		var d := _dev()
		if d:
			d.backlight = true
		return 0

	func m_noBacklight(_a: Array) -> Variant:
		var d := _dev()
		if d:
			d.backlight = false
		return 0

	func m_clear(_a: Array) -> Variant:
		var d := _dev()
		if d:
			d.clear()
		row = 0
		col = 0
		return 0

	func m_home(_a: Array) -> Variant:
		row = 0
		col = 0
		return 0

	func m_setCursor(a: Array) -> Variant:
		col = int(a[0])
		row = int(a[1])
		return 0

	func m_print(a: Array) -> Variant:
		var s := LibObjects.print_text(a)
		var d := _dev()
		if d and d.inited:
			d.write_at(row, col, s)
		col += s.length()
		return s.length()


class OledObj:
	extends LibObject
	var addr := 0x3C
	var buf: Array = []
	var row := 0
	var col := 0
	var ready := false

	func m_begin(a: Array) -> Variant:
		if a.size() > 1:
			addr = int(a[1])
		var d := host.i2c_device(addr, "oled")
		ready = d != null
		if d:
			d.model.inited = true
			d.model.clear()
		m_clearDisplay([])
		return 1 if ready else 0

	func m_clearDisplay(_a: Array) -> Variant:
		buf = []
		for k in 8:
			buf.append("".rpad(21))
		row = 0
		col = 0
		return 0

	func m_setTextSize(_a: Array) -> Variant:
		return 0

	func m_setTextColor(_a: Array) -> Variant:
		return 0

	func m_setCursor(a: Array) -> Variant:
		col = int(a[0]) / 6
		row = int(a[1]) / 8
		return 0

	func m_print(a: Array) -> Variant:
		var s := LibObjects.print_text(a)
		for ch in s:
			if ch == "\n" or col >= 21:
				row += 1
				col = 0
				if ch == "\n":
					continue
			if row >= 0 and row < buf.size():
				buf[row] = buf[row].substr(0, col) + ch + buf[row].substr(col + 1)
			col += 1
		return s.length()

	func m_println(a: Array) -> Variant:
		return m_print([LibObjects.print_text(a) + "\n"])

	func m_display(_a: Array) -> Variant:
		vm.spend_us(5000.0)
		var d := host.i2c_device(addr, "oled")
		if d and d.model.inited:
			for k in buf.size():
				d.model.write_at(k, 0, buf[k])
		return 0


class UidObj:
	extends LibObject
	var bytes: Array = [0, 0, 0, 0]

	func get_prop(nm: String) -> Variant:
		return bytes.size() if nm == "size" else bytes


class RfidObj:
	extends LibObject
	var ss := 10
	var uid := UidObj.new()
	var seen := ""
	var ready := false

	func init(a: Array) -> void:
		ss = int(a[0])

	func get_prop(_nm: String) -> Variant:
		return uid

	func _dev() -> SensorModels.BusSensorModel:
		var d := host.device_on_pin(ss, "SDA", ["rc522"])
		if d == null:
			return null
		for pr in host.profile.spi:
			if not host.pin_on_device(int(host.profile.spi[pr]), d, pr):
				host.notice("RC522: %s is not wired to pin %d" % [pr, host.profile.spi[pr]])
				return null
		return d.model if d.model.powered else null

	func m_PCD_Init(_a: Array) -> Variant:
		ready = _dev() != null
		return 0

	func m_PICC_IsNewCardPresent(_a: Array) -> Variant:
		vm.spend_us(800.0)
		var d := _dev()
		var c := d.card() if d and ready else ""
		if c == "":
			seen = ""
			return 0
		return 1 if c != seen else 0

	func m_PICC_ReadCardSerial(_a: Array) -> Variant:
		var d := _dev()
		var c := d.card() if d else ""
		if c == "":
			return 0
		uid.bytes = []
		for h in c.split(" ", false):
			uid.bytes.append(h.hex_to_int())
		return 1

	func m_PICC_HaltA(_a: Array) -> Variant:
		var d := _dev()
		seen = d.card() if d else ""
		return 0

	func m_PCD_StopCrypto1(_a: Array) -> Variant:
		return 0


class WifiObj:
	extends LibObject

	func type_label() -> String:
		return "WiFi"

	func m_begin(a: Array) -> Variant:
		if host.net_dev == null:
			return 6
		host.sim.network.wifi_begin(host.net_dev, str(a[0]), str(a[1]) if a.size() > 1 else "", host.sim.net_ssid_range)
		return 6

	func m_status(_a: Array) -> Variant:
		return host.net_dev.arduino_status() if host.net_dev else 6

	func m_isConnected(_a: Array) -> Variant:
		return 1 if host.net_dev and host.net_dev.is_online() else 0

	func m_localIP(_a: Array) -> Variant:
		return host.net_dev.ip if host.net_dev and host.net_dev.is_online() else "0.0.0.0"

	func m_gatewayIP(_a: Array) -> Variant:
		return host.sim.network.gateway_of(host.net_dev) if host.net_dev else "0.0.0.0"

	func m_macAddress(_a: Array) -> Variant:
		return host.net_dev.mac if host.net_dev else "00:00:00:00:00:00"

	func m_SSID(_a: Array) -> Variant:
		return host.net_dev.ssid if host.net_dev and host.net_dev.is_online() else ""

	func m_RSSI(_a: Array) -> Variant:
		return host.net_dev.rssi if host.net_dev and host.net_dev.is_online() else 0

	func m_disconnect(_a: Array) -> Variant:
		if host.net_dev:
			host.sim.network.wifi_disconnect(host.net_dev)
		return 0

	func m_reconnect(_a: Array) -> Variant:
		if host.net_dev:
			host.sim.network.wifi_begin(host.net_dev, host.net_dev.want_ssid, host.net_dev.want_pass, host.sim.net_ssid_range)
		return 0

	func m_mode(_a: Array) -> Variant:
		return 0

	func m_setHostname(a: Array) -> Variant:
		if host.net_dev:
			host.net_dev.name = str(a[0])
		return 0


class MqttObj:
	extends LibObject
	var server := ""
	var port := 1883
	var cb := -1
	var session: Object = null
	var code := -1

	func init(_a: Array) -> void:
		pass

	func m_setClient(_a: Array) -> Variant:
		return 0

	func m_setServer(a: Array) -> Variant:
		server = str(a[0])
		port = int(a[1])
		return 0

	func m_setCallback(a: Array) -> Variant:
		cb = int(a[0])
		return 0

	func m_setKeepAlive(_a: Array) -> Variant:
		return 0

	func m_connect(a: Array) -> Variant:
		var user := ""
		var pw := ""
		var will := {}
		if a.size() == 3:
			user = str(a[1])
			pw = str(a[2])
		elif a.size() == 5:
			will = {"topic": str(a[1]), "retain": bool(a[3]), "payload": str(a[4])}
		elif a.size() == 7:
			user = str(a[1]) if a[1] is String else ""
			pw = str(a[2]) if a[2] is String else ""
			will = {"topic": str(a[3]), "retain": bool(a[5]), "payload": str(a[6])}
		return _connect(str(a[0]), user, pw, will)

	func _connect(id: String, user: String, pw: String, will: Dictionary) -> int:
		if host.net_dev == null:
			code = -2
			return 0
		var r: Dictionary = host.sim.network.mqtt_connect(host.net_dev, id, server, port, user, pw, will)
		code = r.code
		session = r.session
		vm.sleep_us(float(r.time) * 1e6)
		return 1 if code == 0 else 0

	func m_connected(_a: Array) -> Variant:
		if session and not session.connected and code == 0:
			code = -3
		return 1 if session and session.connected else 0

	func m_state(_a: Array) -> Variant:
		m_connected([])
		return code

	func m_publish(a: Array) -> Variant:
		vm.spend_us(300.0)
		if m_connected([]) == 0:
			return 0
		return 1 if host.sim.network.publish(session, str(a[0]), str(a[1]), a.size() > 2 and bool(a[2])) == "" else 0

	func m_subscribe(a: Array) -> Variant:
		if m_connected([]) == 0:
			return 0
		return 1 if host.sim.network.subscribe(session, str(a[0])) == "" else 0

	func m_unsubscribe(a: Array) -> Variant:
		if m_connected([]) == 0:
			return 0
		host.sim.network.unsubscribe(session, str(a[0]))
		return 1

	func m_loop(_a: Array) -> Variant:
		vm.spend_us(40.0)
		if m_connected([]) == 0:
			return 0
		session.touch(host.sim.network.time)
		while not session.inbox.is_empty():
			var m: Dictionary = session.inbox.pop_front()
			if cb >= 0:
				var bytes := []
				for ch in String(m.payload).to_utf8_buffer():
					bytes.append(ch)
				vm.queue_callback(cb, [m.topic, bytes, bytes.size()])
		return 1

	func m_disconnect(_a: Array) -> Variant:
		if session:
			host.sim.network.mqtt_disconnect(session)
		code = -1
		return 0


# --- MicroPython ------------------------------------------------------------

class PyPin:
	extends LibObject
	var pin := 0
	var mode := 0

	func type_label() -> String:
		return "Pin"

	func init(a: Array) -> void:
		var kw := {}
		if not a.is_empty() and a[-1] is PyKw:
			kw = a.pop_back().map
		if a.is_empty():
			vm.raise("TypeError: Pin() needs a pin number")
			return
		pin = int(a[0].pin) if a[0] is PyPin else int(a[0])
		if not host.profile.pin_names.has(pin):
			vm.raise("ValueError: invalid pin %d" % pin)
			return
		mode = int(a[1]) if a.size() > 1 else 0
		var pull: Variant = a[2] if a.size() > 2 else kw.get("pull")
		host.pin_mode(pin, 1 if mode == 1 else (2 if pull == 2 else (3 if pull == 1 else 0)))
		if kw.has("value"):
			host.digital_write(pin, 1 if kw.value else 0)

	func m_value(a: Array) -> Variant:
		vm.spend_us(4.0)
		if a.is_empty():
			return host.digital_read(pin)
		host.digital_write(pin, 1 if a[0] else 0)
		return null

	func m_on(_a: Array) -> Variant:
		host.digital_write(pin, 1)
		return null

	func m_off(_a: Array) -> Variant:
		host.digital_write(pin, 0)
		return null

	func m_toggle(_a: Array) -> Variant:
		host.digital_write(pin, 0 if host.output_level(pin) else 1)
		return null


class PyAdc:
	extends LibObject
	var pin := 0

	func type_label() -> String:
		return "ADC"

	func init(a: Array) -> void:
		pin = int(a[0].pin) if a[0] is PyPin else int(a[0])
		if not host.profile.adc.has(pin):
			vm.raise("ValueError: pin %d has no ADC" % pin)

	func m_read(_a: Array) -> Variant:
		vm.spend_us(100.0)
		return host.analog_read(pin)

	func m_read_u16(_a: Array) -> Variant:
		vm.spend_us(100.0)
		return host.analog_read(pin) * 65535 / 4095

	func m_read_uv(_a: Array) -> Variant:
		vm.spend_us(100.0)
		return int(host.analog_read(pin) * 3.3e6 / 4095.0)

	func m_atten(_a: Array) -> Variant:
		return null

	func m_width(_a: Array) -> Variant:
		return null


class PyPwm:
	extends LibObject
	var pin := 0
	var f := 5000.0
	var d := 0.0

	func type_label() -> String:
		return "PWM"

	func init(a: Array) -> void:
		var kw := {}
		if a[-1] is PyKw:
			kw = a.pop_back().map
		pin = int(a[0].pin) if a[0] is PyPin else int(a[0])
		f = float(kw.get("freq", a[1] if a.size() > 1 else 5000))
		d = float(kw.get("duty", a[2] if a.size() > 2 else 0)) / 1023.0
		if kw.has("duty_u16"):
			d = float(kw.duty_u16) / 65535.0
		_out()

	func _out() -> void:
		host.pwm_write(pin, clampf(d, 0.0, 1.0), f)

	func m_freq(a: Array) -> Variant:
		if a.is_empty():
			return int(f)
		f = float(a[0])
		_out()
		return null

	func m_duty(a: Array) -> Variant:
		if a.is_empty():
			return roundi(d * 1023.0)
		d = float(a[0]) / 1023.0
		_out()
		return null

	func m_duty_u16(a: Array) -> Variant:
		if a.is_empty():
			return roundi(d * 65535.0)
		d = float(a[0]) / 65535.0
		_out()
		return null

	func m_duty_ns(a: Array) -> Variant:
		d = float(a[0]) * 1e-9 * f
		_out()
		return null

	func m_deinit(_a: Array) -> Variant:
		host.digital_write(pin, 0)
		return null


class PyDht:
	extends LibObject
	var pin := 0
	var type := 22
	var t := 0.0
	var h := 0.0

	func type_label() -> String:
		return "DHT%d" % type

	func init(a: Array) -> void:
		type = int(a[-1])
		pin = int(a[0].pin) if a[0] is PyPin else int(a[0])
		host.pin_mode(pin, 2)

	func m_measure(_a: Array) -> Variant:
		vm.spend_us(4500.0)
		var r := LibObjects.decode_dht(host, pin, type)
		if not r.ok:
			vm.raise("OSError: [Errno 116] ETIMEDOUT (sensor did not answer)")
			return null
		t = r.temperature
		h = r.humidity
		return null

	func m_temperature(_a: Array) -> Variant:
		return t

	func m_humidity(_a: Array) -> Variant:
		return h


class PyWlan:
	extends LibObject
	var is_active := false

	func type_label() -> String:
		return "WLAN"

	func init(_a: Array) -> void:
		pass

	func m_active(a: Array) -> Variant:
		if not a.is_empty():
			is_active = bool(a[0])
			if not is_active and host.net_dev:
				host.sim.network.wifi_disconnect(host.net_dev)
		return is_active

	func m_connect(a: Array) -> Variant:
		if not is_active:
			vm.raise("OSError: Wifi Not Started (call active(True) first)")
			return null
		if host.net_dev:
			host.sim.network.wifi_begin(host.net_dev, str(a[0]), str(a[1]) if a.size() > 1 else "", host.sim.net_ssid_range)
		return null

	func m_disconnect(_a: Array) -> Variant:
		if host.net_dev:
			host.sim.network.wifi_disconnect(host.net_dev)
		return null

	func m_isconnected(_a: Array) -> Variant:
		return host.net_dev != null and host.net_dev.is_online()

	func m_status(_a: Array) -> Variant:
		return host.net_dev.arduino_status() if host.net_dev else 0

	func m_ifconfig(_a: Array) -> Variant:
		if host.net_dev and host.net_dev.is_online():
			var gw: String = host.sim.network.gateway_of(host.net_dev)
			return [host.net_dev.ip, "255.255.255.0", gw, gw]
		return ["0.0.0.0", "0.0.0.0", "0.0.0.0", "0.0.0.0"]


class PyMqtt:
	extends LibObject
	var id := ""
	var server := ""
	var port := 1883
	var user := ""
	var pw := ""
	var cb: Variant = null
	var session: Object = null
	var will := {}

	func type_label() -> String:
		return "MQTTClient"

	func init(a: Array) -> void:
		var kw := {}
		if a[-1] is PyKw:
			kw = a.pop_back().map
		if a.size() < 2:
			vm.raise("TypeError: MQTTClient(client_id, server) needs two arguments")
			return
		id = str(a[0])
		server = str(a[1])
		port = int(kw.get("port", a[2] if a.size() > 2 else 1883))
		if port == 0:
			port = 1883
		user = str(kw.get("user", a[3] if a.size() > 3 else ""))
		pw = str(kw.get("password", a[4] if a.size() > 4 else ""))

	func m_set_callback(a: Array) -> Variant:
		cb = a[0]
		return null

	func m_set_last_will(a: Array) -> Variant:
		will = {"topic": str(a[0]), "payload": str(a[1]), "retain": a.size() > 2 and bool(a[2])}
		return null

	func m_connect(_a: Array) -> Variant:
		if host.net_dev == null:
			vm.raise("OSError: no network interface")
			return null
		var r: Dictionary = host.sim.network.mqtt_connect(host.net_dev, id, server, port, user, pw, will)
		if r.code != 0:
			vm.raise("OSError: [Errno 104] MQTT connection failed (%s)" % host.sim.network.mqtt_state_text(r.code))
			return null
		session = r.session
		vm.sleep_us(float(r.time) * 1e6)
		return 0

	func _need() -> bool:
		if session == null or not session.connected:
			vm.raise("OSError: [Errno 128] ENOTCONN (MQTT is not connected)")
			return false
		session.touch(host.sim.network.time)
		return true

	func m_publish(a: Array) -> Variant:
		if _need():
			var retain := false
			if a[-1] is PyKw:
				retain = bool(a.pop_back().map.get("retain", false))
			elif a.size() > 2:
				retain = bool(a[2])
			var e: String = host.sim.network.publish(session, PyOps.text(a[0]), PyOps.text(a[1]), retain)
			if e != "":
				vm.raise("ValueError: " + e)
		return null

	func m_subscribe(a: Array) -> Variant:
		if _need():
			var e: String = host.sim.network.subscribe(session, PyOps.text(a[0]))
			if e != "":
				vm.raise("ValueError: " + e)
		return null

	func m_check_msg(_a: Array) -> Variant:
		if _need():
			while not session.inbox.is_empty():
				var m: Dictionary = session.inbox.pop_front()
				if cb is FnRef:
					vm.queue_callback(cb, [m.topic, m.payload])
		return null

	func m_wait_msg(a: Array) -> Variant:
		vm.sleep_us(50000.0)
		return m_check_msg(a)

	func m_ping(_a: Array) -> Variant:
		_need()
		return null

	func m_disconnect(_a: Array) -> Variant:
		if session:
			host.sim.network.mqtt_disconnect(session)
		return null
