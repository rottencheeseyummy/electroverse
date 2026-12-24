class_name McuModel
extends ComponentModel
## Arduino / ESP32 board: power rails, GPIO drivers and the program runtime.
##
## A GPIO pin is a real circuit element (source with output resistance, or a
## high-impedance input with optional pull-up). digitalWrite() changes that
## element; digitalRead()/analogRead() return the solved node voltage.

signal serial_output(text: String)
signal power_changed(on: bool)
signal program_changed

const MAX_OPS_PER_TICK := 2400
const PM_INPUT := 0
const PM_OUTPUT := 1
const PM_PULLUP := 2
const PM_PULLDOWN := 3

var profile: Dictionary = {}
var vm := McuVm.new()
var powered := false
var program: VmProgram
var pins := {}                    ## number -> {mode, level, duty, freq, el, node}
var ledc_channels := {}
var interrupts := {}              ## pin -> {fn, mode, last}
var serial_baud := 0
var serial_text := ""             ## output since power-up, trimmed to 32 kB
var serial_rx := ""
var net_dev: NetworkSim.NetDevice
var notices: Array[String] = []   ## hardware hints for the Device Manager
var burnt := {}
var _rail5: CircuitElement
var _load: CircuitElement
var _reg3: CircuitElement
var _target_us := 0.0
var _boot_abs := 0.0
var _tones := {}
var _io_dirty := false
var _touch := {}                  ## pin -> elements that share its node
var _echo := {}
var _in_slice := false
var _toggle_log := {}             ## pin -> number of level changes (missions)
var _fault_reported := false


func setup() -> void:
	profile = BoardProfiles.get_profile(inst.def.extra.get("board", "uno"))
	vm.us_per_op = profile.us_per_op
	_reset_pins()


func _reset_pins() -> void:
	for n: int in profile.pin_names:
		var old: Dictionary = pins.get(n, {})
		pins[n] = {"mode": PM_INPUT, "level": 0, "duty": -1.0, "freq": 0.0, "el": old.get("el"), "node": old.get("node", -1)}
	ledc_channels.clear()
	interrupts.clear()
	_tones.clear()


func dispose() -> void:
	if sim and sim.network and net_dev:
		sim.network.unregister_device(net_dev.id)
	super()


func pin_key(n: int) -> String:
	return inst.key(profile.pin_names[n])


# --- circuit ----------------------------------------------------------------

func build(b: NetBuilder) -> void:
	var gnd := b.node("GND")
	b.mark_ground("GND")
	var r5 := b.node(profile.rail5)
	_rail5 = b.limited_source(r5, gnd, 5.0 if profile.vio > 4.0 else 4.75, 0.5, 0.12)
	_rail5.enabled = bool(inst.params.get("usb", true)) and not inst.is_failed()
	if profile.rail5 == "5V" and b.wired("VIN"):
		var e := b.regulator(b.node("VIN"), r5, gnd, 4.98, CircuitElement.RegMode.LINEAR, 1.6, 0.8)
		e.enabled = not inst.is_failed()
	_load = b.resistor(r5, gnd, 5.0 / (float(profile.idle_ma) * 1e-3))
	_reg3 = b.regulator(r5, b.node("3V3"), gnd, 3.3, CircuitElement.RegMode.LINEAR, 0.35 if profile.vio > 4.0 else 1.1, 0.15 if profile.vio > 4.0 else 0.6)
	_reg3.enabled = not inst.is_failed()
	burnt = inst.state.get("burnt", {})
	_touch.clear()
	_echo.clear()
	for n: int in pins:
		var p: Dictionary = pins[n]
		var nm: String = profile.pin_names[n]
		p.el = null
		p.node = -1
		if not b.wired(nm):
			continue
		p.node = b.node(nm)
		p.el = b.source(p.node, gnd, 0.0, 1e8)
		p.el.tag = "gpio%d" % n
		_apply_pin(n)
	if sim.network and profile.wifi and net_dev == null:
		net_dev = sim.network.register_device("%s/%s" % [sim.graph.name, inst.id], "esp32-" + inst.id.to_lower())


func on_params_changed(pname: String) -> void:
	super(pname)


