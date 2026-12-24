class_name PyCompiler
extends RefCounted
## Compiler for the MicroPython-inspired subset (docs/PROGRAMMING.md).
## Tokenizer with indentation, recursive-descent parser and code generator for
## the same virtual machine that runs Arduino sketches.

const O := VmProgram.Op
const KEYWORDS := ["and", "or", "not", "in", "is", "if", "elif", "else", "while", "for", "def", "return", "break", "continue", "pass", "import", "from", "as",
	"global", "True", "False", "None", "try", "except", "raise", "class", "lambda", "with", "yield", "async", "await", "del", "assert", "nonlocal", "finally"]
const UNSUPPORTED := ["class", "lambda", "with", "yield", "async", "await", "del", "assert", "nonlocal", "finally"]
const OPS := ["**=", "//=", "<<=", ">>=", "==", "!=", "<=", ">=", "+=", "-=", "*=", "/=", "%=", "|=", "&=", "^=", "**", "//", "<<", ">>", "->",
	"+", "-", "*", "/", "%", "=", "<", ">", "(", ")", "[", "]", "{", "}", ",", ":", ".", "|", "&", "^", "~", "@", ";"]
const BUILTINS := {"print": [0, 9], "len": [1, 1], "str": [0, 1], "int": [1, 2], "float": [1, 1], "bool": [1, 1], "abs": [1, 1], "round": [1, 2], "min": [1, 9], "max": [1, 9],
	"sum": [1, 1], "range": [1, 3], "list": [0, 1], "type": [1, 1], "chr": [1, 1], "ord": [1, 1]}
## module.function -> native
const MODULE_FUNCS := {"time.sleep": "py_sleep", "time.sleep_ms": "py_sleep_ms", "time.sleep_us": "py_sleep_us", "time.ticks_ms": "py_ticks_ms", "time.ticks_us": "py_ticks_us",
	"time.ticks_diff": "py_ticks_diff", "time.time": "py_time", "random.randint": "py_randint", "math.sqrt": "py_sqrt"}
const MODULE_CLASSES := {"machine.Pin": "py.Pin", "machine.ADC": "py.ADC", "machine.PWM": "py.PWM", "dht.DHT11": "py.DHT11", "dht.DHT22": "py.DHT22", "network.WLAN": "py.WLAN",
	"umqtt.simple.MQTTClient": "py.MQTTClient", "umqtt.robust.MQTTClient": "py.MQTTClient"}
const MODULE_CONSTS := {"network.STA_IF": 0, "network.AP_IF": 1, "network.STAT_GOT_IP": 3, "math.pi": 3.14159265358979}
const CLASS_CONSTS := {"py.Pin.IN": 0, "py.Pin.OUT": 1, "py.Pin.PULL_DOWN": 1, "py.Pin.PULL_UP": 2, "py.ADC.ATTN_11DB": 3, "py.ADC.ATTN_0DB": 0, "py.ADC.WIDTH_12BIT": 3}
const MODULES := ["time", "utime", "machine", "dht", "network", "umqtt.simple", "umqtt.robust", "random", "math"]
const CMP := {"==": O.EQ, "!=": O.NE, "<": O.LT, ">": O.GT, "<=": O.LE, ">=": O.GE}
const ARITH := {"+": O.ADD, "-": O.SUB, "*": O.MUL, "/": O.DIVF, "//": O.DIVI, "%": O.MODI, "<<": O.SHL, ">>": O.SHR, "&": O.BAND, "|": O.BOR, "^": O.BXOR, "**": O.INCL}

var errors: Array[Dictionary] = []
var file := "main.py"
var toks: Array = []
var p := 0
var prog: VmProgram
var _modules := {}            ## alias -> module path
var _symbols := {}            ## alias -> "module.name"
var _funcs := {}
var _globals := {}
var _fn: Dictionary = {}      ## current function compile state
var _loops: Array = []
var _stop := false


static func build(source: String, fname := "main.py") -> Dictionary:
	var c := PyCompiler.new()
	c.file = fname
	c._tokenize(source)
	if c.errors.is_empty():
		var body := c._parse_all()
		if c.errors.is_empty():
			c._generate(body)
	var ok := c.errors.is_empty()
	return {"ok": ok, "program": c.prog if ok else null, "errors": c.errors, "warnings": []}


func _err(line: int, col: int, msg: String) -> void:
	if errors.size() < 10 and not _stop:
		errors.append({"file": file, "line": line, "col": col, "msg": msg})


# --- tokenizer --------------------------------------------------------------

