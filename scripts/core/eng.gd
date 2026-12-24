class_name Eng
extends RefCounted
## Engineering notation: "4k7", "220", "10 mA", "0.47u" <-> numbers.

const PREFIX := {"G": 1e9, "M": 1e6, "k": 1e3, "K": 1e3, "m": 1e-3, "u": 1e-6, "µ": 1e-6, "n": 1e-9, "p": 1e-12, "R": 1.0}


## Returns NAN when the text is not a number.
static func parse(text: String) -> float:
	var t := text.strip_edges().replace(",", ".").replace(" ", "")
	if t == "":
		return NAN
	var num := ""
	var mul := 1.0
	var used := false
	for k in t.length():
		var ch := t[k]
		if ch.is_valid_int() or ch == "." or ((ch == "-" or ch == "+") and num == "") or (ch == "e" and k + 1 < t.length() and (t[k + 1].is_valid_int() or t[k + 1] == "-")) or (ch == "-" and num.ends_with("e")):
			num += ch
		elif PREFIX.has(ch) and not used:
			used = true
			mul = PREFIX[ch]
			if k + 1 < t.length() and t[k + 1].is_valid_int() and not num.contains("."):
				num += "."                       # 4k7 style
		elif num == "":
			return NAN
		else:
			break                                # unit text such as "V" or "Ohm"
	return float(num) * mul if num.is_valid_float() else NAN


static func fmt(v: float, unit := "") -> String:
	if is_nan(v):
		return "-"
	if is_inf(v):
		return "∞"
	return ComponentModel.fmt(v, unit).strip_edges()
