class_name CCompiler
extends RefCounted
## Type checks the AST and emits VmProgram bytecode.

const O := VmProgram.Op
const BIN_OPS := {"+": O.ADD, "-": O.SUB, "*": O.MUL, "<": O.LT, ">": O.GT, "<=": O.LE, ">=": O.GE, "==": O.EQ, "!=": O.NE, "&": O.BAND, "|": O.BOR, "^": O.BXOR, "<<": O.SHL, ">>": O.SHR}

var errors: Array[Dictionary] = []
var warnings: Array[Dictionary] = []
var prog: VmProgram
var int_t := CT.I16
var uint_t := CT.U16
var _consts := {}             ## compile-time constants name -> [value, type]
var _globals := {}            ## name -> {idx, type, const, dim}
var _funcs := {}              ## name -> index
var _scopes: Array[Dictionary] = []
var _nlocals := 0
var _cur: Dictionary = {}
var _breaks: Array = []
var _continues: Array = []
var _includes: Array = []
var _board: Dictionary = {}
var _statics: Array = []      ## static locals: initialised with the globals


## Full pipeline. Returns {ok, program, errors, warnings}.
static func build(source: String, board: Dictionary, file := "sketch.ino", files := {}) -> Dictionary:
	var lx := CLexer.new()
	var toks := lx.run(source, file, files)
	if not lx.errors.is_empty():
		return {"ok": false, "program": null, "errors": lx.errors, "warnings": []}
	var ps := CParser.new(toks, int(board.get("int_bits", 16)))
	var unit := ps.parse()
	if not ps.errors.is_empty():
		return {"ok": false, "program": null, "errors": ps.errors, "warnings": []}
	var c := CCompiler.new()
	c._compile(unit, board, lx.includes, file)
	return {"ok": c.errors.is_empty(), "program": c.prog if c.errors.is_empty() else null, "errors": c.errors, "warnings": c.warnings}


func _err(nd: Dictionary, msg: String) -> void:
	if errors.size() < 20:
		for e in errors:
			if e.line == nd.get("line", 0) and e.msg == msg:
				return
		errors.append({"file": nd.get("file", ""), "line": nd.get("line", 0), "col": nd.get("col", 1), "msg": msg})


func _warn(nd: Dictionary, msg: String) -> void:
	warnings.append({"file": nd.get("file", ""), "line": nd.get("line", 0), "col": nd.get("col", 1), "msg": msg})


func _emit(op: int, a := 0, b := 0, nd: Dictionary = {}) -> int:
	return prog.emit(op, a, b, nd.get("line", 0))


func _compile(unit: Dictionary, board: Dictionary, includes: Array, file: String) -> void:
	prog = VmProgram.new()
	prog.file = file
	_board = board
	_includes = includes
	if int(board.get("int_bits", 16)) == 32:
		int_t = CT.I32
		uint_t = CT.U32
	for k in ArduinoLib.CONSTS:
		_consts[k] = [ArduinoLib.CONSTS[k], CT.BOOL if k in ["true", "false"] else int_t]
	for k in ArduinoLib.FLOAT_CONSTS:
		_consts[k] = [ArduinoLib.FLOAT_CONSTS[k], CT.F32]
	for k in board.get("consts", {}):
		_consts[k] = [int(board.consts[k]), int_t]
	for e: Dictionary in unit.enums:
		for it in e.items:
			_consts[it[0]] = [it[1], int_t]
	# library objects such as Serial live in the first globals
	for nm: String in ArduinoLib.GLOBAL_OBJECTS:
		_add_global(nm, CT.obj(ArduinoLib.class_index(ArduinoLib.GLOBAL_OBJECTS[nm])), true)
	for f: Dictionary in unit.funcs:
		if f.get("proto", false):
			continue
		if _funcs.has(f.name):
			_err(f, "Function '%s' is defined twice" % f.name)
			continue
		if ArduinoLib.FUNCS.has(f.name):
			_err(f, "'%s' is an Arduino function and cannot be redefined" % f.name)
		_funcs[f.name] = prog.functions.size()
		prog.functions.append({"name": f.name, "entry": -1, "params": f.params, "locals": 0, "ret": f.ret, "node": f})
	for need in ["setup", "loop"]:
		if not _funcs.has(need):
			_err({"line": 1, "file": file}, "The sketch needs a %s() function" % need)
	# entry stub: jump to init code emitted after the functions
	var j_init := _emit(O.JMP)
	for g: Dictionary in unit.globals:
		for v: Dictionary in g.vars:
			_declare_global(v, g)
	for f: Dictionary in prog.functions:
		_function(f)
	prog.patch(j_init)
	_cur = {}
	_scopes = []
	for g: Dictionary in unit.globals:
		for v: Dictionary in g.vars:
			_init_var(v, _globals.get(v.name, {}), true)
	for s in _statics:
		_init_var(s[0], s[1], true)
	if _funcs.has("setup") and _funcs.has("loop"):
		_emit(O.CALL, _funcs["setup"], 0)
		_emit(O.POP)
		var top := prog.here()
		_emit(O.CALL, _funcs["loop"], 0)
		_emit(O.POP)
		_emit(O.LOOPEND)
		_emit(O.JMP, top)
	for f: Dictionary in prog.functions:
		f.erase("node")
	for k in prog.global_types.size():
		prog.ram_bytes += CT.size_of(prog.global_types[k])
	prog.ram_bytes += 184
	prog.flash_bytes = 444 + prog.ops.size() * 6
	for cst in prog.consts:
		if cst is String:
			prog.flash_bytes += (cst as String).length()
			prog.ram_bytes += (cst as String).length() if int(board.get("int_bits", 16)) == 16 else 0
	var ram: int = board.get("ram", 2048)
	if prog.ram_bytes > ram:
		_err({"line": 1, "file": file}, "Global variables use %d bytes, the board has only %d bytes of RAM" % [prog.ram_bytes, ram])