func _tokenize(src: String) -> void:
	var indents: Array[int] = [0]
	var depth := 0
	var lines := src.split("\n")
	for ln in lines.size():
		var s := lines[ln].replace("\t", "    ").trim_suffix("\r")
		var i := 0
		if depth == 0:
			while i < s.length() and s[i] == " ":
				i += 1
			if i >= s.length() or s[i] == "#":
				continue
			if i > indents[-1]:
				indents.append(i)
				toks.append({"t": "indent", "v": "", "line": ln + 1, "col": 1})
			else:
				while i < indents[-1]:
					indents.pop_back()
					toks.append({"t": "dedent", "v": "", "line": ln + 1, "col": 1})
				if i != indents[-1]:
					_err(ln + 1, 1, "IndentationError: unindent does not match any outer indentation level")
					return
		while i < s.length():
			var c := s[i]
			var col := i + 1
			if c == " ":
				i += 1
				continue
			if c == "#":
				break
			var cu := s.unicode_at(i)
			var is_f := (c == "f" or c == "b" or c == "r") and i + 1 < s.length() and s[i + 1] in ["\"", "'"]
			if c == "\"" or c == "'" or is_f:
				var fstr := c == "f"
				if is_f:
					i += 1
				var q := s[i]
				if s.substr(i, 3) == q.repeat(3):
					_err(ln + 1, col, "Triple-quoted strings are not supported")
					return
				var r := _read_string(s, i + 1, q)
				if r[1] < 0:
					_err(ln + 1, col, "SyntaxError: unterminated string")
					return
				toks.append({"t": "fstr" if fstr else "str", "v": r[0], "line": ln + 1, "col": col})
				i = r[1]
				continue
			if CLexer._is_alpha(cu):
				var st := i
				while i < s.length() and (CLexer._is_alpha(s.unicode_at(i)) or CLexer._is_digit(s.unicode_at(i))):
					i += 1
				var w := s.substr(st, i - st)
				toks.append({"t": "kw" if w in KEYWORDS else "id", "v": w, "line": ln + 1, "col": col})
				continue
			if CLexer._is_digit(cu) or (c == "." and i + 1 < s.length() and CLexer._is_digit(s.unicode_at(i + 1))):
				var st := i
				var v: Variant
				if s.substr(i, 2).to_lower() == "0x":
					i += 2
					while i < s.length() and s[i].is_valid_hex_number():
						i += 1
					v = s.substr(st, i - st).hex_to_int()
				else:
					while i < s.length() and (CLexer._is_digit(s.unicode_at(i)) or s[i] in [".", "_"] or (s[i] in ["e", "E"]) or (s[i] == "-" and s[i - 1] in ["e", "E"])):
						i += 1
					var txt := s.substr(st, i - st).replace("_", "")
					v = txt.to_float() if txt.contains(".") or txt.to_lower().contains("e") else txt.to_int()
				toks.append({"t": "num", "v": v, "line": ln + 1, "col": col})
				continue
			var op := ""
			for o: String in OPS:
				if s.substr(i, o.length()) == o:
					op = o
					break
			if op == "":
				_err(ln + 1, col, "SyntaxError: invalid character '%s'" % c)
				return
			if op in ["(", "[", "{"]:
				depth += 1
			elif op in [")", "]", "}"]:
				depth = maxi(depth - 1, 0)
			toks.append({"t": "op", "v": op, "line": ln + 1, "col": col})
			i += op.length()
		if depth == 0:
			toks.append({"t": "nl", "v": "", "line": ln + 1, "col": s.length() + 1})
	while indents.size() > 1:
		indents.pop_back()
		toks.append({"t": "dedent", "v": "", "line": lines.size(), "col": 1})
	toks.append({"t": "eof", "v": "", "line": lines.size(), "col": 1})
	if depth > 0:
		_err(lines.size(), 1, "SyntaxError: a bracket was never closed")


func _read_string(s: String, i: int, q: String) -> Array:
	var out := ""
	while i < s.length():
		if s[i] == q:
			return [out, i + 1]
		if s[i] == "\\" and i + 1 < s.length():
			i += 1
			match s[i]:
				"n": out += "\n"
				"t": out += "\t"
				"r": out += "\r"
				_: out += s[i]
		else:
			out += s[i]
		i += 1
	return [out, -1]


# --- parser -----------------------------------------------------------------

func _tok() -> Dictionary:
	return toks[p]


func _next() -> Dictionary:
	var t: Dictionary = toks[p]
	if p < toks.size() - 1:
		p += 1
	return t


func _is(v: String) -> bool:
	return toks[p].t in ["op", "kw"] and toks[p].v == v


func _accept(v: String) -> bool:
	if _is(v):
		_next()
		return true
	return false


func _fail(msg: String) -> void:
	_err(_tok().line, _tok().col, msg)
	_stop = true


func _expect(v: String) -> void:
	if not _accept(v):
		var f: String = {"nl": "end of line", "eof": "end of file", "indent": "indentation", "dedent": "end of block"}.get(_tok().t, "'%s'" % str(_tok().v))
		_fail("SyntaxError: expected '%s' but found %s" % [v, f])


func _nd(n: String) -> Dictionary:
	return {"n": n, "line": _tok().line, "col": _tok().col}


func _parse_all() -> Array:
	var body := []
	while _tok().t != "eof" and not _stop:
		if _tok().t == "indent":
			_fail("IndentationError: unexpected indent")
			break
		_stmt(body)
	return body


