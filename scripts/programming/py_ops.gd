class_name PyOps
extends RefCounted
## Dynamic operations of the MicroPython-inspired runtime. Type errors raise
## Python-style exceptions inside the VM instead of reaching the host engine.

const O := VmProgram.Op


static func type_name(v: Variant) -> String:
	if v == null: return "NoneType"
	if v is bool: return "bool"
	if v is int: return "int"
	if v is float: return "float"
	if v is String: return "str"
	if v is Array: return "list"
	if v is Dictionary: return "dict"
	if v is LibObject: return v.type_label()
	if v is FnRef: return "function"
	return "object"


static func truthy(v: Variant) -> bool:
	if v is Array or v is Dictionary:
		return not v.is_empty()
	return true if v else false


static func text(v: Variant, quoted := false) -> String:
	if v == null: return "None"
	if v is bool: return "True" if v else "False"
	if v is String: return "'%s'" % v if quoted else v
	if v is float:
		if is_nan(v): return "nan"
		if v == floorf(v) and absf(v) < 1e15: return "%d.0" % int(v)
		return String.num(v, 6)
	if v is Array:
		var p := PackedStringArray()
		for e in v:
			p.append(text(e, true))
		return "[" + ", ".join(p) + "]"
	if v is Dictionary:
		var p := PackedStringArray()
		for k in v:
			p.append(text(k, true) + ": " + text(v[k], true))
		return "{" + ", ".join(p) + "}"
	if v is LibObject: return "<%s>" % v.type_label()
	return str(v)


static func _is_num(v: Variant) -> bool:
	return v is int or v is float or v is bool


static func binary(vm: McuVm, op: int, l: Variant, r: Variant) -> Variant:
	if _is_num(l) and _is_num(r):
		if l is bool: l = int(l)
		if r is bool: r = int(r)
		match op:
			O.ADD: return l + r
			O.SUB: return l - r
			O.MUL: return l * r
			O.DIVF:
				if float(r) == 0.0:
					vm.raise("ZeroDivisionError: divide by zero")
					return 0
				return float(l) / float(r)
			O.DIVI:
				if float(r) == 0.0:
					vm.raise("ZeroDivisionError: divide by zero")
					return 0
				var q := floorf(float(l) / float(r))
				return q if l is float or r is float else int(q)
			O.MODI:
				if float(r) == 0.0:
					vm.raise("ZeroDivisionError: modulo by zero")
					return 0
				return posmod(l, r) if l is int and r is int else fposmod(float(l), float(r))
			O.SHL: return int(l) << clampi(int(r), 0, 62)
			O.SHR: return int(l) >> clampi(int(r), 0, 62)
			O.BAND: return int(l) & int(r)
			O.BOR: return int(l) | int(r)
			O.BXOR: return int(l) ^ int(r)
			O.INCL: return pow(l, r) if l is float or r is float or r < 0 else int(pow(l, r))
	elif l is String and r is String and op == O.ADD:
		return l + r
	elif l is String and r is int and op == O.MUL:
		return l.repeat(clampi(r, 0, 1000))
	elif l is Array and r is Array and op == O.ADD:
		return l + r
	elif l is Array and r is int and op == O.MUL:
		var out := []
		for k in clampi(r, 0, 10000):
			out.append_array(l)
		return out
	elif l is String and op == O.MODI:
		return vm.natives.format(l, r if r is Array else [r])
	vm.raise("TypeError: unsupported types for operator: '%s', '%s'" % [type_name(l), type_name(r)])
	return 0


static func compare(vm: McuVm, op: int, l: Variant, r: Variant) -> Variant:
	if op == O.EQ or op == O.NE:
		var same := false
		if _is_num(l) and _is_num(r):
			same = float(l) == float(r)
		elif typeof(l) == typeof(r):
			same = l == r
		return same if op == O.EQ else not same
	if (_is_num(l) and _is_num(r)) or (l is String and r is String):
		if l is bool: l = int(l)
		if r is bool: r = int(r)
		match op:
			O.LT: return l < r
			O.GT: return l > r
			O.LE: return l <= r
			O.GE: return l >= r
	vm.raise("TypeError: cannot compare '%s' and '%s'" % [type_name(l), type_name(r)])
	return false