func _apply_pin(n: int) -> void:
	var p: Dictionary = pins[n]
	var el: CircuitElement = p.el
	if el == null:
		return
	var vio := _vio()
	_io_dirty = true
	if burnt.has(str(n)) or not powered:
		el.set_wave({})
		el.set_source(0.0, 1e8)
		return
	match p.mode:
		PM_OUTPUT:
			if p.duty >= 0.0 and p.duty > 0.0005 and p.duty < 0.9995:
				if el.r != float(profile.r_on):
					el.set_source(vio, profile.r_on)
				el.set_wave({"type": "pwm", "freq": p.freq, "duty": p.duty, "hi": vio, "lo": 0.0})
			else:
				el.set_wave({})
				var hi: bool = p.duty >= 0.9995 or (p.duty < 0.0 and p.level == 1)
				el.set_source(vio if hi else 0.0, profile.r_on)
		PM_PULLUP:
			el.set_wave({})
			el.set_source(vio, profile.pullup)
		PM_PULLDOWN:
			el.set_wave({})
			el.set_source(0.0, profile.pullup)
		_:
			el.set_wave({})
			el.set_source(0.0, 1e8)


func _vio() -> float:
	if profile.vio > 4.0:
		return clampf(sim.voltage(inst.key("5V")) - sim.voltage(inst.key("GND")), 0.0, 5.5) if powered else 5.0
	return 3.3


# --- program ----------------------------------------------------------------

## Compiles source text for this board. Returns the compiler result.
func compile(source: String, file := "sketch.ino", files := {}) -> Dictionary:
	if file.ends_with(".py"):
		if not profile.wifi:
			return {"ok": false, "program": null, "warnings": [], "errors": [{"file": file, "line": 1, "col": 1, "msg": "MicroPython runs on the ESP32 board only"}]}
		return PyCompiler.build(source, file)
	return CCompiler.build(source, profile, file, files)


## Compiles and flashes a program. The board restarts with the new program.
func upload(source: String, file := "sketch.ino", files := {}) -> Dictionary:
	if not inst.params.get("usb", true):
		return {"ok": false, "program": null, "warnings": [], "errors": [{"file": file, "line": 0, "col": 0, "msg": "%s is not connected to the computer (USB)" % inst.id}]}
	if inst.is_failed():
		return {"ok": false, "program": null, "warnings": [], "errors": [{"file": file, "line": 0, "col": 0, "msg": "%s does not respond: %s" % [inst.id, inst.health_msg]}]}
	var res := compile(source, file, files)
	if res.ok:
		inst.state["source"] = source
		inst.state["file"] = file
		inst.state["files"] = files.duplicate()
		program = res.program
		reset_board()
		program_changed.emit()
	return res


func after_load() -> void:
	if inst.state.get("source", "") != "":
		var res := compile(inst.state.source, inst.state.get("file", "sketch.ino"), inst.state.get("files", {}))
		if res.ok:
			program = res.program
		else:
			push_warning("%s: stored program no longer compiles: %s" % [inst.id, res.errors[0].msg])


## RESET button: pins return to inputs and the program starts again.
func reset_board() -> void:
	_reset_pins()
	serial_rx = ""
	serial_baud = 0
	notices.clear()
	_toggle_log.clear()
	_fault_reported = false
	if net_dev and sim and sim.network:
		sim.network.wifi_disconnect(net_dev)
	_target_us = 0.0
	_boot_abs = sim.time if sim else 0.0
	if program:
		if vm.prog != program:
			vm.load_program(program, self)
		else:
			vm.natives = VmNatives.new(vm, self)
			vm.load_program(program, self)
	for n: int in pins:
		_apply_pin(n)


func set_control(cname: String, _value: Variant) -> void:
	if cname == "reset" and _value:
		if sim:
			sim.event.emit(inst.id, "button")
		reset_board()


func now() -> float:
	return _boot_abs + vm.clock_us * 1e-6