func _suite() -> Array:
	_expect(":")
	var body := []
	if _stop:
		return body
	if _tok().t != "nl":
		_simple(body)
		return body
	_next()
	if _tok().t != "indent":
		_fail("IndentationError: expected an indented block")
		return body
	_next()
	while _tok().t != "dedent" and _tok().t != "eof" and not _stop:
		_stmt(body)
	if _tok().t == "dedent":
		_next()
	return body


func _stmt(out: Array) -> void:
	var t := _tok()
	if t.t == "nl":
		_next()
		return
	if t.t == "kw":
		if t.v in UNSUPPORTED:
			_fail("'%s' is not supported by this MicroPython subset" % t.v)
			return
		match t.v:
			"if":
				out.append(_if())
				return
			"while":
				var nd := _nd("while")
				_next()
				nd["cond"] = _expr()
				nd["body"] = _suite()
				out.append(nd)
				return
			"for":
				var nd := _nd("for")
				_next()
				nd["target"] = _targets()
				_expect("in")
				nd["iter"] = _expr()
				nd["body"] = _suite()
				out.append(nd)
				return
			"def":
				out.append(_def())
				return
			"try":
				var nd := _nd("try")
				_next()
				nd["body"] = _suite()
				if not _is("except"):
					_fail("SyntaxError: expected 'except' block")
					return
				_next()
				nd["as"] = ""
				if not _is(":"):
					_accept("(")
					while _tok().t == "id":
						_next()
						_accept(",")
					_accept(")")
					if _accept("as"):
						nd["as"] = _next().v
				nd["handler"] = _suite()
				out.append(nd)
				return
	_simple(out)


func _targets() -> Array:
	var out := []
	while _tok().t == "id":
		out.append(_next().v)
		if not _accept(","):
			break
	if out.is_empty():
		_fail("SyntaxError: expected a variable name")
	return out


func _if() -> Dictionary:
	var nd := _nd("if")
	_next()
	nd["cond"] = _expr()
	nd["then"] = _suite()
	nd["else"] = []
	if _is("elif"):
		nd["else"] = [_if()]
	elif _accept("else"):
		nd["else"] = _suite()
	return nd


func _def() -> Dictionary:
	var nd := _nd("def")
	_next()
	nd["name"] = str(_next().v)
	nd["params"] = []
	nd["defaults"] = []
	nd["required"] = 0
	_expect("(")
	while _tok().t == "id" and not _stop:
		nd.params.append(_next().v)
		if _accept("="):
			var d := _expr()
			if d.n == "un" and d.e.n == "const":
				d = {"n": "const", "v": -d.e.v}
			if d.n != "const":
				_fail("Default values must be constants")
			nd.defaults.append(d.get("v"))
		else:
			nd.defaults.append(null)
			nd.required = nd.params.size()
		if not _accept(","):
			break
	_expect(")")
	nd["body"] = _suite()
	return nd


func _simple(out: Array) -> void:
	while not _stop:
		var t := _tok()
		var nd := _nd("")
		if t.t == "kw" and t.v in ["pass", "break", "continue", "return", "global", "import", "from", "raise"]:
			_next()
			nd.n = t.v
			match t.v:
				"return":
					nd["value"] = null if _tok().t == "nl" else _expr_list()
				"raise":
					nd["value"] = null if _tok().t == "nl" else _expr()
				"global":
					nd["names"] = _targets()
				"import":
					nd["mods"] = []
					while not _stop:
						var m := _dotted()
						nd.mods.append([m, str(_next().v) if _accept("as") else m])
						if not _accept(","):
							break
				"from":
					nd["mod"] = _dotted()
					_expect("import")
					nd["names"] = []
					if _is("*"):
						_fail("'from x import *' is not supported, list the names")
						return
					while _tok().t == "id":
						var nm: String = _next().v
						nd.names.append([nm, str(_next().v) if _accept("as") else nm])
						if not _accept(","):
							break
			out.append(nd)
		else:
			var e := _expr_list()
			var op := str(_tok().v)
			if _tok().t == "op" and op == "=":
				var chain := [e]
				var val: Dictionary = {}
				while _accept("="):
					val = _expr_list()
					chain.append(val)
				chain.pop_back()
				nd.n = "assign"
				nd["targets"] = chain
				nd["value"] = val
			elif _tok().t == "op" and op.length() >= 2 and op.ends_with("=") and ARITH.has(op.trim_suffix("=")):
				_next()
				nd.n = "aug"
				nd["op"] = op.trim_suffix("=")
				nd["target"] = e
				nd["value"] = _expr_list()
			else:
				nd.n = "expr"
				nd["e"] = e
			out.append(nd)
		if _accept(";"):
			continue
		if _tok().t == "nl":
			_next()
		elif _tok().t != "eof" and _tok().t != "dedent" and not _stop:
			_fail("SyntaxError: unexpected '%s'" % str(_tok().v))
		return


func _dotted() -> String:
	var s := str(_next().v)
	while _accept("."):
		s += "." + str(_next().v)
	return s


