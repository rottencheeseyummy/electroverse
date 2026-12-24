class_name McuVm
extends RefCounted
## Stack machine that executes VmProgram inside the simulated board.
##
## The VM never touches the host system: programs can only reach the board
## through VmNatives and LibObjects. Execution is time-sliced: run_until()
## returns when board time reaches the target, when the program sleeps, or when
## the instruction budget of the slice is used up.

enum State { STOPPED, RUNNING, SLEEPING, HALTED, FAULT }

const O := VmProgram.Op
const MAX_FRAMES := 64
const MAX_STACK := 512
const STUCK_LIMIT := 400_000      ## instructions without any I/O or time call

var prog: VmProgram
var host: McuModel
var natives: VmNatives
var state := State.STOPPED
var clock_us := 0.0
var wake_us := 0.0
var us_per_op := 4.0
var pc := 0
var stack: Array = []
var frames: Array = []            ## [return pc, locals, discard result, wake, was sleeping, function]
var locals: Array = []
var globals: Array = []
var fault := ""
var fault_line := 0
var ops_total := 0
var ops_idle := 0                 ## instructions since the last I/O call
var loops := 0
var cur_func := -1
var _calls: Array[Callable] = []
var _handlers: Array = []         ## try/except: [pc, stack size, frame count]
var _cbq: Array = []
var _idle_loop := false          ## loop() is empty: skip straight to the next tick
var raised := false               ## an exception was redirected to a handler


func load_program(p: VmProgram, h: McuModel) -> void:
	prog = p
	host = h
	natives = VmNatives.new(self, h)
	_calls.clear()
	for nm in p.natives:
		var m := "n_" + nm.replace(".", "_")
		if natives.has_method(m):
			_calls.append(Callable(natives, m))
		else:
			_calls.append(Callable())
			push_error("Missing native implementation: " + nm)
	_idle_loop = _loop_is_empty(p)
	reset()


func _loop_is_empty(p: VmProgram) -> bool:
	if p.language != "arduino":
		return false
	for f in p.functions:
		if f.name == "loop":
			for k in range(f.entry, p.ops.size()):
				if p.ops[k] == O.RET:
					return true
				if p.ops[k] != O.NOP:
					return false
	return false


func reset() -> void:
	stack.clear()
	frames.clear()
	locals = []
	globals = []
	_handlers.clear()
	_cbq.clear()
	pc = 0
	clock_us = 0.0
	wake_us = 0.0
	fault = ""
	fault_line = 0
	ops_total = 0
	ops_idle = 0
	loops = 0
	cur_func = -1
	if prog == null:
		state = State.STOPPED
		return
	pc = prog.entry
	globals.resize(prog.globals.size())
	for k in prog.globals.size():
		var t := prog.global_types[k] if k < prog.global_types.size() else CT.DYN
		if CT.base(t) == CT.OBJ and ArduinoLib.GLOBAL_OBJECTS.has(prog.globals[k]):
			globals[k] = LibObjects.create(ArduinoLib.GLOBAL_OBJECTS[prog.globals[k]], [], self)
		elif t == CT.F32:
			globals[k] = 0.0
		elif t == CT.STR or t == CT.CSTR:
			globals[k] = ""
		elif t == CT.DYN:
			globals[k] = null
		else:
			globals[k] = 0
	state = State.RUNNING


func raise(msg: String) -> void:
	if not _handlers.is_empty():
		var h: Array = _handlers.pop_back()
		while frames.size() > h[2]:
			var fr: Array = frames.pop_back()
			locals = fr[1]
			cur_func = fr[5]
		stack.resize(h[1])
		stack.append(msg)
		pc = h[0]
		raised = true
		return
	state = State.FAULT
	fault = msg
	fault_line = prog.lines[clampi(pc - 1, 0, prog.lines.size() - 1)]


func sleep_us(us: float) -> void:
	ops_idle = 0
	if us <= 0.0:
		return
	wake_us = clock_us + us
	state = State.SLEEPING


