class_name Markdown
extends RefCounted
## Small Markdown to BBCode converter for lessons and the documentation.


static func to_bbcode(md: String) -> String:
	var out := PackedStringArray()
	var code := false
	var table: Array = []
	for line: String in (md.replace("\r", "") + "\n").split("\n"):
		if line.begins_with("```"):
			code = not code
			if code:
				out.append("[bgcolor=#0b1220][code]")
			else:
				out[out.size() - 1] = out[out.size() - 1] + "[/code][/bgcolor]"
			continue
		if code:
			var t := line.replace("[", "[lb]")
			if out[out.size() - 1].ends_with("[code]"):
				out[out.size() - 1] = out[out.size() - 1] + " " + t
			else:
				out.append(" " + t)
			continue
		if line.begins_with("|"):
			var cells: Array = Array(line.trim_prefix("|").trim_suffix("|").split("|")).map(func(c: String) -> String: return c.strip_edges())
			if not cells.all(func(c: String) -> bool: return c.replace("-", "").replace(":", "") == ""):
				table.append(cells)
			continue
		if not table.is_empty():
			out.append(_table(table))
			table = []
		if line.begins_with("### "):
			out.append("[font_size=16][b]%s[/b][/font_size]" % inline(line.substr(4)))
		elif line.begins_with("## "):
			out.append("[font_size=19][color=#35c4e8][b]%s[/b][/color][/font_size]" % inline(line.substr(3)))
		elif line.begins_with("# "):
			out.append("[font_size=25][b]%s[/b][/font_size]" % inline(line.substr(2)))
		elif line.begins_with("- "):
			out.append("[indent]•  %s[/indent]" % inline(line.substr(2)))
		elif line.length() > 2 and line[0].is_valid_int() and line.contains(". ") and line.find(". ") < 3:
			out.append("[indent]%s[/indent]" % inline(line))
		elif line.begins_with("> "):
			out.append("[indent][color=#f0a03a]%s[/color][/indent]" % inline(line.substr(2)))
		else:
			out.append(inline(line))
	return "\n".join(out)


static func inline(t: String) -> String:
	var s := t.replace("[", "[lb]")
	s = _pair(s, "**", "[b]", "[/b]")
	return _pair(s, "`", "[code][color=#9fd8ea]", "[/color][/code]")


static func _pair(s: String, mark: String, open: String, close: String) -> String:
	var parts := s.split(mark)
	var out := parts[0]
	for k in range(1, parts.size()):
		out += (open if k % 2 == 1 and k < parts.size() - (1 if parts.size() % 2 == 0 else 0) else (close if k % 2 == 0 else mark)) + parts[k]
	return out


static func _table(rows: Array) -> String:
	var n := (rows[0] as Array).size()
	var t := "[table=%d]" % n
	for r in rows.size():
		for k in n:
			var c: String = rows[r][k] if k < rows[r].size() else ""
			t += "[cell border=#34425b bg=%s padding=8,4,8,4]%s[/cell]" % ["#222e43" if r == 0 else "#00000000", ("[b]%s[/b]" % inline(c)) if r == 0 else inline(c)]
	return t + "[/table]"