func _expr_list() -> Dictionary:
	var e := _expr()
	if _is(","):
		var nd := _nd("list")
		nd["items"] = [e]
		while _accept(","):
			if _tok().t in ["nl", "eof"] or _is("="):
				break
			nd.items.append(_expr())
		return nd
	return e


func _expr() -> Dictionary:
	var e := _or()
	if _is("if"):
		var nd := _nd("cond")
		_next()
		nd["a"] = e
		nd["c"] = _or()
		_expect("else")
		nd["b"] = _expr()
		return nd
	return e


func _or() -> Dictionary:
	var l := _and()
	while _is("or") and not _stop:
		var nd := _nd("or")
		_next()
		nd["l"] = l
		nd["r"] = _and()
		l = nd
	return l


func _and() -> Dictionary:
	var l := _not()
	while _is("and") and not _stop:
		var nd := _nd("and")
		_next()
		nd["l"] = l
		nd["r"] = _not()
		l = nd
	return l


func _not() -> Dictionary:
	if _is("not"):
		var nd := _nd("un")
		_next()
		nd["op"] = "not"
		nd["e"] = _not()
		return nd
	return _cmp()


func _cmp() -> Dictionary:
	var l := _arith(0)
	while not _stop:
		var nd := _nd("cmp")
		var t := _tok()
		if t.t == "op" and CMP.has(t.v):
			_next()
			nd["op"] = t.v
		elif _is("in"):
			_next()
			nd["op"] = "in"
		elif _is("not") and toks[p + 1].v == "in":
			_next()
			_next()
			nd["op"] = "not in"
		elif _is("is"):
			_next()
			nd["op"] = "!=" if _accept("not") else "=="
		else:
			return l
		nd["l"] = l
		nd["r"] = _arith(0)
		l = nd
	return l


const LEVELS := [["|"], ["^"], ["&"], ["<<", ">>"], ["+", "-"], ["*", "/", "//", "%"]]


func _arith(lv: int) -> Dictionary:
	if lv >= LEVELS.size():
		return _unary()
	var l := _arith(lv + 1)
	while _tok().t == "op" and _tok().v in LEVELS[lv] and not _stop:
		var nd := _nd("bin")
		nd["op"] = _next().v
		nd["l"] = l
		nd["r"] = _arith(lv + 1)
		l = nd
	return l


func _unary() -> Dictionary:
	if _tok().t == "op" and _tok().v in ["-", "+", "~"]:
		var nd := _nd("un")
		nd["op"] = _next().v
		nd["e"] = _unary()
		if nd.op == "-" and nd.e.n == "const" and (nd.e.v is int or nd.e.v is float):
			return {"n": "const", "v": -nd.e.v, "line": nd.line, "col": nd.col}
		return nd
	var b := _postfix()
	if _is("**"):
		var nd := _nd("bin")
		_next()
		nd["op"] = "**"
		nd["l"] = b
		nd["r"] = _unary()
		return nd
	return b


func _postfix() -> Dictionary:
	var e := _atom()
	while not _stop:
		if _is("("):
			var nd := _nd("call")
			_next()
			nd["f"] = e
			nd["args"] = []
			nd["kw"] = []
			while not _is(")") and not _stop:
				if _tok().t == "id" and toks[p + 1].t == "op" and toks[p + 1].v == "=":
					var k: String = _next().v
					_next()
					nd.kw.append([k, _expr()])
				else:
					nd.args.append(_expr())
				if not _accept(","):
					break
			_expect(")")
			e = nd
		elif _is("["):
			var nd := _nd("index")
			_next()
			nd["o"] = e
			var from: Variant = null if _is(":") else _expr()
			if _accept(":"):
				nd.n = "slice"
				nd["from"] = from
				nd["to"] = null if _is("]") else _expr()
			else:
				nd["i"] = from
			_expect("]")
			e = nd
		elif _is("."):
			var nd := _nd("attr")
			_next()
			nd["o"] = e
			nd["name"] = str(_next().v)
			e = nd
		else:
			break
	return e


func _atom() -> Dictionary:
	var t := _tok()
	var nd := _nd("const")
	match t.t:
		"num", "str":
			_next()
			nd["v"] = t.v
			while _tok().t == "str" and t.t == "str":
				nd.v += str(_next().v)
			return nd
		"fstr":
			_next()
			return _fstring(t)
		"id":
			_next()
			nd.n = "name"
			nd["v"] = t.v
			return nd
		"kw":
			if t.v in ["True", "False", "None"]:
				_next()
				nd["v"] = {"True": true, "False": false, "None": null}[t.v]
				return nd
	if _accept("("):
		if _accept(")"):
			return {"n": "list", "items": [], "line": t.line, "col": t.col}
		var e := _expr_list()
		_expect(")")
		return e
	if _accept("["):
		nd.n = "list"
		nd["items"] = []
		while not _is("]") and not _stop:
			nd.items.append(_expr())
			if _is("for"):
				_fail("List comprehensions are not supported, use a for loop with append()")
				return nd
			if not _accept(","):
				break
		_expect("]")
		return nd
	if _accept("{"):
		nd.n = "dict"
		nd["items"] = []
		while not _is("}") and not _stop:
			var k := _expr()
			_expect(":")
			nd.items.append([k, _expr()])
			if not _accept(","):
				break
		_expect("}")
		return nd
	if t.t == "kw" and t.v in UNSUPPORTED:
		_fail("'%s' is not supported by this MicroPython subset" % t.v)
	else:
		_fail("SyntaxError: invalid syntax near %s" % ("end of line" if t.t == "nl" else "'%s'" % str(t.v)))
	return nd