## Spends board time inside a blocking library call without leaving the VM.
func spend_us(us: float) -> void:
	clock_us += us


func queue_callback(fn: Variant, args: Array) -> void:
	if _cbq.size() < 32:
		_cbq.append([int(fn.idx) if fn is FnRef else int(fn), args])


func _enter_callback() -> void:
	var cb: Array = _cbq.pop_front()
	var f: Dictionary = prog.functions[cb[0]]
	if frames.size() >= MAX_FRAMES:
		raise("Stack overflow in callback %s()" % f.name)
		return
	frames.append([pc, locals, true, wake_us, state == State.SLEEPING, cur_func])
	state = State.RUNNING
	cur_func = cb[0]
	locals = []
	locals.resize(f.locals)
	for k in mini(cb[1].size(), f.params.size()):
		locals[k] = cb[1][k]
	pc = f.entry


## Runs until board time reaches target_us. Returns the budget spent: one unit
## per instruction, more for calls into the hardware layer.
func run_until(target_us: float, max_ops: int) -> int:
	if state == State.STOPPED or state == State.HALTED or state == State.FAULT:
		clock_us = target_us
		return 0
	var count := 0
	var ops := prog.ops
	var pa := prog.a
	var pb := prog.b
	var consts := prog.consts
	while true:
		if not _cbq.is_empty() and (state == State.SLEEPING or frames.is_empty() or not frames[-1][2]):
			_enter_callback()
		if state == State.SLEEPING:
			if wake_us > target_us:
				clock_us = target_us
				return count
			clock_us = maxf(clock_us, wake_us)
			state = State.RUNNING
		if state != State.RUNNING:
			clock_us = maxf(clock_us, target_us)
			return count
		if clock_us >= target_us:
			return count
		if count >= max_ops:
			# CPU is saturated: board time continues, work is lost
			clock_us = target_us
			return count
		# inner burst: check time and budget only every few instructions
		var before := count
		var extra := 0
		for burst in 24:
			var op := ops[pc]
			var x := pa[pc]
			pc += 1
			count += 1
			match op:
				O.CONST:
					stack.append(consts[x])
				O.LOADL:
					stack.append(locals[x])
				O.LOADG:
					stack.append(globals[x])
				O.STOREL:
					locals[x] = stack.pop_back()
				O.STOREG:
					globals[x] = stack.pop_back()
				O.POP:
					stack.pop_back()
				O.JZ:
					if not stack.pop_back():
						pc = x
				O.JMP:
					pc = x
				O.LT:
					var r = stack.pop_back()
					stack[-1] = 1 if stack[-1] < r else 0
				O.INCL:
					var bb := pb[pc - 1]
					locals[x] = CT.wrap(locals[x] + (bb >> 8) - 1, bb & 0xFF)
				O.INCG:
					var bb := pb[pc - 1]
					globals[x] = CT.wrap(globals[x] + (bb >> 8) - 1, bb & 0xFF)
				O.ADD:
					var r = stack.pop_back()
					stack[-1] = stack[-1] + r
				O.SUB:
					var r = stack.pop_back()
					stack[-1] = stack[-1] - r
				O.MUL:
					var r = stack.pop_back()
					stack[-1] = stack[-1] * r
				O.WRAP:
					stack[-1] = CT.wrap(stack[-1], x)
				O.NATIVE:
					var n := pb[pc - 1]
					var args := []
					extra += 10
					if n > 0:
						args = stack.slice(stack.size() - n)
						stack.resize(stack.size() - n)
					var res: Variant = _calls[x].call(args)
					if raised:
						raised = false
					else:
						stack.append(res)
					if state != State.RUNNING:
						break
				O.EQ:
					var r = stack.pop_back()
					stack[-1] = 1 if stack[-1] == r else 0
				O.GE:
					var r = stack.pop_back()
					stack[-1] = 1 if stack[-1] >= r else 0
				O.GT:
					var r = stack.pop_back()
					stack[-1] = 1 if stack[-1] > r else 0
				O.LE:
					var r = stack.pop_back()
					stack[-1] = 1 if stack[-1] <= r else 0
				O.NE:
					var r = stack.pop_back()
					stack[-1] = 1 if stack[-1] != r else 0
				O.CALL:
					var f: Dictionary = prog.functions[x]
					if frames.size() >= MAX_FRAMES:
						raise("Stack overflow: %s() calls itself too deeply" % f.name)
						break
					var n := pb[pc - 1]
					var loc := []
					extra += 6
					loc.resize(f.locals)
					for k in range(n - 1, -1, -1):
						loc[k] = stack.pop_back()
					frames.append([pc, locals, false, 0.0, false, cur_func])
					locals = loc
					cur_func = x
					pc = f.entry
				O.RET, O.RETV:
					var res: Variant = stack.pop_back() if op == O.RETV else null
					if frames.is_empty():
						state = State.HALTED
						break
					var fr: Array = frames.pop_back()
					pc = fr[0]
					locals = fr[1]
					cur_func = fr[5]
					if fr[2]:
						if fr[4]:
							wake_us = fr[3]
							state = State.SLEEPING
						break
					stack.append(res)
				O.METHOD:
					var n := pb[pc - 1]
					var args := []
					extra += 12
					if n > 0:
						args = stack.slice(stack.size() - n)
						stack.resize(stack.size() - n)
					var res: Variant = _method(stack.pop_back(), consts[x], args)
					if raised:
						raised = false
					else:
						stack.append(res)
					if state != State.RUNNING or not _cbq.is_empty():
						break
				O.LOOPEND:
					loops += 1
					ops_idle = 0
					extra += 4
					if _idle_loop:
						clock_us = maxf(clock_us, target_us)
					if host:
						host.on_loop_end()
					break
				O.JNZ:
					if stack.pop_back():
						pc = x
				O.DIVI:
					var r = stack.pop_back()
					if int(r) == 0:
						raise("Division by zero")
						break
					stack[-1] = int(stack[-1]) / int(r)
				O.DIVF:
					var r = stack.pop_back()
					stack[-1] = float(stack[-1]) / float(r)
				O.MODI:
					var r = stack.pop_back()
					if int(r) == 0:
						raise("Modulo by zero")
						break
					stack[-1] = int(stack[-1]) % int(r)
				O.AIDX:
					var idx = stack.pop_back()
					var arr = stack.pop_back()
					if arr is String:
						stack.append((arr as String).unicode_at(idx) if idx >= 0 and idx < arr.length() else 0)
					elif not arr is Array:
						raise("Value is not an array")
						break
					elif idx < 0 or idx >= arr.size():
						raise("Array index %d is outside 0..%d" % [idx, arr.size() - 1])
						break
					else:
						stack.append(arr[idx])
				O.ASTORE:
					var val = stack.pop_back()
					var idx = stack.pop_back()
					var arr = stack.pop_back()
					if not arr is Array:
						raise("Value is not an array")
						break
					if idx < 0 or idx >= arr.size():
						raise("Array index %d is outside 0..%d" % [idx, arr.size() - 1])
						break
					arr[idx] = val
					if x == 1:
						stack.append(val)
				O.DUP:
					stack.append(stack[-1])
				O.DUP2:
					var s := stack.size()
					stack.append(stack[s - 2])
					stack.append(stack[s - 1])
				O.SWAP:
					var r = stack.pop_back()
					var l = stack.pop_back()
					stack.append(r)
					stack.append(l)
				O.NEG:
					stack[-1] = -stack[-1]
				O.NOT:
					stack[-1] = 0 if stack[-1] else 1
				O.BNOT:
					stack[-1] = ~int(stack[-1])
				O.BAND:
					var r = stack.pop_back()
					stack[-1] = int(stack[-1]) & int(r)
				O.BOR:
					var r = stack.pop_back()
					stack[-1] = int(stack[-1]) | int(r)
				O.BXOR:
					var r = stack.pop_back()
					stack[-1] = int(stack[-1]) ^ int(r)
				O.SHL:
					var r = stack.pop_back()
					stack[-1] = int(stack[-1]) << clampi(r, 0, 62)
				O.SHR:
					var r = stack.pop_back()
					stack[-1] = int(stack[-1]) >> clampi(r, 0, 62)
				O.NEWARR:
					var bb := pb[pc - 1]
					var given := bb & 0xFFFF
					var elem := bb >> 16
					var arr := []
					arr.resize(x)
					arr.fill(0.0 if elem == CT.F32 else ("" if elem == CT.STR or elem == CT.CSTR else 0))
					for k in range(given - 1, -1, -1):
						arr[k] = stack.pop_back()
					stack.append(arr)
				O.STR2ARR:
					var s: String = stack.pop_back()
					var arr := []
					arr.resize(x)
					arr.fill(0)
					for k in mini(s.length(), x - 1):
						arr[k] = s.unicode_at(k)
					stack.append(arr)
				O.BUF2STR:
					stack[-1] = buffer_text(stack[-1])
				O.CHR:
					stack[-1] = char(int(stack[-1]) & 0xFF) if stack[-1] != 0 else ""
				O.TOSTR:
					var dec := 2
					if pb[pc - 1] == 1:
						dec = int(stack.pop_back())
					stack[-1] = to_text(stack[-1], x, dec)
				O.PROP:
					var obj = stack.pop_back()
					stack.append(obj.get_prop(consts[x]) if obj is LibObject else 0)
				O.NEWOBJ:
					var n := pb[pc - 1]
					var args := []
					if n > 0:
						args = stack.slice(stack.size() - n)
						stack.resize(stack.size() - n)
					var ob := LibObjects.create(consts[x], args, self)
					if raised:
						raised = false
						continue
					if ob == null:
						if state == State.RUNNING:
							raise("Cannot create %s" % consts[x])
						break
					stack.append(ob)
				O.HALT:
					state = State.HALTED
					break
				O.NOP:
					pass
				_:
					if not PyOps.execute(self, op, x, pb[pc - 1]):
						break
					raised = false
			if state != State.RUNNING:
				break
			if burst == 23 and stack.size() > MAX_STACK:
				raise("Evaluation stack overflow")
		var executed := count - before
		clock_us += executed * us_per_op
		ops_total += executed
		ops_idle += executed
		count += extra
		if ops_idle > STUCK_LIMIT and state == State.RUNNING:
			raise("Endless loop: the program is stuck here without any I/O or delay, so it was stopped")
	return count


