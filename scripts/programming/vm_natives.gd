class_name VmNatives
extends RefCounted
## Arduino core functions. Every method takes the evaluated argument list.
## I/O calls reset the endless-loop detector through [method _io].

var vm: McuVm
var host: McuModel
var _rng := RandomNumberGenerator.new()


func _init(v: McuVm, h: McuModel) -> void:
	vm = v
	host = h
	_rng.seed = 42


func _io(cost_us := 4.0) -> void:
	vm.ops_idle = 0
	vm.clock_us += cost_us


# --- digital / analog -------------------------------------------------------

func n_pinMode(a: Array) -> Variant:
	_io()
	host.pin_mode(int(a[0]), int(a[1]))
	return 0


func n_digitalWrite(a: Array) -> Variant:
	_io()
	host.digital_write(int(a[0]), 1 if a[1] else 0)
	return 0


func n_digitalRead(a: Array) -> Variant:
	_io()
	return host.digital_read(int(a[0]))


func n_analogRead(a: Array) -> Variant:
	_io(100.0)
	return host.analog_read(int(a[0]))


func n_analogWrite(a: Array) -> Variant:
	_io(6.0)
	host.analog_write(int(a[0]), int(a[1]))
	return 0


func n_analogReference(_a: Array) -> Variant:
	return 0


func n_dacWrite(a: Array) -> Variant:
	_io()
	host.dac_write(int(a[0]), int(a[1]))
	return 0


func n_ledcSetup(a: Array) -> Variant:
	host.ledc_channels[int(a[0])] = {"freq": float(a[1]), "bits": int(a[2]), "pin": -1}
	return float(a[1])


func n_ledcAttachPin(a: Array) -> Variant:
	if not host.ledc_channels.has(int(a[1])):
		vm.raise("ledcAttachPin(): channel %d has not been set up with ledcSetup()" % a[1])
		return 0
	host.ledc_channels[int(a[1])]["pin"] = int(a[0])
	return 0


func n_ledcAttach(a: Array) -> Variant:
	host.ledc_channels["p%d" % a[0]] = {"freq": float(a[1]), "bits": int(a[2]), "pin": int(a[0])}
	return 1


func n_ledcWrite(a: Array) -> Variant:
	_io()
	var ch: Dictionary = host.ledc_channels.get(int(a[0]), host.ledc_channels.get("p%d" % a[0], {}))
	if ch.is_empty() or ch.pin < 0:
		vm.raise("ledcWrite(): %d is not an attached channel or pin" % a[0])
		return 0
	host.pwm_write(ch.pin, float(a[1]) / float((1 << int(ch.bits)) - 1), ch.freq)
	return 0


func n_tone(a: Array) -> Variant:
	_io()
	host.tone(int(a[0]), float(a[1]), float(a[2]) if a.size() > 2 else 0.0)
	return 0


func n_noTone(a: Array) -> Variant:
	_io()
	host.no_tone(int(a[0]))
	return 0


func n_pulseIn(a: Array) -> Variant:
	vm.ops_idle = 0
	return host.pulse_in(int(a[0]), int(a[1]), float(a[2]) if a.size() > 2 else 1e6)


func n_digitalPinToInterrupt(a: Array) -> Variant:
	return int(a[0])


func n_attachInterrupt(a: Array) -> Variant:
	host.attach_interrupt(int(a[0]), a[1], int(a[2]))
	return 0


func n_detachInterrupt(a: Array) -> Variant:
	host.interrupts.erase(int(a[0]))
	return 0


func n_interrupts(_a: Array) -> Variant:
	return 0


func n_noInterrupts(_a: Array) -> Variant:
	return 0


# --- time -------------------------------------------------------------------

func n_delay(a: Array) -> Variant:
	vm.sleep_us(maxf(float(a[0]), 0.0) * 1000.0)
	return 0


func n_delayMicroseconds(a: Array) -> Variant:
	vm.sleep_us(maxf(float(a[0]), 0.0))
	return 0


func n_yield(_a: Array) -> Variant:
	vm.sleep_us(50.0)
	return 0


func n_millis(_a: Array) -> Variant:
	vm.ops_idle = 0
	return int(vm.clock_us / 1000.0) & 0xFFFFFFFF