# --- symbols ----------------------------------------------------------------

func _add_global(nm: String, ty: int, is_const := false) -> Dictionary:
	var g := {"kind": "g", "idx": prog.globals.size(), "type": ty, "const": is_const, "dim": 0, "used": true}
	prog.globals.append(nm)
	prog.global_types.append(ty)
	_globals[nm] = g
	return g


func _declare_global(v: Dictionary, g: Dictionary) -> void:
	if _globals.has(v.name) and not ArduinoLib.GLOBAL_OBJECTS.has(v.name) or _funcs.has(v.name):
		_err(v, "'%s' is already declared" % v.name)
		return
	if g.const and CT.is_num(v.type) and v.init != null:
		var cv: Variant = _const_eval(v.init)
		if cv != null:
			_consts[v.name] = [CT.wrap(cv, v.type), v.type]
			v["folded"] = true
			return
	var s := _add_global(v.name, v.type, g.const)
	_array_dim(v, s)
	if CT.base(v.type) == CT.ARR:
		prog.ram_bytes += int(s.dim) * CT.size_of(CT.sub(v.type))


func _array_dim(v: Dictionary, s: Dictionary) -> void:
	if CT.base(v.type) != CT.ARR:
		return
	if v.dim is Dictionary:
		var d: Variant = _const_eval(v.dim)
		if d == null or int(d) <= 0:
			_err(v, "The size of array '%s' must be a positive constant" % v.name)
			d = 1
		if int(d) > 20000:
			_err(v, "Array '%s' is too large" % v.name)
			d = 1
		s.dim = int(d)
	elif v.init is Dictionary and v.init.n == "list":
		s.dim = v.init.items.size()
	elif v.init is Dictionary and v.init.n == "str":
		s.dim = String(v.init.v).length() + 1
	else:
		_err(v, "Array '%s' needs a size or an initialiser" % v.name)
		s.dim = 1


func _lookup(nm: String) -> Dictionary:
	for k in range(_scopes.size() - 1, -1, -1):
		if _scopes[k].has(nm):
			return _scopes[k][nm]
	return _globals.get(nm, {})


func _const_eval(nd: Dictionary) -> Variant:
	match nd.n:
		"num": return nd.v
		"chr": return nd.v
		"id":
			if _lookup(nd.v).is_empty() and _consts.has(nd.v):
				return _consts[nd.v][0]
		"un":
			var v: Variant = _const_eval(nd.e)
			if v == null:
				return null
			match nd.op:
				"-": return -v
				"+": return v
				"~": return ~int(v)
				"!": return 0 if v else 1
		"cast":
			var v: Variant = _const_eval(nd.e)
			return CT.wrap(v, nd.type) if v != null and CT.is_num(nd.type) else null
		"bin":
			var l: Variant = _const_eval(nd.l)
			var r: Variant = _const_eval(nd.r)
			if l == null or r == null:
				return null
			match nd.op:
				"+": return l + r
				"-": return l - r
				"*": return l * r
				"/": return null if r == 0 else (l / r)
				"%": return null if r == 0 or l is float or r is float else l % r
				"<<": return int(l) << int(r)
				">>": return int(l) >> int(r)
				"|": return int(l) | int(r)
				"&": return int(l) & int(r)
	return null


# --- declarations -----------------------------------------------------------

func _function(f: Dictionary) -> void:
	var nd: Dictionary = f.node
	_cur = f
	_nlocals = 0
	_scopes = [{}]
	for p: Dictionary in f.params:
		if p.type == CT.VOID:
			_err(nd, "A parameter cannot have type void")
		_local(p.name, p.type)
	if nd.name in ["setup", "loop"] and (f.ret != CT.VOID or not f.params.is_empty()):
		_err(nd, "%s() must be declared as 'void %s()'" % [nd.name, nd.name])
	f.entry = prog.here()
	_block(nd.body)
	if f.ret != CT.VOID and not _always_returns(nd.body):
		_warn(nd, "Function '%s' may end without returning a value" % nd.name)
	_emit(O.RET, 0, 0, {"line": nd.body.get("end", nd.line)})
	f.locals = _nlocals


func _always_returns(nd: Dictionary) -> bool:
	match nd.n:
		"return": return true
		"block":
			for s in nd.body:
				if _always_returns(s):
					return true
		"if":
			return nd["else"] != null and _always_returns(nd["then"]) and _always_returns(nd["else"])
	return false


func _local(nm: String, ty: int, is_const := false) -> Dictionary:
	var s := {"kind": "l", "idx": _nlocals, "type": ty, "const": is_const, "dim": 0}
	_nlocals += 1
	_scopes[-1][nm] = s
	return s


func _store(s: Dictionary, nd: Dictionary) -> void:
	_emit(O.STOREL if s.kind == "l" else O.STOREG, s.idx, 0, nd)


func _load(s: Dictionary, nd: Dictionary) -> void:
	_emit(O.LOADL if s.kind == "l" else O.LOADG, s.idx, 0, nd)