func _method(obj: Variant, m: String, args: Array) -> Variant:
	if obj is LibObject:
		return obj.call_method(m, args)
	if obj is String and prog.language == "arduino":
		return natives.string_method(obj, m, args)
	return PyOps.method(self, obj, m, args)


## Text of a char buffer up to the terminating zero.
static func buffer_text(v: Variant) -> String:
	if v is String:
		return v
	var out := ""
	if v is Array:
		for c in v:
			if int(c) == 0:
				break
			out += char(int(c) & 0xFF)
	return out


## Arduino String(value) conversion.
static func to_text(v: Variant, t: int, dec := 2) -> String:
	if t == CT.CHAR:
		return char(int(v) & 0xFF) if v != 0 else ""
	if t == CT.F32 or v is float:
		if is_nan(v):
			return "nan"
		if is_inf(v):
			return "inf"
		return String.num(v, dec).pad_decimals(dec)
	if v is String:
		return v
	if dec == 16:
		return String.num_int64(int(v), 16)
	if dec == 8 or (dec == 2 and t == -2):
		return String.num_int64(int(v), dec)
	return str(int(v))


func current_line() -> int:
	if prog == null or prog.lines.is_empty():
		return 0
	return prog.lines[clampi(pc, 0, prog.lines.size() - 1)]
