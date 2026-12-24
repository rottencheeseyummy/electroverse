class_name CLexer
extends RefCounted
## Tokenizer and minimal preprocessor for the Arduino C++ subset.
## Token: {t: "id"|"num"|"str"|"chr"|"op"|"eof", v, line, col, file}

const OPS3 := ["<<=", ">>=", "..."]
const OPS2 := ["==", "!=", "<=", ">=", "&&", "||", "++", "--", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<", ">>", "->", "::"]
const OPS1 := "+-*/%=<>!&|^~?:;,.(){}[]#"

var errors: Array[Dictionary] = []
var includes: Array[String] = []
var _defines := {}
var _files := {}
var _depth := 0


func _err(file: String, line: int, col: int, msg: String) -> void:
	errors.append({"file": file, "line": line, "col": col, "msg": msg})


## Tokenizes the main file. [param files] holds other project files for
## #include "name".
func run(source: String, file := "sketch.ino", files := {}) -> Array:
	_files = files
	var out := _scan(source, file)
	out.append({"t": "eof", "v": "", "line": source.count("\n") + 1, "col": 1, "file": file})
	return out


func _scan(s: String, file: String) -> Array:
	var out := []
	var n := s.length()
	var i := 0
	var line := 1
	var ls := 0          # index of line start
	while i < n:
		var c := s.unicode_at(i)
		if c == 10:
			line += 1
			i += 1
			ls = i
			continue
		if c == 32 or c == 9 or c == 13:
			i += 1
			continue
		var col := i - ls + 1
		var two := s.substr(i, 2)
		if two == "//":
			while i < n and s.unicode_at(i) != 10:
				i += 1
			continue
		if two == "/*":
			var e := s.find("*/", i + 2)
			if e < 0:
				_err(file, line, col, "Unterminated comment")
				return out
			for k in range(i, e):
				if s.unicode_at(k) == 10:
					line += 1
					ls = k + 1
			i = e + 2
			continue
		if c == 35:  # '#'
			var e := s.find("\n", i)
			if e < 0:
				e = n
			_directive(s.substr(i, e - i).strip_edges(), file, line, out)
			i = e
			continue
		if _is_alpha(c):
			var st := i
			while i < n and (_is_alpha(s.unicode_at(i)) or _is_digit(s.unicode_at(i))):
				i += 1
			var word := s.substr(st, i - st)
			if _defines.has(word):
				for tk: Dictionary in _expand(word, []):
					var cp := tk.duplicate()
					cp.line = line
					cp.col = col
					cp.file = file
					out.append(cp)
			else:
				out.append({"t": "id", "v": word, "line": line, "col": col, "file": file})
			continue
		if _is_digit(c) or (c == 46 and i + 1 < n and _is_digit(s.unicode_at(i + 1))):
			var r := _number(s, i, n)
			if r[2] != "":
				_err(file, line, col, r[2])
			out.append({"t": "num", "v": r[0], "line": line, "col": col, "file": file, "suffix": r[3]})
			i = r[1]
			continue
		if c == 34:
			var r := _string(s, i, n, 34)
			if r[2]:
				_err(file, line, col, "Missing closing quote")
			out.append({"t": "str", "v": r[0], "line": line, "col": col, "file": file})
			i = r[1]
			continue
		if c == 39:
			var r := _string(s, i, n, 39)
			var text: String = r[0]
			if r[2] or text.length() != 1:
				_err(file, line, col, "A character constant holds exactly one character")
				text = "?"
			out.append({"t": "chr", "v": text.unicode_at(0), "line": line, "col": col, "file": file})
			i = r[1]
			continue
		var three := s.substr(i, 3)
		if three in OPS3:
			out.append({"t": "op", "v": three, "line": line, "col": col, "file": file})
			i += 3
		elif two in OPS2:
			out.append({"t": "op", "v": two, "line": line, "col": col, "file": file})
			i += 2
		elif OPS1.contains(s[i]):
			out.append({"t": "op", "v": s[i], "line": line, "col": col, "file": file})
			i += 1
		else:
			_err(file, line, col, "Unexpected character '%s'" % s[i])
			i += 1
	return out


func _expand(word: String, seen: Array) -> Array:
	var out := []
	for tk: Dictionary in _defines[word]:
		if tk.t == "id" and _defines.has(tk.v) and not tk.v in seen and tk.v != word:
			out.append_array(_expand(tk.v, seen + [word]))
		else:
			out.append(tk)
	return out


func _directive(text: String, file: String, line: int, out: Array) -> void:
	var body := text.substr(1).strip_edges()
	if body.begins_with("include"):
		var arg := body.substr(7).strip_edges()
		var cm := arg.find("//")
		if cm > 0:
			arg = arg.substr(0, cm).strip_edges()
		if arg.begins_with("<") and arg.ends_with(">"):
			var h := arg.substr(1, arg.length() - 2)
			if ArduinoLib.HEADERS.has(h):
				includes.append(h)
			else:
				_err(file, line, 1, "Library <%s> is not available in this simulator" % h)
		elif arg.begins_with("\"") and arg.ends_with("\""):
			var h := arg.substr(1, arg.length() - 2)
			if _files.has(h):
				if _depth > 8:
					_err(file, line, 1, "Include depth exceeded")
					return
				_depth += 1
				out.append_array(_scan(_files[h], h))
				_depth -= 1
			elif ArduinoLib.HEADERS.has(h):
				includes.append(h)
			else:
				_err(file, line, 1, "File \"%s\" was not found in the sketch folder" % h)
		else:
			_err(file, line, 1, "#include expects <library.h> or \"file.h\"")
	elif body.begins_with("define"):
		var rest := body.substr(6).strip_edges()
		var k := 0
		while k < rest.length() and (_is_alpha(rest.unicode_at(k)) or _is_digit(rest.unicode_at(k))):
			k += 1
		var nm := rest.substr(0, k)
		if nm == "":
			_err(file, line, 1, "#define needs a name")
			return
		if k < rest.length() and rest[k] == "(":
			_err(file, line, 1, "Function-like macros are not supported, write a function instead")
			return
		_defines.erase(nm)
		var saved := errors.size()
		var toks := _scan(rest.substr(k), file)
		if errors.size() == saved:
			_defines[nm] = toks
	elif body.begins_with("pragma"):
		pass
	else:
		_err(file, line, 1, "Preprocessor directive '#%s' is not supported" % body.get_slice(" ", 0))


static func _is_alpha(c: int) -> bool:
	return (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95


static func _is_digit(c: int) -> bool:
	return c >= 48 and c <= 57


## Returns [value, end index, error, suffix].
func _number(s: String, i: int, n: int) -> Array:
	var st := i
	var pre := s.substr(i, 2).to_lower()
	if pre == "0x" or pre == "0b":
		i += 2
		while i < n and (s[i].is_valid_hex_number() if pre == "0x" else s[i] in ["0", "1"]):
			i += 1
		var txt := s.substr(st, i - st)
		var v := txt.hex_to_int() if pre == "0x" else txt.bin_to_int()
		var suf := ""
		while i < n and s[i].to_lower() in ["u", "l"]:
			suf += s[i].to_lower()
			i += 1
		return [v, i, "" if txt.length() > 2 else "Malformed number", suf]
	var is_f := false
	while i < n:
		var c := s.unicode_at(i)
		if _is_digit(c):
			i += 1
		elif c == 46 and not is_f:
			is_f = true
			i += 1
		elif (c == 101 or c == 69) and i + 1 < n and (_is_digit(s.unicode_at(i + 1)) or s[i + 1] in ["+", "-"]):
			is_f = true
			i += 2
		else:
			break
	var txt := s.substr(st, i - st)
	var suf := ""
	while i < n and s[i].to_lower() in ["u", "l", "f"]:
		suf += s[i].to_lower()
		i += 1
	if i < n and _is_alpha(s.unicode_at(i)):
		var e := i
		while e < n and (_is_alpha(s.unicode_at(e)) or _is_digit(s.unicode_at(e))):
			e += 1
		return [0, e, "'%s' is not a valid number or name" % s.substr(st, e - st), ""]
	if is_f or suf.contains("f"):
		return [txt.to_float(), i, "", suf]
	if txt.length() > 1 and txt[0] == "0":
		var o := 0
		for ch in txt:
			if not ch in "01234567":
				return [0, i, "Invalid digit in octal constant '%s'" % txt, suf]
			o = o * 8 + int(ch)
		return [o, i, "", suf]
	return [txt.to_int(), i, "", suf]


## Returns [text, end index, unterminated].
func _string(s: String, i: int, n: int, q: int) -> Array:
	var out := ""
	i += 1
	while i < n:
		var c := s.unicode_at(i)
		if c == q:
			return [out, i + 1, false]
		if c == 10:
			return [out, i, true]
		if c == 92 and i + 1 < n:
			i += 1
			match s[i]:
				"n": out += "\n"
				"t": out += "\t"
				"r": out += "\r"
				"0": out += char(1) if q == 39 else ""
				"\\": out += "\\"
				"\"": out += "\""
				"'": out += "'"
				"x":
					var h := s.substr(i + 1, 2)
					if h.is_valid_hex_number():
						out += char(h.hex_to_int())
						i += 2
				_: out += s[i]
			i += 1
			continue
		out += char(c)
		i += 1
	return [out, i, true]