func n_micros(_a: Array) -> Variant:
	vm.ops_idle = 0
	return int(vm.clock_us) & 0xFFFFFFFF


# --- math -------------------------------------------------------------------

## Arduino random() is a deterministic generator until randomSeed() is called.
func n_random(a: Array) -> Variant:
	var lo := 0 if a.size() == 1 else int(a[0])
	var hi := int(a[-1])
	return lo if hi <= lo else _rng.randi_range(lo, hi - 1)


func n_randomSeed(a: Array) -> Variant:
	_rng.seed = int(a[0])
	return 0


func n_map(a: Array) -> Variant:
	var d := int(a[2]) - int(a[1])
	if d == 0:
		vm.raise("map(): the input range is empty")
		return 0
	return (int(a[0]) - int(a[1])) * (int(a[4]) - int(a[3])) / d + int(a[3])


func n_min(a: Array) -> Variant:
	return a[0] if a[0] < a[1] else a[1]


func n_max(a: Array) -> Variant:
	return a[0] if a[0] > a[1] else a[1]


func n_abs(a: Array) -> Variant:
	return -a[0] if a[0] < 0 else a[0]


func n_constrain(a: Array) -> Variant:
	return a[1] if a[0] < a[1] else (a[2] if a[0] > a[2] else a[0])


func n_sqrt(a: Array) -> Variant: return sqrt(a[0]) if a[0] >= 0.0 else NAN
func n_pow(a: Array) -> Variant: return pow(a[0], a[1])
func n_sin(a: Array) -> Variant: return sin(a[0])
func n_cos(a: Array) -> Variant: return cos(a[0])
func n_tan(a: Array) -> Variant: return tan(a[0])
func n_atan2(a: Array) -> Variant: return atan2(a[0], a[1])
func n_log(a: Array) -> Variant: return log(a[0]) if a[0] > 0.0 else NAN
func n_log10(a: Array) -> Variant: return log(a[0]) / log(10.0) if a[0] > 0.0 else NAN
func n_exp(a: Array) -> Variant: return exp(a[0])
func n_floor(a: Array) -> Variant: return floorf(a[0])
func n_ceil(a: Array) -> Variant: return ceilf(a[0])
func n_round(a: Array) -> Variant: return roundi(a[0])
func n_fabs(a: Array) -> Variant: return absf(a[0])
func n_isnan(a: Array) -> Variant: return 1 if is_nan(a[0]) else 0
func n_bitRead(a: Array) -> Variant: return (int(a[0]) >> int(a[1])) & 1
func n_bit(a: Array) -> Variant: return 1 << int(a[0])
func n_highByte(a: Array) -> Variant: return (int(a[0]) >> 8) & 0xFF
func n_lowByte(a: Array) -> Variant: return int(a[0]) & 0xFF
func n_isDigit(a: Array) -> Variant: return 1 if int(a[0]) >= 48 and int(a[0]) <= 57 else 0


# --- text -------------------------------------------------------------------

func n_F(a: Array) -> Variant:
	return a[0]


func n_strcmp(a: Array) -> Variant:
	return 0 if str(a[0]) == str(a[1]) else (-1 if str(a[0]) < str(a[1]) else 1)


func n_strlen(a: Array) -> Variant:
	return str(a[0]).length()


func n_atoi(a: Array) -> Variant:
	return leading_number(str(a[0]), false)


func n_atof(a: Array) -> Variant:
	return leading_number(str(a[0]), true)


func n_dtostrf(a: Array) -> Variant:
	var s := McuVm.to_text(float(a[0]), CT.F32, int(a[2])).lpad(int(a[1]))
	_fill(a[3], s)
	return s


func n_sprintf(a: Array) -> Variant:
	var s := format(a[1], a.slice(2))
	if s.length() >= a[0].size():
		vm.raise("sprintf(): %d characters do not fit into a buffer of %d" % [s.length() + 1, a[0].size()])
		return 0
	_fill(a[0], s)
	return s.length()


func n_snprintf(a: Array) -> Variant:
	var s := format(a[2], a.slice(3))
	_fill(a[0], s.substr(0, mini(int(a[1]), a[0].size()) - 1))
	return s.length()


func _fill(buf: Array, s: String) -> void:
	for k in buf.size():
		buf[k] = s.unicode_at(k) if k < s.length() else 0