func run_slice(dt: float) -> void:
	if not powered or program == null:
		return
	if vm.prog == null:
		reset_board()
	_target_us += dt * 1e6
	_in_slice = true
	_poll_interrupts()
	for n in _tones.keys():
		if vm.clock_us >= _tones[n]:
			_tones.erase(n)
			no_tone(n)
	vm.run_until(_target_us, MAX_OPS_PER_TICK)
	_in_slice = false
	if vm.state == McuVm.State.FAULT and not _fault_reported:
		_fault_reported = true
		if vm.prog.language == "python":
			_append_serial("Traceback (most recent call last):\n  File \"%s\", line %d\n%s\n" % [vm.prog.file, vm.fault_line, vm.fault])


func on_loop_end() -> void:
	pass


func on_tick(dt: float) -> void:
	var v5 := sim.voltage(inst.key(profile.rail5)) - sim.voltage(inst.key("GND"))
	var vcc := v5
	if profile.vio < 4.0:
		vcc = sim.voltage(inst.key("3V3")) - sim.voltage(inst.key("GND"))
	var on: bool = vcc >= profile.bod and not inst.is_failed()
	if on != powered:
		powered = on
		if net_dev:
			sim.network.set_device_power(net_dev, on)
		if on:
			_append_boot()
			reset_board()
		else:
			for n: int in pins:
				_apply_pin(n)
			serial_baud = 0
		power_changed.emit(on)
	var wifi_on: bool = net_dev != null and net_dev.is_online()
	if profile.wifi:
		_load.set_value(5.0 / (0.16 if wifi_on else 0.08))
	var issue := false
	if v5 > 6.0:
		issue = true
		inst.state["damage"] = float(inst.state.get("damage", 0.0)) + dt * (v5 - 5.5)
		warn("overvoltage", "%s: %s on the 5 V rail." % [inst.id, fmt(v5, "V")])
		if inst.state.damage > 1.0:
			fail("destroyed", "Board destroyed: more than 5.5 V was applied to the %s pin." % profile.rail5)
			return
	if _rail5.enabled and _rail5.cc_mode:
		issue = true
		warn("short" if v5 < 1.0 else "current_limit", "%s: the USB port limits at 500 mA, the 5 V rail sags to %s." % [inst.id, fmt(v5, "V")])
	if _reg3.cc_mode:
		issue = true
		warn("current_limit", "%s: the 3.3 V regulator is overloaded." % inst.id)
	for n: int in pins:
		var el: CircuitElement = pins[n].el
		if el == null or burnt.has(str(n)):
			continue
		var vpin := el.v
		if pins[n].mode == PM_OUTPUT and absf(el.i) > float(profile.i_max):
			issue = true
			_pin_damage(n, dt * (pow(absf(el.i) / float(profile.i_max), 2.0) - 1.0) * 0.12)
			warn("gpio_overcurrent", "%s pin %s carries %s, the limit is %s." % [inst.id, profile.pin_names[n], fmt(absf(el.i), "A"), fmt(profile.i_max, "A")])
		elif vpin > float(profile.vmax_pin) + 0.1:
			issue = true
			_pin_damage(n, dt * (vpin - float(profile.vmax_pin)) * (0.02 if vpin < 6.0 else 0.5))
			warn("gpio_overvoltage", "%s pin %s sees %s, but its limit is %s. Use a level shifter or voltage divider." % [inst.id, profile.pin_names[n], fmt(vpin, "V"), fmt(profile.vmax_pin, "V")])
		elif vpin < -0.6:
			issue = true
			_pin_damage(n, dt * 0.3)
			warn("gpio_negative", "%s pin %s is pulled to %s, below ground." % [inst.id, profile.pin_names[n], fmt(vpin, "V")])
	if vm.state == McuVm.State.FAULT:
		issue = true
		warn("runtime_error", "%s program stopped at line %d: %s" % [inst.id, vm.fault_line, vm.fault])
	if not issue:
		clear_warning()


func _pin_damage(n: int, amount: float) -> void:
	var d: Dictionary = inst.state.get_or_add("pin_damage", {})
	d[str(n)] = float(d.get(str(n), 0.0)) + amount
	if d[str(n)] >= 1.0:
		burnt[str(n)] = true
		inst.state["burnt"] = burnt
		_apply_pin(n)
		sim.component_failed.emit(inst.id, "GPIO %s of %s has been destroyed." % [profile.pin_names[n], inst.id])