## Executes one dynamic instruction. Returns false to leave the VM burst.
static func execute(vm: McuVm, op: int, x: int, y: int) -> bool:
	var st := vm.stack
	match op:
		O.DBIN:
			var r = st.pop_back()
			var l = st.pop_back()
			var res = binary(vm, x, l, r)
			_push_result(vm, st, res)
		O.DCMP:
			var r = st.pop_back()
			var l = st.pop_back()
			_push_result(vm, st, compare(vm, x, l, r))
		O.DUN:
			var v = st.pop_back()
			match x:
				O.NOT:
					st.append(not truthy(v))
				O.NEG:
					if not _is_num(v):
						vm.raise("TypeError: bad operand type for unary -: '%s'" % type_name(v))
						return true
					st.append(-int(v) if v is bool else -v)
				O.BNOT:
					st.append(~int(v))
		O.DIN:
			var c = st.pop_back()
			var v = st.pop_back()
			var found := false
			if c is String:
				found = v is String and c.contains(v)
			elif c is Array or c is Dictionary:
				found = c.has(v)
			else:
				vm.raise("TypeError: argument of type '%s' is not iterable" % type_name(c))
				return true
			st.append(found if x == 0 else not found)
		O.MKLIST:
			var n := x
			var arr := st.slice(st.size() - n) if n > 0 else []
			st.resize(st.size() - n)
			st.append(arr)
		O.DMAP:
			var d := {}
			var base := st.size() - x * 2
			for k in x:
				d[st[base + k * 2]] = st[base + k * 2 + 1]
			st.resize(base)
			if y == 1:
				var kw := PyKw.new()
				kw.map = d
				st.append(kw)
			else:
				st.append(d)
		O.DINDEX:
			if y == 1:
				var to = st.pop_back()
				var from = st.pop_back()
				var c = st.pop_back()
				if not (c is String or c is Array):
					vm.raise("TypeError: '%s' cannot be sliced" % type_name(c))
					return true
				var n: int = c.length() if c is String else c.size()
				var a := 0 if from == null else (int(from) if from >= 0 else n + int(from))
				var b := n if to == null else (int(to) if to >= 0 else n + int(to))
				a = clampi(a, 0, n)
				b = clampi(b, a, n)
				st.append(c.substr(a, b - a) if c is String else c.slice(a, b))
				return true
			var idx = st.pop_back()
			var c = st.pop_back()
			if c is Dictionary:
				if not c.has(idx):
					vm.raise("KeyError: %s" % text(idx, true))
					return true
				st.append(c[idx])
			elif c is Array or c is String:
				if not idx is int:
					vm.raise("TypeError: indices must be integers, not '%s'" % type_name(idx))
					return true
				var n: int = c.length() if c is String else c.size()
				var k: int = idx if idx >= 0 else n + idx
				if k < 0 or k >= n:
					vm.raise("IndexError: index out of range")
					return true
				st.append(c[k])
			else:
				vm.raise("TypeError: '%s' object is not subscriptable" % type_name(c))
		O.DSETINDEX:
			var v = st.pop_back()
			var idx = st.pop_back()
			var c = st.pop_back()
			if c is Dictionary:
				c[idx] = v
			elif c is Array:
				var k: int = int(idx) if int(idx) >= 0 else c.size() + int(idx)
				if k < 0 or k >= c.size():
					vm.raise("IndexError: assignment index out of range")
					return true
				c[k] = v
			else:
				vm.raise("TypeError: '%s' does not support item assignment" % type_name(c))
		O.DATTR:
			var ob = st.pop_back()
			vm.raise("AttributeError: '%s' object has no attribute '%s'" % [type_name(ob), vm.prog.consts[x]])
		O.DITER:
			var c = st.pop_back()
			if c is Dictionary:
				c = c.keys()
			elif c is String:
				var chars := []
				for ch in c:
					chars.append(ch)
				c = chars
			if not c is Array:
				vm.raise("TypeError: '%s' object is not iterable" % type_name(c))
				return true
			st.append(c)
			st.append(0)
		O.DNEXT:
			var k: int = st[-1]
			var c: Array = st[-2]
			if k >= c.size():
				st.pop_back()
				st.pop_back()
				vm.pc = x
			else:
				st[-1] = k + 1
				st.append(c[k])
		O.JZP:
			# short-circuit 'and': keep the value and jump when it is false
			if not truthy(st[-1]):
				vm.pc = x
			else:
				st.pop_back()
		O.JNZP:
			if truthy(st[-1]):
				vm.pc = x
			else:
				st.pop_back()
		O.DCALL:
			var args := st.slice(st.size() - x) if x > 0 else []
			st.resize(st.size() - x)
			var f = st.pop_back()
			if not f is FnRef:
				vm.raise("TypeError: '%s' object is not callable" % type_name(f))
				return true
			var fn: Dictionary = vm.prog.functions[f.idx]
			if args.size() < int(fn.required) or args.size() > fn.params.size():
				vm.raise("TypeError: %s() takes %d positional arguments but %d were given" % [fn.name, fn.params.size(), args.size()])
				return true
			if vm.frames.size() >= McuVm.MAX_FRAMES:
				vm.raise("RuntimeError: maximum recursion depth exceeded")
				return true
			var loc := []
			loc.resize(fn.locals)
			for k in fn.params.size():
				loc[k] = args[k] if k < args.size() else fn.defaults[k]
			vm.frames.append([vm.pc, vm.locals, false, 0.0, false, vm.cur_func])
			vm.locals = loc
			vm.cur_func = f.idx
			vm.pc = fn.entry
		O.TRY:
			vm._handlers.append([x, st.size(), vm.frames.size()])
		O.ENDTRY:
			vm._handlers.pop_back()
		O.RAISE:
			vm.raise(text(st.pop_back()))
		_:
			vm.raise("Internal error: unknown instruction %d" % op)
			return false
	return true


