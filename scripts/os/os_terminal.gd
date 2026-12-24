class_name OsTerminal
extends OsApp
## Command shell working on the simulated disk, boards and network. Commands
## are implemented here; nothing is ever passed to the host system.

const HELP := {
	"help": "list the commands", "ls": "ls [folder]            list files", "cd": "cd <folder>            change folder", "pwd": "show the current folder",
	"cat": "cat <file>             show a file", "write": "write <file> <text>    create a text file", "mkdir": "mkdir <folder>         create a folder", "rm": "rm <file>              delete a file or empty folder",
	"cp": "cp <from> <to>         copy a file", "mv": "mv <from> <to>         rename or move a file", "boards": "list the connected boards", "compile": "compile <file>         check a program",
	"upload": "upload <file> [port]   compile and flash a board", "reset": "reset <port>           restart a board", "serial": "serial <port> [text]   show recent output or send a line",
	"ipconfig": "network data of this computer", "ping": "ping <address>         test a connection", "scan": "list Wi-Fi networks", "stations": "list network stations",
	"mqtt": "mqtt pub <topic> <payload> | mqtt topics", "circuit": "circuit <bench>        faults and supplies of a bench", "calc": "calc <expression>      for example calc (5-2)/0.01",
	"open": "open <application>     start a program", "clear": "clear the screen", "exit": "close the terminal",
}
const PROMPT := "student@electro:%s$ "

var cwd := "/Projects"
var _out := RichTextLabel.new()
var _in := LineEdit.new()
var _p := UiKit.label("", 14, UiKit.GREEN, "mono")
var _hist: Array[String] = []
var _hi := 0


func app_id() -> String:
	return "terminal"


func start_size() -> Vector2:
	return Vector2(820, 480)


func build() -> void:
	_out.scroll_following = true
	_out.selection_enabled = true
	_out.add_theme_stylebox_override("normal", UiKit.style(Color("070c15"), 5, UiKit.LINE, Vector2(10, 8)))
	_out.add_theme_font_override("normal_font", UiKit.font("mono"))
	_out.add_theme_font_size_override("normal_font_size", 14)
	UiKit.expand(_out, true, true)
	add_child(_out)
	_in.add_theme_font_override("font", UiKit.font("mono"))
	UiKit.expand(_in)
	_in.text_submitted.connect(_submit)
	_in.gui_input.connect(_keys)
	add_child(UiKit.hbox([_p, _in]))
	_out.add_text("ELECTRO OS shell. Type help for the list of commands.\n")
	_p.text = PROMPT % cwd
	_in.grab_focus.call_deferred()


func _submit(t: String) -> void:
	_in.clear()
	_in.grab_focus.call_deferred()
	if t.strip_edges() == "":
		return
	_hist.append(t)
	_hi = _hist.size()
	_out.push_color(UiKit.GREEN)
	_out.add_text(PROMPT % cwd)
	_out.pop()
	_out.add_text(t + "\n")
	var r := run(t)
	if r != "":
		_out.add_text(r + "\n")
	_p.text = PROMPT % cwd