## Parses f"text {expr:spec}" into literal and expression parts.
func _fstring(t: Dictionary) -> Dictionary:
	var s: String = t.v
	var nd := {"n": "fstr", "parts": [], "line": t.line, "col": t.col}
	var lit := ""
	var i := 0
	while i < s.length():
		if s[i] == "{" and s.substr(i, 2) != "{{":
			var e := s.find("}", i)
			if e < 0:
				_err(t.line, t.col, "SyntaxError: f-string: expecting '}'")
				return nd
			nd.parts.append(lit)
			lit = ""
			var body := s.substr(i + 1, e - i - 1)
			var spec := ""
			var ck := body.rfind(":")
			if ck > 0 and not body.substr(ck).contains("]"):
				spec = body.substr(ck + 1)
				body = body.substr(0, ck)
			var sub := PyCompiler.new()
			sub._tokenize(body.strip_edges())
			var ex := {}
			if sub.errors.is_empty():
				ex = sub._expr()
			if not sub.errors.is_empty():
				_err(t.line, t.col, "f-string: " + sub.errors[0].msg)
				return nd
			_reline(ex, t.line)
			nd.parts.append([ex, spec])
			i = e + 1
		else:
			if s.substr(i, 2) in ["{{", "}}"]:
				i += 1
			lit += s[i]
			i += 1
	nd.parts.append(lit)
	return nd


func _reline(nd: Variant, line: int) -> void:
	if nd is Dictionary:
		if nd.has("line"):
			nd.line = line
		for k in nd:
			_reline(nd[k], line)
	elif nd is Array:
		for e in nd:
			_reline(e, line)


# --- code generation --------------------------------------------------------

func _e(op: int, a := 0, b := 0, nd: Dictionary = {}) -> int:
	return prog.emit(op, a, b, nd.get("line", 0))


func _const(v: Variant, nd: Dictionary) -> void:
	_e(O.CONST, prog.const_index(v), 0, nd)


func _generate(body: Array) -> void:
	prog = VmProgram.new()
	prog.language = "python"
	prog.file = file
	_collect_globals(body, true)
	var jm := _e(O.JMP)
	for s: Dictionary in body:
		if s.n == "def":
			_funcs[s.name] = prog.functions.size()
			prog.functions.append({"name": s.name, "entry": 0, "params": s.params, "defaults": s.defaults, "required": s.required, "locals": 0, "node": s})
	# imports first so that functions can use them
	for s: Dictionary in body:
		_scan_imports(s)
	for f: Dictionary in prog.functions:
		_function(f)
	prog.patch(jm)
	_fn = {}
	_body(body)
	_e(O.HALT)
	for f: Dictionary in prog.functions:
		f.erase("node")
	prog.ram_bytes = 16000 + prog.globals.size() * 16
	prog.flash_bytes = prog.ops.size() * 4


func _collect_globals(body: Array, top: bool) -> void:
	for s: Dictionary in body:
		match s.n:
			"assign":
				if top:
					for t: Dictionary in s.targets:
						_collect_target(t)
			"aug":
				if top and s.target.n == "name":
					_global(s.target.v)
			"for":
				if top:
					for nm: String in s.target:
						_global(nm)
				_collect_globals(s.body, top)
			"while":
				_collect_globals(s.body, top)
			"if":
				_collect_globals(s["then"], top)
				_collect_globals(s["else"], top)
			"try":
				_collect_globals(s.body, top)
				_collect_globals(s.handler, top)
				if top and s["as"] != "":
					_global(s["as"])
			"def":
				_collect_globals(s.body, false)
			"global":
				for nm: String in s.names:
					_global(nm)


func _collect_target(t: Dictionary) -> void:
	if t.n == "name":
		_global(t.v)
	elif t.n == "list":
		for i: Dictionary in t.items:
			_collect_target(i)


func _global(nm: String) -> int:
	if not _globals.has(nm):
		_globals[nm] = prog.globals.size()
		prog.globals.append(nm)
		prog.global_types.append(CT.DYN)
	return _globals[nm]


func _scan_imports(s: Dictionary) -> void:
	if s.n == "import":
		for m in s.mods:
			var path: String = m[0]
			if not path in MODULES:
				_err(s.line, s.col, "ImportError: no module named '%s'" % path)
				continue
			_modules[m[1]] = "time" if path == "utime" else path
	elif s.n == "from":
		var path: String = "time" if s.mod == "utime" else s.mod
		if not path in MODULES:
			_err(s.line, s.col, "ImportError: no module named '%s'" % path)
			return
		for nm in s.names:
			var full := path + "." + str(nm[0])
			if not (MODULE_FUNCS.has(full) or MODULE_CLASSES.has(full) or MODULE_CONSTS.has(full)):
				_err(s.line, s.col, "ImportError: cannot import name '%s' from '%s'" % [nm[0], path])
			_symbols[nm[1]] = full