func _init_var(v: Dictionary, s: Dictionary, is_global := false) -> void:
	if v.get("folded", false) or s.is_empty():
		return
	var ty: int = v.type
	if CT.base(ty) == CT.OBJ:
		var cls: String = ArduinoLib.CLASS_NAMES[CT.sub(ty)]
		if not ArduinoLib.CTORS.has(cls):
			_err(v, "Objects of type '%s' cannot be created" % cls)
			return
		if not _header_ok(cls):
			_err(v, "'%s' needs #include <%s>" % [cls, ArduinoLib.CLASS_HEADER[cls]])
		var sig: Array = ArduinoLib.CTORS[cls]
		var args: Array = v.get("args", [])
		if args.size() < sig[0] or args.size() > sig[1]:
			_err(v, "%s constructor expects %s" % [cls, _count_text(sig)])
		_push_args(args, sig[2], cls, v)
		_emit(O.NEWOBJ, prog.const_index(cls), args.size(), v)
		_store(s, v)
		return
	if CT.base(ty) == CT.ARR:
		var elem := CT.sub(ty)
		if v.init is Dictionary and v.init.n == "str":
			if elem != CT.CHAR and elem != CT.U8:
				_err(v, "Only char arrays can be initialised with text")
			if String(v.init.v).length() + 1 > int(s.dim):
				_err(v, "The text does not fit into '%s[%d]'" % [v.name, s.dim])
			_emit(O.CONST, prog.const_index(v.init.v), 0, v)
			_emit(O.STR2ARR, s.dim, 0, v)
		elif v.init is Dictionary and v.init.n == "list":
			if v.init.items.size() > int(s.dim):
				_err(v, "Too many initialisers for '%s[%d]'" % [v.name, s.dim])
			for it: Dictionary in v.init.items:
				_convert(_expr(it), elem, it)
			_emit(O.NEWARR, s.dim, v.init.items.size(), v)
			prog.b[prog.here() - 1] = v.init.items.size() | (elem << 16)
		else:
			if v.init != null:
				_err(v, "An array needs an initialiser list in { }")
			_emit(O.NEWARR, s.dim, elem << 16, v)
		_store(s, v)
		return
	if v.init == null:
		if v.get("args") != null:
			_err(v, "Unexpected constructor arguments")
		_emit(O.CONST, prog.const_index(_zero(ty)), 0, v)
	elif v.init.n == "list":
		_err(v, "'%s' is not an array" % v.name)
	else:
		_convert(_expr(v.init), ty, v.init)
	_store(s, v)


func _zero(ty: int) -> Variant:
	if ty == CT.F32:
		return 0.0
	if ty == CT.STR or ty == CT.CSTR:
		return ""
	return 0


func _header_ok(cls: String) -> bool:
	var h: String = ArduinoLib.CLASS_HEADER.get(cls, "")
	if h == "" or _includes.has(h):
		return true
	if cls == "Servo":
		return _includes.has("ESP32Servo.h")
	if cls == "WiFiClient":
		return _includes.has("WiFiClient.h")
	return false


# --- statements -------------------------------------------------------------

func _block(nd: Dictionary) -> void:
	_scopes.append({})
	for s: Dictionary in nd.body:
		_stmt(s)
	_scopes.pop_back()


func _stmt(nd: Dictionary) -> void:
	match nd.n:
		"block":
			_block(nd)
		"empty":
			pass
		"decl":
			for v: Dictionary in nd.vars:
				if _scopes[-1].has(v.name):
					_err(v, "'%s' is already declared in this block" % v.name)
				if nd["static"]:
					var g := {"kind": "g", "idx": prog.globals.size(), "type": v.type, "const": nd["const"], "dim": 0}
					prog.globals.append(v.name)
					prog.global_types.append(v.type)
					_array_dim(v, g)
					_scopes[-1][v.name] = g
					_statics.append([v, g])
				else:
					# the initialiser is evaluated before the name becomes visible
					var tmp := {"kind": "l", "idx": _nlocals, "type": v.type, "const": nd["const"], "dim": 0}
					_nlocals += 1
					_array_dim(v, tmp)
					_init_var(v, tmp)
					_scopes[-1][v.name] = tmp
		"expr":
			_void_expr(nd.e)
		"if":
			_cond(nd.cond)
			var j := _emit(O.JZ, 0, 0, nd)
			_scoped(nd["then"])
			if nd["else"] != null:
				var e := _emit(O.JMP, 0, 0, nd)
				prog.patch(j)
				_scoped(nd["else"])
				prog.patch(e)
			else:
				prog.patch(j)
		"while":
			var top := prog.here()
			_cond(nd.cond)
			var j := _emit(O.JZ, 0, 0, nd)
			_loop_body(nd.body)
			_patch_all(_continues.pop_back(), top)
			_emit(O.JMP, top, 0, nd)
			prog.patch(j)
			_patch_all(_breaks.pop_back(), prog.here())
		"dowhile":
			var top := prog.here()
			_loop_body(nd.body)
			_patch_all(_continues.pop_back(), prog.here())
			_cond(nd.cond)
			_emit(O.JNZ, top, 0, nd)
			_patch_all(_breaks.pop_back(), prog.here())
		"for":
			_scopes.append({})
			if nd.init != null:
				_stmt(nd.init)
			var top := prog.here()
			var j := -1
			if nd.cond != null:
				_cond(nd.cond)
				j = _emit(O.JZ, 0, 0, nd)
			_loop_body(nd.body)
			_patch_all(_continues.pop_back(), prog.here())
			if nd.step != null:
				_void_expr(nd.step)
			_emit(O.JMP, top, 0, nd)
			if j >= 0:
				prog.patch(j)
			_patch_all(_breaks.pop_back(), prog.here())
			_scopes.pop_back()
		"switch":
			_switch(nd)
		"break":
			if _breaks.is_empty():
				_err(nd, "'break' outside of a loop or switch")
			else:
				_breaks[-1].append(_emit(O.JMP, 0, 0, nd))
		"continue":
			if _continues.is_empty():
				_err(nd, "'continue' outside of a loop")
			else:
				_continues[-1].append(_emit(O.JMP, 0, 0, nd))
		"return":
			if nd.value == null:
				if _cur.ret != CT.VOID:
					_err(nd, "'%s' must return a value of type %s" % [_cur.name, CT.label(_cur.ret)])
				_emit(O.RET, 0, 0, nd)
			else:
				if _cur.ret == CT.VOID:
					_err(nd, "'%s' is void and cannot return a value" % _cur.name)
				_convert(_expr(nd.value), _cur.ret, nd.value)
				_emit(O.RETV, 0, 0, nd)


