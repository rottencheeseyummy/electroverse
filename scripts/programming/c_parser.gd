class_name CParser
extends RefCounted
## Recursive-descent parser producing a Dictionary AST. Every node has "n"
## (node kind), "line" and "col".

const TYPE_WORDS := ["void", "bool", "boolean", "char", "byte", "int", "long", "short", "float", "double", "unsigned", "signed",
	"uint8_t", "int8_t", "uint16_t", "int16_t", "uint32_t", "int32_t", "size_t", "word", "String", "auto"]
const QUALIFIERS := ["const", "static", "volatile", "constexpr", "inline", "register", "PROGMEM", "IRAM_ATTR"]
const UNSUPPORTED := {"class": "Classes", "struct": "Structs", "union": "Unions", "template": "Templates", "typedef": "typedef", "goto": "goto",
	"new": "Dynamic allocation (new)", "delete": "Dynamic allocation (delete)", "try": "Exceptions", "throw": "Exceptions", "namespace": "Namespaces",
	"using": "using declarations", "operator": "Operator overloading", "asm": "Inline assembly", "extern": "extern declarations"}
const BIN_PREC := {"||": 1, "&&": 2, "|": 3, "^": 4, "&": 5, "==": 6, "!=": 6, "<": 7, ">": 7, "<=": 7, ">=": 7, "<<": 8, ">>": 8,
	"+": 9, "-": 9, "*": 10, "/": 10, "%": 10}