func _function(f: Dictionary) -> void:
	var nd: Dictionary = f.node
	_fn = {"locals": {}, "globals": {}}
	for pn: String in nd.params:
		_fn.locals[pn] = _fn.locals.size()
	_collect_locals(nd.body)
	f.entry = prog.here()
	_loops = []
	_body(nd.body)
	_e(O.RET, 0, 0, nd)
	f.locals = _fn.locals.size()


func _collect_locals(body: Array) -> void:
	for s: Dictionary in body:
		if s.n == "global":
			for nm: String in s.names:
				_fn.globals[nm] = true
	for s: Dictionary in body:
		match s.n:
			"assign":
				for t: Dictionary in s.targets:
					_local_target(t)
			"aug":
				_local_target(s.target)
			"for":
				for nm: String in s.target:
					_local_target({"n": "name", "v": nm})
				_collect_locals(s.body)
			"while":
				_collect_locals(s.body)
			"if":
				_collect_locals(s["then"])
				_collect_locals(s["else"])
			"try":
				if s["as"] != "":
					_local_target({"n": "name", "v": s["as"]})
				_collect_locals(s.body)
				_collect_locals(s.handler)


func _local_target(t: Dictionary) -> void:
	if t.n == "name":
		if not _fn.globals.has(t.v) and not _fn.locals.has(t.v):
			_fn.locals[t.v] = _fn.locals.size()
	elif t.n == "list":
		for i: Dictionary in t.items:
			_local_target(i)


func _body(body: Array) -> void:
	for s: Dictionary in body:
		_gen_stmt(s)


func _store_name(nm: String, nd: Dictionary) -> void:
	if not _fn.is_empty() and _fn.locals.has(nm):
		_e(O.STOREL, _fn.locals[nm], 0, nd)
	else:
		_e(O.STOREG, _global(nm), 0, nd)


func _gen_stmt(s: Dictionary) -> void:
	match s.n:
		"pass", "import", "from", "global":
			if s.n in ["import", "from"] and not _fn.is_empty():
				_scan_imports(s)
		"def":
			if not _fn.is_empty():
				_err(s.line, s.col, "Nested functions are not supported")
		"expr":
			_gen(s.e)
			_e(O.POP, 0, 0, s)
		"assign":
			_gen(s.value)
			for k in s.targets.size():
				if k < s.targets.size() - 1:
					_e(O.DUP, 0, 0, s)
				_assign_to(s.targets[k], s)
		"aug":
			if s.target.n == "name":
				_gen(s.target)
				_gen(s.value)
				_e(O.DBIN, ARITH[s.op], 0, s)
				_store_name(s.target.v, s)
			elif s.target.n == "index":
				_gen(s.target.o)
				_gen(s.target.i)
				_e(O.DUP2, 0, 0, s)
				_e(O.DINDEX, 0, 0, s)
				_gen(s.value)
				_e(O.DBIN, ARITH[s.op], 0, s)
				_e(O.DSETINDEX, 0, 0, s)
			else:
				_err(s.line, s.col, "SyntaxError: illegal target for augmented assignment")
		"if":
			_gen(s.cond)
			var j := _e(O.JZ, 0, 0, s)
			_body(s["then"])
			if not s["else"].is_empty():
				var e := _e(O.JMP, 0, 0, s)
				prog.patch(j)
				_body(s["else"])
				prog.patch(e)
			else:
				prog.patch(j)
		"while":
			var top := prog.here()
			_gen(s.cond)
			var j := _e(O.JZ, 0, 0, s)
			_loops.append({"top": top, "breaks": [], "iter": false})
			_body(s.body)
			_e(O.JMP, top, 0, s)
			prog.patch(j)
			for b in _loops.pop_back().breaks:
				prog.patch(b)
		"for":
			_gen(s.iter)
			_e(O.DITER, 0, 0, s)
			var top := prog.here()
			var j := _e(O.DNEXT, 0, 0, s)
			if s.target.size() == 1:
				_store_name(s.target[0], s)
			else:
				_unpack(s.target.size(), s)
				for nm: String in s.target:
					_store_name(nm, s)
			_loops.append({"top": top, "breaks": [], "iter": true})
			_body(s.body)
			_e(O.JMP, top, 0, s)
			prog.patch(j)
			var exits: Array = _loops.pop_back().breaks
			for b in exits:
				prog.patch(b)
		"break", "continue":
			if _loops.is_empty():
				_err(s.line, s.col, "SyntaxError: '%s' outside loop" % s.n)
				return
			if s.n == "break":
				if _loops[-1].iter:
					_e(O.POP, 0, 0, s)
					_e(O.POP, 0, 0, s)
				_loops[-1].breaks.append(_e(O.JMP, 0, 0, s))
			else:
				_e(O.JMP, _loops[-1].top, 0, s)
		"return":
			if _fn.is_empty():
				_err(s.line, s.col, "SyntaxError: 'return' outside function")
				return
			if s.value == null:
				_e(O.RET, 0, 0, s)
			else:
				_gen(s.value)
				_e(O.RETV, 0, 0, s)
		"raise":
			if s.value == null:
				_const("RuntimeError", s)
			elif s.value.n == "call" and s.value.f.n == "name":
				var parts := [{"n": "const", "v": str(s.value.f.v) + ": ", "line": s.line}]
				_const(parts[0].v, s)
				if s.value.args.is_empty():
					_const("", s)
				else:
					_gen(s.value.args[0])
					_e(O.NATIVE, prog.native_index("py_str"), 1, s)
				_e(O.DBIN, O.ADD, 0, s)
			else:
				_gen(s.value)
			_e(O.RAISE, 0, 0, s)
		"try":
			var t := _e(O.TRY, 0, 0, s)
			_body(s.body)
			_e(O.ENDTRY, 0, 0, s)
			var j := _e(O.JMP, 0, 0, s)
			prog.patch(t)
			if s["as"] != "":
				_store_name(s["as"], s)
			else:
				_e(O.POP, 0, 0, s)
			_body(s.handler)
			prog.patch(j)