func _scoped(nd: Dictionary) -> void:
	_scopes.append({})
	_stmt(nd)
	_scopes.pop_back()


func _loop_body(nd: Dictionary) -> void:
	_breaks.append([])
	_continues.append([])
	_scoped(nd)


func _patch_all(list: Array, target: int) -> void:
	for j: int in list:
		prog.patch(j, target)


func _switch(nd: Dictionary) -> void:
	_scopes.append({})
	var ty := _expr(nd.value)
	if not CT.is_int(ty):
		_err(nd.value, "switch needs an integer value, not %s" % CT.label(ty))
	var tmp := _local("#sw", ty)
	_store(tmp, nd)
	var jumps := []
	var def := -1
	for k in nd.cases.size():
		var c: Dictionary = nd.cases[k]
		if c.value == null:
			def = k
			jumps.append(-1)
			continue
		var cv: Variant = _const_eval(c.value)
		if cv == null:
			_err(c.value, "A case label must be a constant")
			cv = 0
		_load(tmp, nd)
		_emit(O.CONST, prog.const_index(int(cv)), 0, c.value)
		_emit(O.EQ, 0, 0, c.value)
		jumps.append(_emit(O.JNZ, 0, 0, c.value))
	var j_end := _emit(O.JMP, 0, 0, nd)
	_breaks.append([])
	for k in nd.cases.size():
		if k == def:
			prog.patch(j_end)
		elif jumps[k] >= 0:
			prog.patch(jumps[k])
		for s: Dictionary in nd.cases[k].body:
			_stmt(s)
	if def < 0:
		prog.patch(j_end)
	_patch_all(_breaks.pop_back(), prog.here())
	_scopes.pop_back()


# --- expressions ------------------------------------------------------------

func _cond(nd: Dictionary) -> void:
	if nd.n == "assign" and nd.op == "=":
		_warn(nd, "Assignment '=' used as a condition. Did you mean '=='?")
	var ty := _expr(nd)
	if ty == CT.VOID:
		_err(nd, "A void value cannot be used as a condition")
	elif ty == CT.STR:
		_err(nd, "A String cannot be used as a condition; compare it or test .length()")


func _void_expr(nd: Dictionary) -> void:
	match nd.n:
		"assign":
			_assign(nd, false)
		"pre", "post":
			_incdec(nd, false)
		"comma":
			_void_expr(nd.l)
			_void_expr(nd.r)
		_:
			if not nd.n in ["call"]:
				_warn(nd, "This statement has no effect")
			_expr(nd)
			_emit(O.POP, 0, 0, nd)


func _promote(t: int) -> int:
	if t == CT.F32 or t == CT.U32 or t == CT.I32:
		return t
	if t == CT.U16 and int_t == CT.I16:
		return CT.U16
	return int_t


func _common(l: int, r: int) -> int:
	l = _promote(l)
	r = _promote(r)
	if l == CT.F32 or r == CT.F32:
		return CT.F32
	if l == CT.U32 or r == CT.U32:
		return CT.U32
	if l == CT.I32 or r == CT.I32:
		return CT.I32
	if l == CT.U16 or r == CT.U16:
		return CT.U16
	return int_t


## Emits a conversion of the value on top of the stack.
func _convert(from: int, to: int, nd: Dictionary) -> void:
	if from == to or to == CT.DYN:
		return
	if from == CT.VOID:
		_err(nd, "A void value cannot be used here")
		return
	if CT.is_num(from) and CT.is_num(to):
		if to == CT.F32:
			_emit(O.WRAP, CT.F32, 0, nd)
		elif from == CT.F32 or to == CT.BOOL or CT.size_of(to) < CT.size_of(from) or (CT.size_of(to) == CT.size_of(from) and from != CT.BOOL) or (from in [CT.CHAR, CT.I16, CT.I32] and to in [CT.U8, CT.U16, CT.U32]):
			_emit(O.WRAP, to, 0, nd)
		return
	if to == CT.STR:
		if from == CT.CSTR:
			return
		if from == CT.arr(CT.CHAR):
			_emit(O.BUF2STR, 0, 0, nd)
			return
		if from == CT.CHAR:
			_emit(O.CHR, 0, 0, nd)
			return
		if CT.is_num(from):
			_err(nd, "Cannot convert %s to String here; write String(value)" % CT.label(from))
			return
	if to == CT.CSTR:
		if from == CT.arr(CT.CHAR) or from == CT.arr(CT.U8):
			_emit(O.BUF2STR, 0, 0, nd)
			return
		if from == CT.STR:
			_err(nd, "A String cannot be used as const char*; use .c_str()")
			return
	_err(nd, "Cannot convert %s to %s" % [CT.label(from), CT.label(to)])