## After raise() inside an operation the handler has already set up the stack.
static func _push_result(vm: McuVm, st: Array, v: Variant) -> void:
	if vm.state == McuVm.State.FAULT or vm.raised:
		return
	st.append(v)


static func method(vm: McuVm, obj: Variant, m: String, a: Array) -> Variant:
	if obj is String:
		match m:
			"upper": return obj.to_upper()
			"lower": return obj.to_lower()
			"strip": return obj.strip_edges()
			"split": return Array(obj.split(a[0] if not a.is_empty() else " ", false if a.is_empty() else true))
			"startswith": return obj.begins_with(a[0])
			"endswith": return obj.ends_with(a[0])
			"find": return obj.find(a[0])
			"replace": return obj.replace(a[0], a[1])
			"join":
				var p := PackedStringArray()
				for e in a[0]:
					p.append(text(e))
				return obj.join(p)
			"isdigit": return obj.is_valid_int()
			"encode", "decode": return obj
			"format": return _format(vm, obj, a)
	elif obj is Array:
		match m:
			"append":
				obj.append(a[0])
				return null
			"pop":
				if obj.is_empty():
					vm.raise("IndexError: pop from empty list")
					return null
				return obj.pop_at(int(a[0])) if not a.is_empty() else obj.pop_back()
			"insert":
				obj.insert(clampi(int(a[0]), 0, obj.size()), a[1])
				return null
			"remove":
				if not obj.has(a[0]):
					vm.raise("ValueError: list.remove(x): x not in list")
				obj.erase(a[0])
				return null
			"index": return obj.find(a[0])
			"clear":
				obj.clear()
				return null
			"sort":
				obj.sort()
				return null
			"reverse":
				obj.reverse()
				return null
			"count": return obj.count(a[0])
	elif obj is Dictionary:
		match m:
			"get": return obj.get(a[0], a[1] if a.size() > 1 else null)
			"keys": return obj.keys()
			"values": return obj.values()
			"items":
				var out := []
				for k in obj:
					out.append([k, obj[k]])
				return out
			"pop":
				var v = obj.get(a[0])
				obj.erase(a[0])
				return v
	vm.raise("AttributeError: '%s' object has no attribute '%s'" % [type_name(obj), m])
	return null


static func format_value(v: Variant, spec: String) -> String:
	if spec == "":
		return text(v)
	var t := spec[-1]
	var body := spec.substr(0, spec.length() - 1) if t in "dfsxX%" else spec
	var zero := body.begins_with("0")
	var width := int(body.get_slice(".", 0))
	var prec := int(body.get_slice(".", 1)) if body.contains(".") else (6 if t == "f" else -1)
	var s := ""
	match t:
		"d": s = str(int(v))
		"x": s = String.num_int64(int(v), 16)
		"X": s = String.num_int64(int(v), 16, true)
		"f": s = String.num(float(v), prec).pad_decimals(prec)
		_: s = String.num(float(v), prec).pad_decimals(prec) if prec >= 0 and _is_num(v) else text(v)
	return s.lpad(width, "0" if zero else " ")


static func _format(_vm: McuVm, f: String, a: Array) -> String:
	var out := ""
	var i := 0
	var auto := 0
	while i < f.length():
		if f[i] == "{" and i + 1 < f.length() and f[i + 1] == "{":
			out += "{"
			i += 2
		elif f[i] == "}" and i + 1 < f.length() and f[i + 1] == "}":
			out += "}"
			i += 2
		elif f[i] == "{":
			var e := f.find("}", i)
			if e < 0:
				break
			var body := f.substr(i + 1, e - i - 1)
			var idx := body.get_slice(":", 0)
			var spec := body.get_slice(":", 1) if body.contains(":") else ""
			var k := int(idx) if idx.is_valid_int() else auto
			auto += 1
			out += format_value(a[k] if k < a.size() else "", spec)
			i = e + 1
		else:
			out += f[i]
			i += 1
	return out