func _keys(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and ev.keycode in [KEY_UP, KEY_DOWN] and not _hist.is_empty():
		_hi = clampi(_hi + (-1 if ev.keycode == KEY_UP else 1), 0, _hist.size())
		_in.text = _hist[_hi] if _hi < _hist.size() else ""
		_in.caret_column = _in.text.length()
		_in.accept_event()


func _path(p: String) -> String:
	var t := p if p.begins_with("/") else cwd.path_join(p)
	var out: Array[String] = []
	for s in t.split("/", false):
		if s == "..":
			out.pop_back()
		elif s != ".":
			out.append(s)
	return "/" + "/".join(out)


static func split_args(line: String) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	var q := ""
	var any := false
	for ch in line:
		if q != "":
			if ch == q:
				q = ""
			else:
				cur += ch
		elif ch == "\"" or ch == "'":
			q = ch
			any = true
		elif ch == " ":
			if cur != "" or any:
				out.append(cur)
			cur = ""
			any = false
		else:
			cur += ch
	if cur != "" or any:
		out.append(cur)
	return out


func _by_port(p: String) -> Dictionary:
	for b in Game.boards():
		if String(b.port).to_lower() == p.to_lower():
			return b
	return {}


## Executes one command line and returns the text it prints.
func run(line: String) -> String:
	var a := split_args(line.strip_edges())
	if a.is_empty():
		return ""
	var d := Game.disk
	var need := func(n: int) -> bool: return a.size() > n
	match a[0]:
		"help":
			var t := PackedStringArray()
			for c: String in HELP:
				t.append("  %-9s %s" % [c, HELP[c]])
			return "\n".join(t)
		"pwd":
			return cwd
		"ls":
			var p := _path(a[1]) if need.call(1) else cwd
			if p != "/" and not d.folders.has(p):
				return "ls: %s is not a folder" % p
			var t := PackedStringArray()
			for e in d.list(p):
				t.append("%8s  %s" % ["<dir>" if e.dir else str(e.size), e.name])
			return "\n".join(t) if not t.is_empty() else "(empty)"
		"cd":
			var p := _path(a[1]) if need.call(1) else "/Projects"
			if p != "/" and not d.folders.has(p):
				return "cd: %s does not exist" % p
			cwd = p
			return ""
		"cat":
			if not need.call(1):
				return "usage: " + HELP.cat
			var p := _path(a[1])
			return d.read(p) if d.files.has(p) else "cat: %s does not exist" % p
		"write":
			if not need.call(2):
				return "usage: " + HELP.write
			return d.write(_path(a[1]), " ".join(a.slice(2)) + "\n")
		"mkdir":
			return d.make_folder(_path(a[1])) if need.call(1) else "usage: " + HELP.mkdir
		"rm":
			if not need.call(1):
				return "usage: " + HELP.rm
			var p := _path(a[1])
			if not d.exists(p):
				return "rm: %s does not exist" % p
			if d.folders.has(p) and not d.list(p).is_empty():
				return "rm: %s is not empty" % p
			if p in VirtualDisk.FOLDERS:
				return "rm: %s is a system folder" % p
			d.remove(p)
			return ""
		"cp", "mv":
			if not need.call(2):
				return "usage: " + HELP[a[0]]
			var f := _path(a[1])
			var t := _path(a[2])
			if not d.files.has(f):
				return "%s: %s does not exist" % [a[0], f]
			if d.folders.has(t):
				t = t.path_join(f.get_file())
			var e := d.write(t, d.read(f))
			if e == "" and a[0] == "mv" and t != f:
				d.remove(f)
			return e
		"boards":
			var t := PackedStringArray()
			for b in Game.boards():
				t.append("%-6s %-20s %-18s %s" % [b.port, b.inst.def.display_name, b.bench.title, b.model.readouts()[1][1]])
			return "\n".join(t) if not t.is_empty() else "No boards connected."
		"compile", "upload":
			return _build(a, a[0] == "upload")
		"reset":
			var b := _by_port(a[1]) if need.call(1) else {}
			if b.is_empty():
				return "reset: no such port"
			b.model.reset_board()
			return "%s restarted" % b.port
		"serial":
			var b := _by_port(a[1]) if need.call(1) else {}
			if b.is_empty():
				return "serial: no such port"
			if a.size() > 2:
				b.model.serial_send(" ".join(a.slice(2)) + "\n")
				return ""
			return b.model.serial_text.right(1500).strip_edges()
		"ipconfig":
			var n := Game.dashboard.device
			return "Address  %s\nGateway  %s\nNetwork  %s (cable)\nMAC      %s" % [n.ip, Game.network.gateway_of(n), n.ssid, n.mac] if n.is_online() else "Network cable: no link"
		"ping":
			if not need.call(1):
				return "usage: " + HELP.ping
			var ms := Game.network.ping(Game.dashboard.device, a[1])
			return "Reply from %s: time=%.1f ms" % [Game.network.resolve(a[1]), ms] if ms >= 0.0 else "Request timed out."
		"scan":
			var t := PackedStringArray()
			for r in Game.network.scan():
				t.append("%-20s %s  gateway %s" % [r.ssid, "WPA2" if r.password != "" else "open", r.gateway()])
			return "\n".join(t) if not t.is_empty() else "No networks found."
		"stations":
			var t := PackedStringArray()
			for n: NetworkSim.NetDevice in Game.network.devices.values():
				t.append("%-26s %-16s %s" % [n.name, n.ip if n.ip != "" else "-", "online" if n.is_online() else "offline"])
			return "\n".join(t)
		"mqtt":
			if a.size() >= 4 and a[1] == "pub":
				var e := Game.dashboard.publish(a[2], " ".join(a.slice(3)))
				return e if e != "" else "published"
			if a.size() >= 2 and a[1] == "topics":
				var t := PackedStringArray()
				for k: String in Game.network.broker.retained:
					t.append("%s = %s" % [k, Game.network.broker.retained[k]])
				return "Retained topics:\n" + "\n".join(t) if not t.is_empty() else "No retained topics."
			return "usage: " + HELP.mqtt
		"circuit":
			if not need.call(1) or not Game.benches.has(a[1]):
				return "benches: " + ", ".join(Game.benches.keys())
			var s: CircuitSimulation = Game.benches[a[1]].sim
			var t := PackedStringArray(["%s: %d parts, %d wires" % [Game.benches[a[1]].title, s.graph.components.size(), s.graph.wires().size()]])
			for f in s.faults:
				t.append("%-8s %s" % [["info", "warning", "fault"][clampi(f.sev, 0, 2)], f.msg])
			if s.faults.is_empty():
				t.append("no faults")
			return "\n".join(t)
		"calc":
			var x := Expression.new()
			var src := " ".join(a.slice(1))
			for ch in src:                      # numbers and operators only
				if not (ch.is_valid_int() or ch in "+-*/(). e"):
					return "calc: only numbers and + - * / ( ) are allowed"
			if x.parse(src) != OK:
				return "calc: " + x.get_error_text()
			var v: Variant = x.execute([], null, false)
			return "calc: invalid expression" if x.has_execute_failed() or v == null else str(v)
		"open":
			if not need.call(1) or not ElectroOs.APPS.has(a[1]):
				return "applications: " + ", ".join(ElectroOs.APPS.keys())
			os.launch(a[1])
			return ""
		"clear":
			_out.clear()
			return ""
		"exit":
			window.close.call_deferred()
			return ""
	return "%s: command not found. Type help." % a[0]


func _build(a: PackedStringArray, flash: bool) -> String:
	if a.size() < 2:
		return "usage: " + HELP[a[0]]
	var p := _path(a[1])
	if not Game.disk.files.has(p):
		return "%s: %s does not exist" % [a[0], p]
	var b := {}
	if a.size() > 2:
		b = _by_port(a[2])
	elif not Game.boards().is_empty():
		b = Game.boards()[0]
	if b.is_empty():
		return "%s: no board on that port" % a[0]
	var m: McuModel = b.model
	var r: Dictionary = m.upload(Game.disk.read(p), p.get_file()) if flash else m.compile(Game.disk.read(p), p.get_file())
	if not r.ok:
		var t := PackedStringArray()
		for e: Dictionary in r.errors:
			t.append("%s:%d:%d error: %s" % [e.file, e.line, e.col, e.msg])
		return "\n".join(t)
	return "%d bytes program, %d bytes RAM%s" % [r.program.flash_bytes, r.program.ram_bytes, ". Uploaded to %s." % b.port if flash else ""]