func _expr(nd: Dictionary) -> int:
	match nd.n:
		"num":
			if nd.v is float:
				_emit(O.CONST, prog.const_index(float(nd.v)), 0, nd)
				return CT.F32
			_emit(O.CONST, prog.const_index(int(nd.v)), 0, nd)
			var suf: String = nd.get("suffix", "")
			if suf.contains("u"):
				return CT.U32 if suf.contains("l") or int_t == CT.I32 or nd.v > 65535 else CT.U16
			if suf.contains("l"):
				return CT.I32
			if nd.v > 2147483647:
				return CT.U32
			return CT.I32 if nd.v > 32767 and int_t == CT.I16 else int_t
		"str":
			_emit(O.CONST, prog.const_index(String(nd.v)), 0, nd)
			return CT.CSTR
		"chr":
			_emit(O.CONST, prog.const_index(int(nd.v)), 0, nd)
			return CT.CHAR
		"id":
			return _ident(nd)
		"un":
			return _unary(nd)
		"bin":
			return _binary(nd)
		"assign":
			return _assign(nd, true)
		"pre", "post":
			return _incdec(nd, true)
		"cond":
			_cond(nd.c)
			var j := _emit(O.JZ, 0, 0, nd)
			var ta := _expr(nd.a)
			var fix := prog.here()
			_emit(O.NOP, 0, 0, nd)
			var e := _emit(O.JMP, 0, 0, nd)
			prog.patch(j)
			var tb := _expr(nd.b)
			var ty := ta
			if CT.is_num(ta) and CT.is_num(tb):
				ty = ta if ta == tb else _common(ta, tb)
				if ty == CT.F32 and ta != CT.F32:
					prog.ops[fix] = O.WRAP
					prog.a[fix] = CT.F32
				_convert(tb, ty, nd)
			elif ta != tb:
				if ta in [CT.STR, CT.CSTR] and tb in [CT.STR, CT.CSTR]:
					ty = CT.STR
				else:
					_err(nd, "Both results of ?: must have compatible types (%s and %s)" % [CT.label(ta), CT.label(tb)])
			prog.patch(e)
			return ty
		"cast":
			return _cast(nd)
		"index":
			return _index(nd)
		"member":
			return _member(nd)
		"call":
			return _call(nd)
		"addr":
			var ty := _expr(nd.e)
			if CT.base(ty) != CT.OBJ:
				_err(nd, "The address operator '&' is only supported for library objects")
			return ty
		"comma":
			_void_expr(nd.l)
			return _expr(nd.r)
		"list":
			_err(nd, "An initialiser list is only allowed in an array declaration")
	return CT.VOID


func _suggest(nm: String) -> String:
	var best := ""
	var bs := 0.55
	var pool := []
	for s in _scopes:
		pool.append_array(s.keys())
	pool.append_array(_globals.keys())
	pool.append_array(_funcs.keys())
	pool.append_array(ArduinoLib.FUNCS.keys())
	pool.append_array(_consts.keys())
	for c: String in pool:
		var sc := c.to_lower().similarity(nm.to_lower())
		if sc > bs:
			bs = sc
			best = c
	return ". Did you mean '%s'?" % best if best != "" else ""


func _ident(nd: Dictionary) -> int:
	var nm: String = nd.v
	var s := _lookup(nm)
	if not s.is_empty():
		if CT.base(s.type) == CT.OBJ and ArduinoLib.GLOBAL_OBJECTS.has(nm):
			_check_object(nd, nm)
		_load(s, nd)
		return s.type
	if _consts.has(nm):
		_emit(O.CONST, prog.const_index(_consts[nm][0]), 0, nd)
		return _consts[nm][1]
	if _funcs.has(nm):
		_emit(O.CONST, prog.const_index(_funcs[nm]), 0, nd)
		return CT.FUNC
	_err(nd, "'%s' was not declared in this scope%s" % [nm, _suggest(nm)])
	_emit(O.CONST, prog.const_index(0), 0, nd)
	return int_t


func _check_object(nd: Dictionary, nm: String) -> void:
	var cls: String = ArduinoLib.GLOBAL_OBJECTS[nm]
	if not _header_ok(cls):
		_err(nd, "'%s' needs #include <%s>" % [nm, ArduinoLib.CLASS_HEADER[cls]])
	if cls == "WiFiClass" and not _board.get("wifi", false):
		_err(nd, "%s has no Wi-Fi. Use an ESP32 board" % _board.get("name", "This board"))


func _unary(nd: Dictionary) -> int:
	var cv: Variant = _const_eval(nd)
	if cv != null and nd.op in ["-", "+"]:
		_emit(O.CONST, prog.const_index(cv), 0, nd)
		if cv is float:
			return CT.F32
		return int_t if absi(int(cv)) <= 32767 or int_t == CT.I32 else CT.I32
	var ty := _expr(nd.e)
	if nd.op == "!":
		_emit(O.NOT, 0, 0, nd)
		return CT.BOOL
	if not CT.is_num(ty):
		_err(nd, "Operator '%s' cannot be applied to %s" % [nd.op, CT.label(ty)])
		return int_t
	ty = _promote(ty)
	match nd.op:
		"-":
			_emit(O.NEG, 0, 0, nd)
			if ty != CT.F32:
				_emit(O.WRAP, ty, 0, nd)
		"~":
			if ty == CT.F32:
				_err(nd, "Operator '~' needs an integer")
			_emit(O.BNOT, 0, 0, nd)
			_emit(O.WRAP, ty, 0, nd)
	return ty


func _binary(nd: Dictionary) -> int:
	var op: String = nd.op
	if op == "&&" or op == "||":
		_cond(nd.l)
		var j1 := _emit(O.JZ if op == "&&" else O.JNZ, 0, 0, nd)
		_cond(nd.r)
		var j2 := _emit(O.JZ if op == "&&" else O.JNZ, 0, 0, nd)
		_emit(O.CONST, prog.const_index(1 if op == "&&" else 0), 0, nd)
		var e := _emit(O.JMP, 0, 0, nd)
		prog.patch(j1)
		prog.patch(j2)
		_emit(O.CONST, prog.const_index(0 if op == "&&" else 1), 0, nd)
		prog.patch(e)
		return CT.BOOL
	var lt := _expr(nd.l)
	lt = _stringify_left(op, lt, nd)
	var rt := _expr(nd.r)
	return _binop(op, lt, rt, nd)