# --- GPIO API used by the runtime -------------------------------------------

func _valid(n: int, fname: String) -> bool:
	if pins.has(n):
		return true
	vm.raise("%s: pin %d does not exist on %s" % [fname, n, profile.name])
	return false


func can_output(n: int) -> bool:
	return pins.has(n) and not n in profile.input_only


## Let the circuit catch up with board time before a pin changes.
func _sync() -> void:
	if sim and _in_slice:
		sim.advance(minf(now(), sim.time))


func pin_mode(n: int, mode: int) -> void:
	if not _valid(n, "pinMode()"):
		return
	if n in profile.input_only and mode != PM_INPUT:
		notice("GPIO %d is input-only and has no pull resistors" % n)
		return
	if pins[n].mode == mode and pins[n].duty < 0.0:
		return
	_sync()
	pins[n].mode = mode
	pins[n].duty = -1.0
	_apply_pin(n)


func digital_write(n: int, level: int) -> void:
	if not _valid(n, "digitalWrite()"):
		return
	var p: Dictionary = pins[n]
	if n in profile.input_only:
		notice("GPIO %d is input-only, digitalWrite() has no effect" % n)
		return
	if p.level == level and p.duty < 0.0:
		return
	_sync()
	_toggle_log[n] = _toggle_log.get(n, 0) + 1
	p.level = level
	p.duty = -1.0
	if p.mode == PM_OUTPUT:
		_apply_pin(n)
		if p.el:
			sim.notify_edge(pin_key(n), level == 1, now())
	elif p.mode == PM_INPUT and profile.vio > 4.0 and level == 1:
		notice("Pin %d is written but its mode is INPUT; add pinMode(%d, OUTPUT)" % [n, n])


func output_level(n: int) -> bool:
	return pins.has(n) and pins[n].mode == PM_OUTPUT and (pins[n].level == 1 or pins[n].duty > 0.0)


func toggles(n: int) -> int:
	return _toggle_log.get(n, 0)


func pin_voltage(n: int) -> float:
	if not pins.has(n) or pins[n].node < 0:
		return 0.0
	if _io_dirty:
		_io_dirty = false
		sim.ensure_solved()
	var v := sim.solver.voltages
	return v[pins[n].node] - sim.voltage(inst.key("GND")) if pins[n].node < v.size() else 0.0


## An undriven CMOS input is modelled as an antenna for 50 Hz mains hum.
func is_floating(n: int) -> bool:
	var p: Dictionary = pins[n]
	if p.mode != PM_INPUT:
		return false
	if p.el == null:
		return true
	if not _touch.has(n):
		var list := []
		for e in sim.builder.elements:
			if e != p.el and (e.a == p.node or e.b == p.node or e.c == p.node):
				list.append(e)
		_touch[n] = list
	for e: CircuitElement in _touch[n]:
		if not e.enabled:
			continue
		if e.kind == CircuitElement.Kind.RESISTOR and e.value > 2e7:
			continue
		if e.kind == CircuitElement.Kind.VSOURCE_R and e.r > 2e7:
			continue
		return false
	return true


func _hum() -> float:
	return 0.5 + 0.5 * sin(TAU * 50.0 * now())


func digital_read(n: int) -> int:
	if not _valid(n, "digitalRead()"):
		return 0
	var p: Dictionary = pins[n]
	if p.el == null:
		match p.mode:
			PM_PULLUP: return 1
			PM_PULLDOWN: return 0
			PM_OUTPUT: return p.level
	if is_floating(n):
		notice("Pin %d is a floating input: it has no pull-up, pull-down or driver" % n)
		return 1 if _hum() > 0.5 else 0
	var v := pin_voltage(n)
	var vio: float = profile.vio
	if v > vio * 0.6:
		p["read"] = 1
	elif v < vio * 0.3:
		p["read"] = 0
	return p.get("read", 0)