func _unpack(n: int, nd: Dictionary) -> void:
	# list on the stack -> elements, first element on top
	for k in range(n - 1, 0, -1):
		_e(O.DUP, 0, 0, nd)
		_const(k, nd)
		_e(O.DINDEX, 0, 0, nd)
		_e(O.SWAP, 0, 0, nd)
	_const(0, nd)
	_e(O.DINDEX, 0, 0, nd)


func _assign_to(t: Dictionary, nd: Dictionary) -> void:
	match t.n:
		"name":
			if _funcs.has(t.v) or _symbols.has(t.v) or _modules.has(t.v):
				_err(t.line, t.col, "'%s' is an imported name or function and cannot be reassigned" % t.v)
			_store_name(t.v, nd)
		"index":
			# value is on the stack: rearrange to container, index, value
			var tmp := _global("#tmp")
			_e(O.STOREG, tmp, 0, nd)
			_gen(t.o)
			_gen(t.i)
			_e(O.LOADG, tmp, 0, nd)
			_e(O.DSETINDEX, 0, 0, nd)
		"list":
			_unpack(t.items.size(), nd)
			for i: Dictionary in t.items:
				_assign_to(i, nd)
		_:
			_err(t.get("line", 0), t.get("col", 0), "SyntaxError: cannot assign to this expression")


## Resolves dotted access on modules and classes at compile time.
func _static_path(nd: Dictionary) -> String:
	if nd.n == "name":
		if not _fn.is_empty() and _fn.locals.has(nd.v):
			return ""
		if _modules.has(nd.v):
			return _modules[nd.v]
		if _symbols.has(nd.v):
			return _symbols[nd.v]
	elif nd.n == "attr":
		var b := _static_path(nd.o)
		if b != "":
			return b + "." + nd.name
	return ""


func _gen(nd: Dictionary) -> void:
	match nd.n:
		"const":
			_const(nd.v, nd)
		"name":
			if not _fn.is_empty() and _fn.locals.has(nd.v):
				_e(O.LOADL, _fn.locals[nd.v], 0, nd)
			elif _globals.has(nd.v):
				_e(O.LOADG, _globals[nd.v], 0, nd)
			elif _funcs.has(nd.v):
				_const(FnRef.new(_funcs[nd.v]), nd)
			elif _symbols.has(nd.v) and MODULE_CONSTS.has(_symbols[nd.v]):
				_const(MODULE_CONSTS[_symbols[nd.v]], nd)
			else:
				_err(nd.line, nd.col, "NameError: name '%s' isn't defined%s" % [nd.v, _hint(nd.v)])
		"fstr":
			var n := 0
			for part in nd.parts:
				if part is String:
					if part == "" and n > 0:
						continue
					_const(part, nd)
				else:
					_const("{:%s}" % part[1] if part[1] != "" else "{}", nd)
					_gen(part[0])
					_e(O.METHOD, prog.const_index("format"), 1, nd)
				n += 1
				if n > 1:
					_e(O.DBIN, O.ADD, 0, nd)
			if n == 0:
				_const("", nd)
		"list":
			for i: Dictionary in nd.items:
				_gen(i)
			_e(O.MKLIST, nd.items.size(), 0, nd)
		"dict":
			for i in nd.items:
				_gen(i[0])
				_gen(i[1])
			_e(O.DMAP, nd.items.size(), 0, nd)
		"un":
			_gen(nd.e)
			match nd.op:
				"not": _e(O.DUN, O.NOT, 0, nd)
				"-": _e(O.DUN, O.NEG, 0, nd)
				"~": _e(O.DUN, O.BNOT, 0, nd)
		"bin":
			_gen(nd.l)
			_gen(nd.r)
			_e(O.DBIN, ARITH[nd.op], 0, nd)
		"cmp":
			_gen(nd.l)
			_gen(nd.r)
			if nd.op == "in" or nd.op == "not in":
				_e(O.DIN, 0 if nd.op == "in" else 1, 0, nd)
			else:
				_e(O.DCMP, CMP[nd.op], 0, nd)
		"and", "or":
			_gen(nd.l)
			var j := _e(O.JZP if nd.n == "and" else O.JNZP, 0, 0, nd)
			_gen(nd.r)
			prog.patch(j)
		"cond":
			_gen(nd.c)
			var j := _e(O.JZ, 0, 0, nd)
			_gen(nd.a)
			var e := _e(O.JMP, 0, 0, nd)
			prog.patch(j)
			_gen(nd.b)
			prog.patch(e)
		"index":
			_gen(nd.o)
			_gen(nd.i)
			_e(O.DINDEX, 0, 0, nd)
		"slice":
			_gen(nd.o)
			if nd.from == null:
				_const(null, nd)
			else:
				_gen(nd.from)
			if nd.to == null:
				_const(null, nd)
			else:
				_gen(nd.to)
			_e(O.DINDEX, 0, 1, nd)
		"attr":
			var path := _static_path(nd)
			if path != "":
				if MODULE_CONSTS.has(path):
					_const(MODULE_CONSTS[path], nd)
					return
				var cls := path.substr(0, path.rfind("."))
				var key: String = str(MODULE_CLASSES.get(cls, "?")) + "." + str(nd.name)
				if CLASS_CONSTS.has(key):
					_const(CLASS_CONSTS[key], nd)
					return
				_err(nd.line, nd.col, "AttributeError: '%s' has no attribute '%s'" % [cls, nd.name])
				return
			_gen(nd.o)
			_e(O.DATTR, prog.const_index(nd.name), 0, nd)
		"call":
			_gen_call(nd)