## char arrays take part in expressions as text
func _stringify_left(_op: String, lt: int, nd: Dictionary) -> int:
	if lt == CT.arr(CT.CHAR):
		_emit(O.BUF2STR, 0, 0, nd)
		return CT.CSTR
	return lt


## Emits the operator for two operands that are already on the stack.
func _binop(op: String, lt: int, rt: int, nd: Dictionary) -> int:
	if rt == CT.arr(CT.CHAR):
		_emit(O.BUF2STR, 0, 0, nd)
		rt = CT.CSTR
	var ls := lt == CT.STR or lt == CT.CSTR
	var rs := rt == CT.STR or rt == CT.CSTR
	if ls or rs:
		if op == "+":
			if lt != CT.STR and rt != CT.STR:
				if ls and rs:
					_err(nd, "Two text constants cannot be added; convert one with String(\"...\")")
				else:
					_err(nd, "Cannot add %s and %s; wrap the text in String(...)" % [CT.label(lt), CT.label(rt)])
				return CT.STR
			if not rs:
				_emit(O.TOSTR, rt, 0, nd)
			elif not ls:
				_emit(O.SWAP, 0, 0, nd)
				_emit(O.TOSTR, lt, 0, nd)
				_emit(O.SWAP, 0, 0, nd)
			_emit(O.ADD, 0, 0, nd)
			return CT.STR
		if op in ["==", "!=", "<", ">", "<=", ">="] and ls and rs:
			if lt == CT.CSTR and rt == CT.CSTR:
				_warn(nd, "Comparing const char* with '%s' compares addresses, not text; use strcmp() or String" % op)
				_emit(O.POP, 0, 0, nd)
				_emit(O.POP, 0, 0, nd)
				_emit(O.CONST, prog.const_index(1 if op == "!=" else 0), 0, nd)
				return CT.BOOL
			_emit(BIN_OPS[op], 0, 0, nd)
			return CT.BOOL
		_err(nd, "Operator '%s' cannot combine %s and %s" % [op, CT.label(lt), CT.label(rt)])
		return int_t
	if not CT.is_num(lt) or not CT.is_num(rt):
		_err(nd, "Operator '%s' cannot combine %s and %s" % [op, CT.label(lt), CT.label(rt)])
		return int_t
	var ty := _common(lt, rt)
	match op:
		"==", "!=", "<", ">", "<=", ">=":
			_emit(BIN_OPS[op], 0, 0, nd)
			return CT.BOOL
		"/":
			_emit(O.DIVF if ty == CT.F32 else O.DIVI, 0, 0, nd)
		"%":
			if ty == CT.F32:
				_err(nd, "Operator '%' needs integers")
			_emit(O.MODI, 0, 0, nd)
			return ty
		"&", "|", "^", "<<", ">>":
			if ty == CT.F32:
				_err(nd, "Operator '%s' needs integers" % op)
			if op == "<<" or op == ">>":
				ty = _promote(lt)
			_emit(BIN_OPS[op], 0, 0, nd)
		_:
			_emit(BIN_OPS[op], 0, 0, nd)
	if ty != CT.F32 and op != ">>":
		_emit(O.WRAP, ty, 0, nd)
	return ty


func _assign(nd: Dictionary, want: bool) -> int:
	var l: Dictionary = nd.l
	var op: String = String(nd.op).trim_suffix("=")
	if l.n == "id":
		var s := _lookup(l.v)
		if s.is_empty():
			if _consts.has(l.v):
				_err(l, "'%s' is constant and cannot be changed" % l.v)
			else:
				_err(l, "'%s' was not declared in this scope%s" % [l.v, _suggest(l.v)])
			_expr(nd.r)
			if not want:
				_emit(O.POP, 0, 0, nd)
			return int_t
		if s.const:
			_err(l, "'%s' is constant and cannot be changed" % l.v)
		if CT.base(s.type) == CT.ARR:
			_err(l, "An array cannot be assigned as a whole; use strcpy-style loops or index it")
		if op != "":
			_load(s, nd)
			var rt := _expr(nd.r)
			_convert(_binop(op, s.type, rt, nd), s.type, nd)
		else:
			_convert(_expr(nd.r), s.type, nd.r)
		if want:
			_emit(O.DUP, 0, 0, nd)
		_store(s, nd)
		return s.type
	if l.n == "index":
		var at := _expr(l.a)
		if CT.base(at) != CT.ARR:
			_err(l, "'[]' assignment needs an array, not %s" % CT.label(at))
			return int_t
		_index_value(l)
		var elem := CT.sub(at)
		if op != "":
			_emit(O.DUP2, 0, 0, nd)
			_emit(O.AIDX, 0, 0, nd)
			var rt := _expr(nd.r)
			_convert(_binop(op, elem, rt, nd), elem, nd)
		else:
			_convert(_expr(nd.r), elem, nd.r)
		_emit(O.ASTORE, 1 if want else 0, 0, nd)
		return elem
	_err(l, "The left side of '=' must be a variable or array element")
	_expr(nd.r)
	if not want:
		_emit(O.POP, 0, 0, nd)
	return int_t


func _incdec(nd: Dictionary, want: bool) -> int:
	var delta := 1 if nd.op == "++" else -1
	var l: Dictionary = nd.e
	if l.n == "id":
		var s := _lookup(l.v)
		if s.is_empty() or s.const or not CT.is_num(s.type):
			_err(l, "'%s' cannot be modified with %s%s" % [l.v, nd.op, "" if not s.is_empty() else _suggest(l.v)])
			if want:
				_emit(O.CONST, prog.const_index(0), 0, nd)
			return int_t
		if want and nd.n == "post":
			_load(s, nd)
		_emit(O.INCL if s.kind == "l" else O.INCG, s.idx, ((delta + 1) << 8) | s.type, nd)
		if want and nd.n == "pre":
			_load(s, nd)
		return s.type
	if l.n == "index":
		var one := {"n": "num", "v": 1, "suffix": "", "line": nd.line, "col": nd.col}
		if want and nd.n == "post":
			_warn(nd, "The value of a post-increment on an array element is the new value in this compiler")
		return _assign({"n": "assign", "op": "+=" if delta > 0 else "-=", "l": l, "r": one, "line": nd.line, "col": nd.col}, want)
	_err(l, "'%s' needs a variable" % nd.op)
	if want:
		_emit(O.CONST, prog.const_index(0), 0, nd)
	return int_t