static func leading_number(s: String, as_float: bool) -> Variant:
	s = s.strip_edges()
	var e := 0
	while e < s.length() and (s[e].is_valid_int() or (e == 0 and s[e] in ["-", "+"]) or (as_float and s[e] == ".")):
		e += 1
	var t := s.substr(0, e)
	return t.to_float() if as_float else t.to_int()


## printf subset: %d %i %u %ld %lu %x %X %c %s %f with width, zero pad, precision.
func format(f: String, args: Array) -> String:
	var out := ""
	var i := 0
	var k := 0
	while i < f.length():
		if f[i] != "%":
			out += f[i]
			i += 1
			continue
		i += 1
		if i < f.length() and f[i] == "%":
			out += "%"
			i += 1
			continue
		var left := false
		var zero := false
		while i < f.length() and f[i] in ["-", "0", "+", " "]:
			left = left or f[i] == "-"
			zero = zero or f[i] == "0"
			i += 1
		var w := ""
		while i < f.length() and f[i].is_valid_int():
			w += f[i]
			i += 1
		var pr := -1
		if i < f.length() and f[i] == ".":
			i += 1
			var ps := ""
			while i < f.length() and f[i].is_valid_int():
				ps += f[i]
				i += 1
			pr = int(ps)
		while i < f.length() and f[i] == "l":
			i += 1
		if i >= f.length():
			break
		var t := f[i]
		i += 1
		if k >= args.size():
			vm.raise("printf: missing value for %%%s" % t)
			return out
		var v: Variant = args[k]
		k += 1
		var s := ""
		match t:
			"d", "i", "u": s = str(int(v)) if not v is String else str(v.unicode_at(0))
			"x": s = String.num_int64(int(v), 16)
			"X": s = String.num_int64(int(v), 16, true)
			"c": s = v if v is String else char(int(v))
			"s": s = str(v)
			"f": s = McuVm.to_text(float(v), CT.F32, pr if pr >= 0 else 6)
			_:
				vm.raise("printf: format %%%s is not supported" % t)
				return out
		var width := int(w)
		if left:
			s = s.rpad(width)
		elif zero and not s.begins_with("-"):
			s = s.lpad(width, "0")
		else:
			s = s.lpad(width)
		out += s
	return out


func string_method(s: String, m: String, a: Array) -> Variant:
	match m:
		"length": return s.length()
		"charAt": return s.unicode_at(a[0]) if a[0] >= 0 and a[0] < s.length() else 0
		"substring":
			var from := clampi(a[0], 0, s.length())
			var to := clampi(a[1], 0, s.length()) if a.size() > 1 else s.length()
			return s.substr(mini(from, to), absi(to - from))
		"indexOf": return s.find(str(a[0]), int(a[1]) if a.size() > 1 else 0)
		"lastIndexOf": return s.rfind(str(a[0]))
		"toInt": return leading_number(s, false)
		"toFloat": return leading_number(s, true)
		"equals": return 1 if s == str(a[0]) else 0
		"equalsIgnoreCase": return 1 if s.to_lower() == str(a[0]).to_lower() else 0
		"startsWith": return 1 if s.begins_with(str(a[0])) else 0
		"endsWith": return 1 if s.ends_with(str(a[0])) else 0
		"c_str", "toString": return s
		"trim": return s.strip_edges()
		"toLowerCase": return s.to_lower()
		"toUpperCase": return s.to_upper()
		"replace": return s.replace(str(a[0]), str(a[1]))
		"remove": return s.substr(0, a[0]) + (s.substr(a[0] + a[1]) if a.size() > 1 else "")
		"concat": return s + str(a[0])
	vm.raise("String has no function '%s'" % m)
	return 0


# --- MicroPython builtins ---------------------------------------------------

func n_py_print(a: Array) -> Variant:
	_io(20.0)
	var parts := PackedStringArray()
	for v in a:
		parts.append(PyOps.text(v))
	host.serial_write(" ".join(parts) + "\n")
	return null


func n_py_print_kw(a: Array) -> Variant:
	_io(20.0)
	var kw: Dictionary = (a.pop_back() as PyKw).map
	var parts := PackedStringArray()
	for v in a:
		parts.append(PyOps.text(v))
	host.serial_write(PyOps.text(kw.get("sep", " ")).join(parts) + PyOps.text(kw.get("end", "\n")))
	return null