func analog_read(n: int) -> int:
	if profile.id != "esp32" and n < 16 and not profile.adc.has(n) and n < profile.adc.size():
		n = n + int(profile.digital)       # analogRead(0) means A0
	if not profile.adc.has(n):
		vm.raise("analogRead(): pin %d has no analog input on %s" % [n, profile.name])
		return 0
	if n in profile.adc2 and net_dev and net_dev.state != NetworkSim.Link.OFF:
		notice("GPIO %d belongs to ADC2, which cannot be used while Wi-Fi is active" % n)
		return 0
	var vref: float = profile.vio if profile.vio < 4.0 else maxf(_vio(), 0.1)
	var v := vref * 0.4 * _hum() if is_floating(n) else pin_voltage(n)
	return clampi(int(v / vref * profile.adc_max + 0.5), 0, profile.adc_max)


func analog_write(n: int, value: int) -> void:
	if not _valid(n, "analogWrite()"):
		return
	if not n in profile.pwm:
		notice("Pin %d has no PWM; analogWrite() only switches it fully on or off" % n)
		pin_mode(n, PM_OUTPUT)
		digital_write(n, 1 if value > 127 else 0)
		return
	var f: float = profile.pwm_freq
	if profile.id == "uno" and n in [5, 6]:
		f = 980.0
	pwm_write(n, clampf(value / 255.0, 0.0, 1.0), f)


func pwm_write(n: int, duty: float, freq: float) -> void:
	if not _valid(n, "PWM"):
		return
	if not can_output(n):
		notice("GPIO %d is input-only and cannot output PWM" % n)
		return
	var p: Dictionary = pins[n]
	if p.mode == PM_OUTPUT and p.duty == duty and p.freq == freq:
		return
	_sync()
	p.mode = PM_OUTPUT
	p.duty = duty
	p.freq = freq
	p.level = 1 if duty > 0.5 else 0
	_apply_pin(n)


func dac_write(n: int, value: int) -> void:
	if not n in profile.dac:
		vm.raise("dacWrite(): only GPIO 25 and 26 have a DAC")
		return
	_sync()
	pins[n].mode = PM_OUTPUT
	pins[n].duty = -1.0
	if pins[n].el:
		pins[n].el.set_wave({})
		pins[n].el.set_source(clampf(value / 255.0, 0.0, 1.0) * 3.3, 100.0)
		_io_dirty = true


func tone(n: int, freq: float, ms: float) -> void:
	if freq < 31.0:
		no_tone(n)
		return
	pwm_write(n, 0.5, freq)
	if ms > 0.0:
		_tones[n] = vm.clock_us + ms * 1000.0
	else:
		_tones.erase(n)


func no_tone(n: int) -> void:
	_tones.erase(n)
	if pins.has(n) and pins[n].duty >= 0.0:
		_sync()
		pins[n].duty = -1.0
		pins[n].level = 0
		_apply_pin(n)


func pulse_in(n: int, level: int, timeout_us: float) -> int:
	if not _valid(n, "pulseIn()"):
		return 0
	if pins[n].el and level == 1:
		var dev := device_on_pin(n, "ECHO", ["hcsr04"])
		if dev:
			var us: float = (dev.model as SensorModels.BusSensorModel).echo_us(now())
			if us > 0.0 and us < timeout_us:
				vm.sleep_us(us + 450.0)
				return int(us)
		var w := sim.wave_on_net(pin_key(n))
		if not w.is_empty() and w.type == "pwm":
			var t := (float(w.duty) if level == 1 else 1.0 - float(w.duty)) / float(w.freq) * 1e6
			if t < timeout_us:
				vm.sleep_us(t)
				return int(t)
	vm.sleep_us(timeout_us)
	return 0


func attach_interrupt(n: int, fn: Variant, mode: int) -> void:
	if _valid(n, "attachInterrupt()"):
		if profile.id == "uno" and not n in [2, 3]:
			notice("Pin %d cannot trigger external interrupts on the Uno (use 2 or 3)" % n)
			return
		interrupts[n] = {"fn": fn, "mode": mode, "last": digital_read(n)}


func _poll_interrupts() -> void:
	for n: int in interrupts:
		var it: Dictionary = interrupts[n]
		var lv := digital_read(n)
		if lv != it.last:
			var up: bool = lv > it.last
			it.last = lv
			if it.mode == 1 or (it.mode == 3 and up) or (it.mode == 2 and not up):
				vm.queue_callback(it.fn, [])


# --- peripherals ------------------------------------------------------------