func _cast(nd: Dictionary) -> int:
	var ty: int = nd.type
	if ty == CT.STR:
		var ft := _expr(nd.e)
		if ft == CT.arr(CT.CHAR) or ft == CT.arr(CT.U8):
			_emit(O.BUF2STR, 0, 0, nd)
		elif CT.is_num(ft):
			if nd.has("extra"):
				_expr(nd.extra)
				_emit(O.TOSTR, ft, 1, nd)
			else:
				_emit(O.TOSTR, ft, 0, nd)
		elif not ft in [CT.STR, CT.CSTR]:
			_err(nd, "Cannot convert %s to String" % CT.label(ft))
		return CT.STR
	var from := _expr(nd.e)
	if ty == CT.CSTR and from in [CT.CSTR, CT.arr(CT.CHAR), CT.arr(CT.U8)]:
		if from != CT.CSTR:
			_emit(O.BUF2STR, 0, 0, nd)
		return CT.CSTR
	if CT.base(ty) == CT.ARR and CT.base(from) in [CT.ARR, CT.CSTR]:
		return from
	if not CT.is_num(from) or not CT.is_num(ty):
		_err(nd, "Cannot cast %s to %s" % [CT.label(from), CT.label(ty)])
		return ty
	_emit(O.WRAP, ty, 0, nd)
	return ty


func _index_value(nd: Dictionary) -> void:
	var it := _expr(nd.i)
	if not CT.is_int(it):
		_err(nd.i, "An array index must be an integer, not %s" % CT.label(it))


func _index(nd: Dictionary) -> int:
	var at := _expr(nd.a)
	_index_value(nd)
	_emit(O.AIDX, 0, 0, nd)
	if CT.base(at) == CT.ARR:
		return CT.sub(at)
	if at == CT.STR or at == CT.CSTR:
		return CT.CHAR
	_err(nd, "%s cannot be indexed" % CT.label(at))
	return int_t


func _member(nd: Dictionary) -> int:
	var ot := _expr(nd.o)
	if CT.base(ot) == CT.OBJ:
		var cls: String = ArduinoLib.CLASS_NAMES[CT.sub(ot)]
		var props: Dictionary = ArduinoLib.PROPS.get(cls, {})
		if props.has(nd.name):
			_emit(O.PROP, prog.const_index(nd.name), 0, nd)
			return props[nd.name]
		if ArduinoLib.METHODS.get(cls, {}).has(nd.name):
			_err(nd, "'%s.%s' is a function; add parentheses ()" % [cls, nd.name])
		else:
			_err(nd, "'%s' has no member named '%s'" % [cls, nd.name])
	else:
		_err(nd, "%s has no member named '%s'" % [CT.label(ot), nd.name])
	return int_t


func _count_text(sig: Array) -> String:
	if sig[0] == sig[1]:
		return "%d argument%s" % [sig[0], "" if sig[0] == 1 else "s"]
	return "%d to %d arguments" % [sig[0], sig[1]]


func _push_args(args: Array, sig: String, fname: String, _nd: Dictionary) -> void:
	for k in args.size():
		var arg: Dictionary = args[k]
		var want := sig[k] if k < sig.length() else "a"
		var ty := _expr(arg)
		match want:
			"i":
				if not CT.is_num(ty):
					_err(arg, "Argument %d of %s() must be a number, not %s" % [k + 1, fname, CT.label(ty)])
				elif ty == CT.F32:
					_emit(O.WRAP, CT.I32, 0, arg)
			"f":
				if not CT.is_num(ty):
					_err(arg, "Argument %d of %s() must be a number, not %s" % [k + 1, fname, CT.label(ty)])
				elif ty != CT.F32:
					_emit(O.WRAP, CT.F32, 0, arg)
			"s":
				if ty == CT.STR:
					_err(arg, "Argument %d of %s() must be const char*; add .c_str() to the String" % [k + 1, fname])
				elif CT.is_num(ty) and arg.n == "num" and arg.v == 0:
					pass
				else:
					_convert(ty, CT.CSTR, arg)
			"S":
				if ty != CT.STR:
					_convert(ty, CT.CSTR, arg)
			"a":
				if ty == CT.CHAR:
					_emit(O.CHR, 0, 0, arg)
				elif ty == CT.arr(CT.CHAR):
					_emit(O.BUF2STR, 0, 0, arg)
				elif ty == CT.VOID or CT.base(ty) in [CT.ARR, CT.OBJ, CT.FUNC]:
					_err(arg, "%s() cannot use a value of type %s" % [fname, CT.label(ty)])
			"F":
				if ty != CT.FUNC:
					_err(arg, "Argument %d of %s() must be the name of a function" % [k + 1, fname])
			"x":
				if CT.base(ty) != CT.ARR:
					_err(arg, "Argument %d of %s() must be a char array" % [k + 1, fname])
			"o":
				if CT.base(ty) != CT.OBJ and not (CT.is_num(ty) and arg.n == "num"):
					_err(arg, "Argument %d of %s() must be an object" % [k + 1, fname])