const ASSIGN_OPS := ["=", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>="]
const MAX_ERRORS := 12

var toks: Array = []
var p := 0
var errors: Array[Dictionary] = []
var int_t := CT.I16
var uint_t := CT.U16
var _panic := false


func _init(tokens: Array, int_bits: int) -> void:
	toks = tokens
	if int_bits == 32:
		int_t = CT.I32
		uint_t = CT.U32


func _tok() -> Dictionary:
	return toks[p]


func _peek(k := 1) -> Dictionary:
	return toks[mini(p + k, toks.size() - 1)]


func _next() -> Dictionary:
	var t: Dictionary = toks[p]
	if p < toks.size() - 1:
		p += 1
	return t


func _is(v: String) -> bool:
	var t: Dictionary = toks[p]
	return t.t != "str" and t.t != "chr" and t.t != "num" and str(t.v) == v


func _accept(v: String) -> bool:
	if _is(v):
		_next()
		return true
	return false


func _error(msg: String, t: Dictionary = {}) -> void:
	if _panic:
		return
	_panic = true
	if t.is_empty():
		t = _tok()
	if errors.size() < MAX_ERRORS:
		errors.append({"file": t.get("file", ""), "line": t.line, "col": t.col, "msg": msg})


func _expect(v: String, ctx := "") -> bool:
	if _accept(v):
		return true
	var t := _tok()
	var found: String = "end of file" if t.t == "eof" else "'%s'" % str(t.v)
	# a missing ';' is reported where the statement ended
	if v == ";" and p > 0:
		var prev: Dictionary = toks[p - 1]
		_error("Expected ';' %s" % (("after " + ctx) if ctx != "" else "before %s" % found), prev)
	else:
		_error("Expected '%s'%s but found %s" % [v, (" " + ctx) if ctx != "" else "", found])
	return false


func _sync() -> void:
	_panic = false
	var depth := 0
	while _tok().t != "eof":
		if _is(";") and depth == 0:
			_next()
			return
		if _is("{"):
			depth += 1
		elif _is("}"):
			if depth == 0:
				return
			depth -= 1
			if depth == 0:
				_next()
				return
		_next()


var _enum_names := {}            ## enum types behave like int


func _node(n: String, t: Dictionary = {}) -> Dictionary:
	if t.is_empty():
		t = _tok()
	return {"n": n, "line": t.line, "col": t.col, "file": t.get("file", "")}


# --- types ------------------------------------------------------------------

func _at_type() -> bool:
	var t := _tok()
	if t.t != "id":
		return false
	if _enum_names.has(t.v) and _peek().t == "id":
		return true
	return t.v in TYPE_WORDS or t.v in QUALIFIERS or ArduinoLib.class_index(t.v) >= 0 and _peek().t == "id"


## Parses qualifiers and a type name. Returns {type, const, static} or {}.
func _parse_type() -> Dictionary:
	var q := {"const": false, "static": false, "type": -1}
	var uns := false
	var longs := 0
	var base := ""
	while _tok().t == "id":
		var w: String = _tok().v
		if w in QUALIFIERS:
			if w == "const" or w == "constexpr":
				q["const"] = true
			elif w == "static":
				q["static"] = true
			_next()
		elif w == "unsigned":
			uns = true
			_next()
		elif w == "signed":
			_next()
		elif w == "long":
			longs += 1
			_next()
		elif w == "short":
			base = "short"
			_next()
		elif base == "" and longs == 0 and not uns and _enum_names.has(w):
			_next()
			q.type = int_t
			return q
		elif base == "" and longs == 0 and not uns and ArduinoLib.class_index(w) >= 0:
			_next()
			q.type = CT.obj(ArduinoLib.class_index(w))
			return q
		elif w in TYPE_WORDS and base == "" and not (longs > 0 and w != "int"):
			base = w
			_next()
		elif w == "int" and base == "short":
			_next()
		else:
			break
	var ty := -1
	if longs > 0:
		if longs > 1:
			_error("64-bit 'long long' is not supported")
		ty = CT.U32 if uns else CT.I32
	else:
		match base:
			"void": ty = CT.VOID
			"bool", "boolean": ty = CT.BOOL
			"char": ty = CT.U8 if uns else CT.CHAR
			"byte", "uint8_t": ty = CT.U8
			"int8_t": ty = CT.CHAR
			"int", "": ty = uint_t if uns else int_t
			"short", "int16_t": ty = CT.U16 if uns else CT.I16
			"uint16_t", "word": ty = CT.U16
			"uint32_t": ty = CT.U32
			"int32_t": ty = CT.I32
			"size_t": ty = uint_t
			"float", "double": ty = CT.F32
			"String": ty = CT.STR
			"auto":
				_error("'auto' is not supported, write the type explicitly")
				ty = int_t
		if base == "" and not uns:
			ty = -1
	q.type = ty
	return q


func _pointer(ty: int) -> int:
	if _accept("*"):
		while _is("const"):
			_next()
		if _is("*"):
			_error("Pointers to pointers are not supported")
		return CT.CSTR if ty == CT.CHAR else CT.arr(ty)
	if _is("&"):
		_error("References are not supported; return the value or use a global variable")
		_next()
	return ty


# --- top level --------------------------------------------------------------

func parse() -> Dictionary:
	var unit := {"funcs": [], "globals": [], "enums": []}
	while _tok().t != "eof":
		var before := p
		_top_level(unit)
		if _panic:
			_sync()
			if _is("}"):
				_next()
		if p == before:
			_next()
	return unit


func _top_level(unit: Dictionary) -> void:
	if _accept(";"):
		return
	var t := _tok()
	if t.t == "id" and UNSUPPORTED.has(t.v):
		_error("%s are not supported by this compiler" % UNSUPPORTED[t.v])
		return
	if _is("enum"):
		unit.enums.append(_enum())
		return
	if not _at_type() and not (t.t == "id" and ArduinoLib.class_index(t.v) >= 0):
		if t.t == "id" and _peek().t == "id":
			_error("'%s' is not a known type. Is a #include missing?" % t.v)
		elif t.t == "id" and str(_peek().v) in ["(", "=", ".", "["]:
			_error("Statements must be inside a function such as setup() or loop()")
		else:
			_error("Expected a declaration but found '%s'" % str(t.v))
		return
	var q := _parse_type()
	if q.type == -1:
		_error("Expected a type name")
		return
	var ty := _pointer(q.type)
	var name_tok := _tok()
	if name_tok.t != "id":
		_error("Expected a name but found '%s'" % str(name_tok.v))
		return
	if name_tok.v in CParser.TYPE_WORDS or name_tok.v in ["if", "for", "while", "return"]:
		_error("'%s' is a reserved word" % name_tok.v)
		return
	_next()
	if _is("(") and CT.base(ty) != CT.OBJ and _looks_like_function():
		unit.funcs.append(_function(ty, name_tok))
		return
	unit.globals.append(_var_decl(q, ty, name_tok))


func _looks_like_function() -> bool:
	# '(' ')' or '(' type ... distinguishes a function from a constructor call
	var nx := _peek()
	return str(nx.v) == ")" and nx.t == "op" or nx.t == "id" and (_enum_names.has(nx.v) or nx.v in TYPE_WORDS or nx.v in QUALIFIERS or ArduinoLib.class_index(nx.v) >= 0)


## Detects "for (type name : list)" so that the message can name the feature.
func _range_for() -> bool:
	for k in range(1, 5):
		var t := _peek(k)
		if t.t == "eof" or str(t.v) in [";", "=", ")"]:
			return false
		if str(t.v) == ":":
			return true
	return false


func _enum() -> Dictionary:
	var nd := _node("enum")
	_next()
	_accept("class")
	if _tok().t == "id":
		_enum_names[_tok().v] = true
		_next()
	nd["items"] = []
	_expect("{")
	var v := 0
	while not _is("}") and _tok().t != "eof" and not _panic:
		var nm := _next()
		if nm.t != "id":
			_error("Expected an enum constant", nm)
			break
		if _accept("="):
			var neg := _accept("-")
			var num := _next()
			if num.t != "num":
				_error("Enum values must be integer constants", num)
			v = int(num.v) * (-1 if neg else 1)
		nd.items.append([nm.v, v])
		v += 1
		if not _accept(","):
			break
	_expect("}")
	_expect(";", "enum")
	return nd


func _function(ret: int, name_tok: Dictionary) -> Dictionary:
	var f := _node("func", name_tok)
	f["name"] = name_tok.v
	f["ret"] = ret
	f["params"] = []
	_expect("(")
	if _is("void") and str(_peek().v) == ")":
		_next()
	while not _is(")") and _tok().t != "eof" and not _panic:
		var q := _parse_type()
		if q.type == -1:
			_error("Expected a parameter type")
			break
		var ty := _pointer(q.type)
		var nm := ""
		if _tok().t == "id":
			nm = _next().v
		if _accept("["):
			if _tok().t == "num":
				_next()
			_expect("]")
			ty = CT.arr(ty)
		f.params.append({"name": nm, "type": ty})
		if not _accept(","):
			break
	_expect(")", "after the parameter list")
	if _accept(";"):
		f["proto"] = true
		return f
	f["body"] = _block()
	return f


func _var_decl(q: Dictionary, ty: int, name_tok: Dictionary) -> Dictionary:
	var d := _node("decl", name_tok)
	d["vars"] = []
	d["const"] = q["const"]
	d["static"] = q["static"]
	var base_ty := ty
	while not _panic:
		var v := {"name": name_tok.v, "type": ty, "init": null, "dim": null, "line": name_tok.line, "col": name_tok.col, "file": name_tok.get("file", "")}
		if ty == CT.VOID:
			_error("A variable cannot have type void", name_tok)
		if _accept("["):
			if _is("]"):
				v.dim = -1
			else:
				v.dim = _expr()
			_expect("]")
			v.type = CT.arr(ty)
			if _is("["):
				_error("Multi-dimensional arrays are not supported")
		if CT.base(ty) == CT.OBJ and _accept("("):
			v["args"] = _args()
		elif _accept("="):
			if _is("{"):
				v.init = _init_list()
			else:
				v.init = _assignment()
		elif _is("{"):
			v.init = _init_list()
		d.vars.append(v)
		if not _accept(","):
			break
		ty = _pointer(CT.CHAR if base_ty == CT.CSTR else base_ty)
		name_tok = _next()
		if name_tok.t != "id":
			_error("Expected a variable name", name_tok)
	_expect(";", "the declaration")
	return d


func _init_list() -> Dictionary:
	var nd := _node("list")
	nd["items"] = []
	_expect("{")
	while not _is("}") and _tok().t != "eof" and not _panic:
		nd.items.append(_assignment())
		if not _accept(","):
			break
	_expect("}")
	return nd


# --- statements -------------------------------------------------------------

func _block() -> Dictionary:
	var b := _node("block")
	b["body"] = []
	if not _expect("{"):
		return b
	while not _is("}") and _tok().t != "eof":
		var before := p
		b.body.append(_statement())
		if _panic:
			_sync()
		if p == before:
			_next()
	b["end"] = _tok().line
	_expect("}", "to close the block opened on line %d" % b.line)
	return b


func _statement() -> Dictionary:
	var t := _tok()
	if _is("{"):
		return _block()
	if _accept(";"):
		return _node("empty", t)
	if t.t == "id":
		if UNSUPPORTED.has(t.v):
			_error("%s are not supported by this compiler" % UNSUPPORTED[t.v])
			return _node("empty", t)
		match t.v:
			"if":
				_next()
				var nd := _node("if", t)
				_expect("(", "after if")
				nd["cond"] = _expr()
				_expect(")")
				nd["then"] = _statement()
				nd["else"] = _statement() if not _panic and _accept("else") else null
				return nd
			"while":
				_next()
				var nd := _node("while", t)
				_expect("(", "after while")
				nd["cond"] = _expr()
				_expect(")")
				nd["body"] = _statement()
				return nd
			"do":
				_next()
				var nd := _node("dowhile", t)
				nd["body"] = _statement()
				if not _accept("while"):
					_error("Expected 'while' after the do block")
				_expect("(")
				nd["cond"] = _expr()
				_expect(")")
				_expect(";", "do-while")
				return nd
			"for":
				_next()
				var nd := _node("for", t)
				_expect("(", "after for")
				nd["init"] = null
				if not _accept(";"):
					if _range_for():
						_error("Range-based for loops are not supported, use for (int i = 0; i < n; i++)")
						return nd
					if _at_type():
						nd.init = _local_decl()
					else:
						nd.init = _expr_stmt()
				nd["cond"] = null if _is(";") else _expr()
				_expect(";", "the loop condition")
				nd["step"] = null if _is(")") else _expr()
				_expect(")")
				nd["body"] = _statement()
				return nd
			"switch":
				return _switch()
			"break", "continue":
				_next()
				_expect(";", t.v)
				return _node(t.v, t)
			"return":
				_next()
				var nd := _node("return", t)
				nd["value"] = null if _is(";") else _expr()
				_expect(";", "return")
				return nd
			"else":
				_error("'else' without a matching 'if'")
				return _node("empty", t)
	if _at_type():
		return _local_decl()
	return _expr_stmt()


func _local_decl() -> Dictionary:
	var q := _parse_type()
	if q.type == -1:
		_error("Expected a type name")
		return _node("empty")
	var ty := _pointer(q.type)
	var nm := _tok()
	if nm.t != "id":
		_error("Expected a variable name but found '%s'" % str(nm.v))
		return _node("empty")
	_next()
	return _var_decl(q, ty, nm)


func _switch() -> Dictionary:
	var t := _next()
	var nd := _node("switch", t)
	_expect("(", "after switch")
	nd["value"] = _expr()
	_expect(")")
	_expect("{")
	nd["cases"] = []           # [{value|null, body}]
	while not _is("}") and _tok().t != "eof" and not _panic:
		if _accept("case"):
			nd.cases.append({"value": _ternary(), "body": []})
			_expect(":")
		elif _accept("default"):
			nd.cases.append({"value": null, "body": []})
			_expect(":")
		elif nd.cases.is_empty():
			_error("Expected 'case' or 'default' inside switch")
		else:
			nd.cases[-1].body.append(_statement())
	_expect("}")
	return nd


func _expr_stmt() -> Dictionary:
	var nd := _node("expr")
	nd["e"] = _expr()
	_expect(";", "the statement")
	return nd


# --- expressions ------------------------------------------------------------

func _args() -> Array:
	var out := []
	while not _is(")") and _tok().t != "eof" and not _panic:
		out.append(_assignment())
		if not _accept(","):
			break
	_expect(")", "to close the argument list")
	return out


func _expr() -> Dictionary:
	var e := _assignment()
	while _is(",") and not _panic:
		var t := _next()
		var nd := _node("comma", t)
		nd["l"] = e
		nd["r"] = _assignment()
		e = nd
	return e


func _assignment() -> Dictionary:
	var left := _ternary()
	var t := _tok()
	if t.t == "op" and t.v in ASSIGN_OPS:
		_next()
		var nd := _node("assign", t)
		nd["op"] = t.v
		nd["l"] = left
		nd["r"] = _assignment()
		return nd
	return left


func _ternary() -> Dictionary:
	var c := _binary(1)
	if _is("?"):
		var t := _next()
		var nd := _node("cond", t)
		nd["c"] = c
		nd["a"] = _assignment()
		_expect(":")
		nd["b"] = _assignment()
		return nd
	return c


func _binary(min_prec: int) -> Dictionary:
	var left := _unary()
	while true:
		var t := _tok()
		if t.t != "op" or not BIN_PREC.has(t.v) or BIN_PREC[t.v] < min_prec or _panic:
			return left
		_next()
		var nd := _node("bin", t)
		nd["op"] = t.v
		nd["l"] = left
		nd["r"] = _binary(BIN_PREC[t.v] + 1)
		left = nd
	return left


func _is_cast() -> bool:
	if not _is("("):
		return false
	var k := 1
	while _peek(k).t == "id" and (_peek(k).v in TYPE_WORDS or _peek(k).v == "const"):
		k += 1
	if k == 1:
		return false
	while str(_peek(k).v) == "*":
		k += 1
	return str(_peek(k).v) == ")" and _peek(k).t == "op"


func _unary() -> Dictionary:
	var t := _tok()
	if t.t == "op":
		if t.v in ["-", "+", "!", "~"]:
			_next()
			var nd := _node("un", t)
			nd["op"] = t.v
			nd["e"] = _unary()
			return nd
		if t.v in ["++", "--"]:
			_next()
			var nd := _node("pre", t)
			nd["op"] = t.v
			nd["e"] = _unary()
			return nd
		if t.v == "&":
			_next()
			var nd := _node("addr", t)
			nd["e"] = _unary()
			return nd
		if t.v == "*":
			_error("Pointer dereferencing is not supported; use an array index")
			_next()
			return _unary()
	if _is_cast():
		_next()
		var q := _parse_type()
		var ty := _pointer(q.type)
		_expect(")")
		var nd := _node("cast", t)
		nd["type"] = ty
		nd["e"] = _unary()
		return nd
	return _postfix()


func _postfix() -> Dictionary:
	var e := _primary()
	while not _panic:
		var t := _tok()
		if _accept("("):
			var nd := _node("call", t)
			nd["f"] = e
			nd["args"] = _args()
			e = nd
		elif _accept("["):
			var nd := _node("index", t)
			nd["a"] = e
			nd["i"] = _expr()
			_expect("]")
			e = nd
		elif _accept("."):
			var nm := _next()
			if nm.t != "id":
				_error("Expected a member name after '.'", nm)
			var nd := _node("member", nm)
			nd["o"] = e
			nd["name"] = str(nm.v)
			e = nd
		elif _is("->"):
			_error("The '->' operator is not supported")
		elif _is("++") or _is("--"):
			_next()
			var nd := _node("post", t)
			nd["op"] = t.v
			nd["e"] = e
			e = nd
		else:
			break
	return e


func _primary() -> Dictionary:
	var t := _tok()
	match t.t:
		"num":
			_next()
			var nd := _node("num", t)
			nd["v"] = t.v
			nd["suffix"] = t.get("suffix", "")
			return nd
		"str":
			_next()
			var nd := _node("str", t)
			nd["v"] = t.v
			while _tok().t == "str":
				nd.v += str(_next().v)
			return nd
		"chr":
			_next()
			var nd := _node("chr", t)
			nd["v"] = 0 if t.v == 1 else t.v
			return nd
		"id":
			_next()
			if t.v in TYPE_WORDS and _is("("):
				# functional cast: float(x), String(x), int(x)
				_next()
				var nd := _node("cast", t)
				p -= 2
				var q := _parse_type()
				_expect("(")
				var args := _args()
				nd["type"] = q.type
				if args.is_empty():
					var z := _node("str", t)
					z["v"] = ""
					nd["e"] = z
				else:
					nd["e"] = args[0]
				if args.size() > 1:
					nd["extra"] = args[1]
				return nd
			if t.v in TYPE_WORDS:
				_error("Unexpected type name '%s' in an expression" % t.v, t)
			var nd := _node("id", t)
			nd["v"] = t.v
			while _is("::"):
				_next()
				nd.v += "::" + str(_next().v)
			return nd
	if _accept("("):
		var e := _expr()
		_expect(")")
		return e
	if t.t == "eof":
		_error("Unexpected end of file; a '}' or ')' is probably missing")
	else:
		_error("Unexpected '%s' in expression" % str(t.v))
	var z := _node("num", t)
	z["v"] = 0
	z["suffix"] = ""
	return z