func _push_call_args(nd: Dictionary) -> int:
	for a: Dictionary in nd.args:
		_gen(a)
	var n: int = nd.args.size()
	if not nd.kw.is_empty():
		for k in nd.kw:
			_const(k[0], nd)
			_gen(k[1])
		_e(O.DMAP, nd.kw.size(), 1, nd)
		n += 1
	return n


func _gen_call(nd: Dictionary) -> void:
	var f: Dictionary = nd.f
	var path := _static_path(f)
	if path != "":
		if MODULE_FUNCS.has(path):
			var n := _push_call_args(nd)
			if n == 0 and path in ["time.sleep", "time.sleep_ms", "time.sleep_us"]:
				_err(nd.line, nd.col, "TypeError: %s() takes 1 argument" % path)
			_e(O.NATIVE, prog.native_index(MODULE_FUNCS[path]), n, nd)
		elif MODULE_CLASSES.has(path):
			var n := _push_call_args(nd)
			_e(O.NEWOBJ, prog.const_index(MODULE_CLASSES[path]), n, nd)
		else:
			_err(nd.line, nd.col, "AttributeError: '%s' is not available" % path)
		return
	if f.n == "name":
		var is_local: bool = not _fn.is_empty() and _fn.locals.has(f.v)
		if not is_local and not _globals.has(f.v) and not _funcs.has(f.v):
			if BUILTINS.has(f.v):
				if f.v == "print" and not nd.kw.is_empty():
					for k in nd.kw:
						if not k[0] in ["end", "sep"]:
							_err(nd.line, nd.col, "TypeError: print() has no argument '%s'" % k[0])
					_e(O.NATIVE, prog.native_index("py_print_kw"), _push_call_args(nd), nd)
					return
				if not nd.kw.is_empty():
					_err(nd.line, nd.col, "%s() does not support keyword arguments here" % f.v)
				var lim: Array = BUILTINS[f.v]
				if nd.args.size() < lim[0] or nd.args.size() > lim[1]:
					_err(nd.line, nd.col, "TypeError: %s() takes %d to %d arguments but %d were given" % [f.v, lim[0], lim[1], nd.args.size()])
				var n := _push_call_args(nd)
				_e(O.NATIVE, prog.native_index("py_" + f.v), n, nd)
				return
			_err(nd.line, nd.col, "NameError: name '%s' isn't defined%s" % [f.v, _hint(f.v)])
			return
		_gen(f)
		if not nd.kw.is_empty():
			_err(nd.line, nd.col, "Keyword arguments are only supported for library objects")
		_e(O.DCALL, _push_call_args(nd), 0, nd)
		return
	if f.n == "attr":
		_gen(f.o)
		var n := _push_call_args(nd)
		_e(O.METHOD, prog.const_index(f.name), n, nd)
		return
	_gen(f)
	_e(O.DCALL, _push_call_args(nd), 0, nd)


func _hint(nm: String) -> String:
	for full: String in MODULE_CLASSES.keys() + MODULE_FUNCS.keys():
		if full.ends_with("." + nm):
			return " (missing: from %s import %s)" % [full.substr(0, full.rfind(".")), nm]
	if nm in MODULES:
		return " (missing: import %s)" % nm
	return ""