func _call(nd: Dictionary) -> int:
	var f: Dictionary = nd.f
	var args: Array = nd.args
	if f.n == "member":
		return _method_call(nd, f, args)
	if f.n != "id":
		_err(nd, "This expression cannot be called")
		return int_t
	var nm: String = f.v
	match nm:
		"sizeof":
			return _sizeof(nd, args)
		"min", "max", "abs", "constrain":
			return _generic_math(nd, nm, args)
	if _funcs.has(nm):
		var fn: Dictionary = prog.functions[_funcs[nm]]
		if args.size() != fn.params.size():
			_err(nd, "%s() expects %d argument%s but got %d" % [nm, fn.params.size(), "" if fn.params.size() == 1 else "s", args.size()])
			return fn.ret
		for k in args.size():
			_convert_arg(_expr(args[k]), fn.params[k].type, args[k])
		_emit(O.CALL, _funcs[nm], args.size(), nd)
		return fn.ret
	if ArduinoLib.FUNCS.has(nm):
		var sig: Array = ArduinoLib.FUNCS[nm]
		if nm in ArduinoLib.ESP_ONLY and int_t == CT.I16:
			_err(nd, "%s() exists only on ESP32 boards" % nm)
		if args.size() < sig[0] or args.size() > sig[1]:
			_err(nd, "%s() expects %s but got %d" % [nm, _count_text(sig), args.size()])
			return sig[2]
		_push_args(args, sig[3], nm, nd)
		_emit(O.NATIVE, prog.native_index(nm), args.size(), nd)
		return int_t if sig[2] == CT.I16 else sig[2]
	if not _lookup(nm).is_empty():
		_err(nd, "'%s' is a variable, not a function" % nm)
	else:
		_err(f, "'%s' was not declared in this scope%s" % [nm, _suggest(nm)])
	return int_t


func _convert_arg(from: int, to: int, nd: Dictionary) -> void:
	if CT.base(to) == CT.ARR and CT.base(from) == CT.ARR:
		if CT.sub(to) != CT.sub(from):
			_err(nd, "Array type mismatch: %s instead of %s" % [CT.label(from), CT.label(to)])
		return
	_convert(from, to, nd)


func _method_call(nd: Dictionary, f: Dictionary, args: Array) -> int:
	var nm: String = f.name
	var ot := _expr(f.o)
	if CT.base(ot) == CT.OBJ:
		var cls: String = ArduinoLib.CLASS_NAMES[CT.sub(ot)]
		var table: Dictionary = ArduinoLib.METHODS.get(cls, {})
		if not table.has(nm):
			var best := ""
			for m: String in table:
				if m.to_lower().similarity(nm.to_lower()) > 0.6:
					best = ". Did you mean '%s'?" % m
			_err(nd, "%s has no function '%s'%s" % [cls, nm, best])
			return int_t
		var sig: Array = table[nm]
		if args.size() < sig[0] or args.size() > sig[1]:
			_err(nd, "%s.%s() expects %s but got %d" % [cls, nm, _count_text(sig), args.size()])
			return sig[2]
		_push_args(args, sig[3], nm, nd)
		_emit(O.METHOD, prog.const_index(nm), args.size(), nd)
		return int_t if sig[2] == CT.I16 else sig[2]
	if ot == CT.STR:
		if not ArduinoLib.STRING_METHODS.has(nm):
			_err(nd, "String has no function '%s'" % nm)
			return int_t
		var sig: Array = ArduinoLib.STRING_METHODS[nm]
		if args.size() < sig[0] or args.size() > sig[1]:
			_err(nd, "String.%s() expects %s but got %d" % [nm, _count_text(sig), args.size()])
			return sig[2]
		_push_args(args, sig[3], nm, nd)
		_emit(O.METHOD, prog.const_index(nm), args.size(), nd)
		if nm in ArduinoLib.STRING_MUTATORS:
			var s := _lookup(f.o.v) if f.o.n == "id" else {}
			if s.is_empty():
				_err(nd, "%s() changes the String and needs a String variable" % nm)
			else:
				_store(s, nd)
				_emit(O.CONST, prog.const_index(0), 0, nd)
			return CT.VOID
		return int_t if sig[2] == CT.I16 else sig[2]
	_err(nd, "%s has no member function '%s'" % [CT.label(ot), nm])
	return int_t


func _generic_math(nd: Dictionary, nm: String, args: Array) -> int:
	var need := {"min": 2, "max": 2, "abs": 1, "constrain": 3}
	if args.size() != need[nm]:
		_err(nd, "%s() expects %d argument%s but got %d" % [nm, need[nm], "" if need[nm] == 1 else "s", args.size()])
		return int_t
	var ty := CT.BOOL
	for k in args.size():
		var t := _expr(args[k])
		if not CT.is_num(t):
			_err(args[k], "%s() needs numbers, not %s" % [nm, CT.label(t)])
			t = int_t
		ty = _common(ty, t)
	_emit(O.NATIVE, prog.native_index(nm), args.size(), nd)
	_emit(O.WRAP, ty, 0, nd)
	return ty


func _sizeof(nd: Dictionary, args: Array) -> int:
	var v := 0
	if args.size() == 1:
		var e: Dictionary = args[0]
		if e.n == "id":
			var s := _lookup(e.v)
			if not s.is_empty():
				v = int(s.dim) * CT.size_of(CT.sub(s.type)) if CT.base(s.type) == CT.ARR else CT.size_of(s.type)
			elif _consts.has(e.v):
				v = CT.size_of(_consts[e.v][1])
		elif e.n == "index" and e.a.n == "id":
			var s := _lookup(e.a.v)
			if not s.is_empty():
				v = CT.size_of(CT.sub(s.type))
	if v == 0:
		_err(nd, "sizeof() is supported for variables and arrays only")
	_emit(O.CONST, prog.const_index(v), 0, nd)
	return uint_t