## Finds a powered module of one of the given kinds whose terminal shares the
## net of a GPIO pin. Reports the reason through notice() when it fails.
func device_on_pin(n: int, module_pin: String, kinds: Array) -> ComponentInstance:
	if not pins.has(n):
		return null
	if pins[n].el:
		for t in sim.graph.terminals_on_net(pin_key(n)):
			var c := sim.graph.get_component(CircuitGraph.key_component(t))
			if CircuitGraph.key_pin(t) == module_pin and c.def.extra.get("kind", "") in kinds:
				if not c.model.powered:
					notice("%s on pin %d has no valid supply voltage" % [c.id, n])
					return null
				return c
	notice("No %s answers on pin %d. Check the %s wire" % ["/".join(kinds).to_upper(), n, module_pin])
	return null


func pin_on_device(n: int, dev: ComponentInstance, module_pin: String) -> bool:
	return pins.has(n) and pins[n].el != null and sim.graph.same_net(pin_key(n), dev.key(module_pin))


func i2c_device(addr: int, kind: String) -> ComponentInstance:
	var sda: int = profile.i2c[0]
	var scl: int = profile.i2c[1]
	if pins[sda].el:
		for t in sim.graph.terminals_on_net(pin_key(sda)):
			var c := sim.graph.get_component(CircuitGraph.key_component(t))
			if CircuitGraph.key_pin(t) != "SDA" or c.def.extra.get("bus", "") != "i2c" or c.def.extra.get("kind", "") != kind:
				continue
			if int(c.params.get("address", c.def.extra.get("addr", 0))) != addr:
				notice("I2C: nothing at address 0x%02X, but %s uses 0x%02X" % [addr, c.id, int(c.params.get("address", 0))])
				continue
			if not pin_on_device(scl, c, "SCL"):
				notice("I2C: SCL of %s is not connected to pin %s" % [c.id, profile.pin_names[scl]])
				return null
			if not c.model.powered:
				notice("I2C: %s has no valid supply voltage" % c.id)
				return null
			return c
	notice("I2C: no device answers at 0x%02X (SDA = %s, SCL = %s)" % [addr, profile.pin_names[sda], profile.pin_names[scl]])
	return null


func notice(msg: String) -> void:
	if not notices.has(msg):
		notices.append(msg)
		if notices.size() > 20:
			notices.pop_front()


# --- serial -----------------------------------------------------------------

func serial_begin(baud: int) -> void:
	serial_baud = baud


func _append_boot() -> void:
	if profile.wifi:
		_append_serial("ets Jul 29 2019 12:21:46\nrst:0x1 (POWERON_RESET),boot:0x13 (SPI_FAST_FLASH_BOOT)\n")


func serial_write(s: String) -> void:
	if serial_baud == 0 and vm.prog and vm.prog.language == "arduino":
		notice("Serial output was discarded: Serial.begin() has not been called")
		return
	_append_serial(s)


func _append_serial(s: String) -> void:
	serial_text += s
	if serial_text.length() > 32768:
		serial_text = serial_text.substr(serial_text.length() - 24576)
	serial_output.emit(s)


func serial_send(text: String) -> void:
	serial_rx = (serial_rx + text).right(256)


func readouts() -> Array:
	var st := "no program"
	if not powered:
		st = "no power"
	elif program:
		match vm.state:
			McuVm.State.FAULT: st = "stopped: " + vm.fault
			McuVm.State.HALTED: st = "program finished"
			_: st = "running"
	var out := [["Supply", fmt(sim.voltage(inst.key(profile.rail5)) if sim else 0.0, "V")], ["Program", st]]
	if net_dev:
		out.append(["Wi-Fi", net_dev.ip if net_dev.is_online() else "not connected"])
	return out


func visual() -> Dictionary:
	var led: Dictionary = pins.get(profile.led, {})
	var b := 0.0
	if powered and led.get("mode", 0) == PM_OUTPUT:
		b = led.duty if led.duty >= 0.0 else float(led.level)
	return {"power": powered, "led": b, "run": powered and vm.state in [McuVm.State.RUNNING, McuVm.State.SLEEPING], "wifi": net_dev != null and net_dev.is_online()}