func n_py_sleep(a: Array) -> Variant:
	vm.sleep_us(maxf(float(a[0]), 0.0) * 1e6)
	return null


func n_py_sleep_ms(a: Array) -> Variant:
	vm.sleep_us(maxf(float(a[0]), 0.0) * 1e3)
	return null


func n_py_sleep_us(a: Array) -> Variant:
	vm.sleep_us(maxf(float(a[0]), 0.0))
	return null


func n_py_ticks_ms(_a: Array) -> Variant:
	vm.ops_idle = 0
	return int(vm.clock_us / 1000.0)


func n_py_ticks_us(_a: Array) -> Variant:
	vm.ops_idle = 0
	return int(vm.clock_us)


func n_py_ticks_diff(a: Array) -> Variant:
	return int(a[0]) - int(a[1])


func n_py_time(_a: Array) -> Variant:
	vm.ops_idle = 0
	return vm.clock_us / 1e6


func n_py_len(a: Array) -> Variant:
	if a[0] is String:
		return a[0].length()
	if a[0] is Array or a[0] is Dictionary:
		return a[0].size()
	vm.raise("TypeError: object of type '%s' has no len()" % PyOps.type_name(a[0]))
	return 0


func n_py_str(a: Array) -> Variant:
	return PyOps.text(a[0]) if not a.is_empty() else ""


func n_py_int(a: Array) -> Variant:
	if a[0] is String:
		var s: String = a[0].strip_edges()
		if a.size() > 1 and int(a[1]) == 16:
			return s.hex_to_int()
		if not s.is_valid_int():
			vm.raise("ValueError: invalid literal for int(): '%s'" % s)
			return 0
		return s.to_int()
	if a[0] is float or a[0] is int or a[0] is bool:
		return int(a[0])
	vm.raise("TypeError: int() cannot convert '%s'" % PyOps.type_name(a[0]))
	return 0


func n_py_float(a: Array) -> Variant:
	if a[0] is String:
		if not a[0].strip_edges().is_valid_float():
			vm.raise("ValueError: could not convert string to float: '%s'" % a[0])
			return 0.0
		return a[0].to_float()
	if a[0] is float or a[0] is int or a[0] is bool:
		return float(a[0])
	vm.raise("TypeError: float() cannot convert '%s'" % PyOps.type_name(a[0]))
	return 0.0


func n_py_bool(a: Array) -> Variant:
	return true if PyOps.truthy(a[0]) else false


func n_py_abs(a: Array) -> Variant:
	return absf(a[0]) if a[0] is float else absi(int(a[0]))


func n_py_round(a: Array) -> Variant:
	if a.size() > 1:
		return snappedf(float(a[0]), pow(10.0, -int(a[1])))
	return roundi(float(a[0]))


func n_py_min(a: Array) -> Variant:
	return (a[0] as Array).min() if a.size() == 1 and a[0] is Array else a.min()


func n_py_max(a: Array) -> Variant:
	return (a[0] as Array).max() if a.size() == 1 and a[0] is Array else a.max()


func n_py_sum(a: Array) -> Variant:
	var t: Variant = 0
	for v in a[0]:
		t += v
	return t


func n_py_range(a: Array) -> Variant:
	var r: Array
	match a.size():
		1: r = range(int(a[0]))
		2: r = range(int(a[0]), int(a[1]))
		_:
			if int(a[2]) == 0:
				vm.raise("ValueError: range() step must not be zero")
				return []
			r = range(int(a[0]), int(a[1]), int(a[2]))
	if r.size() > 100000:
		vm.raise("MemoryError: range() is too large for this board")
		return []
	return r


func n_py_list(a: Array) -> Variant:
	return Array(a[0]).duplicate() if not a.is_empty() else []


func n_py_type(a: Array) -> Variant:
	return "<class '%s'>" % PyOps.type_name(a[0])


func n_py_randint(a: Array) -> Variant:
	return _rng.randi_range(int(a[0]), int(a[1]))


func n_py_chr(a: Array) -> Variant:
	return char(int(a[0]))


func n_py_ord(a: Array) -> Variant:
	return str(a[0]).unicode_at(0)


func n_py_sqrt(a: Array) -> Variant:
	return sqrt(float(a[0]))
