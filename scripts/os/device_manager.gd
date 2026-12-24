class_name DeviceManager
extends OsApp
## Boards, network stations and instruments found in the building.

var _tree := Tree.new()
var _info := VBoxContainer.new()
var _sel := ""
var _t := 1.0
var _sig := ""


func app_id() -> String:
	return "devices"


func start_size() -> Vector2:
	return Vector2(900, 560)


func build() -> void:
	var s := HSplitContainer.new()
	UiKit.expand(s, true, true)
	add_child(s)
	_tree.hide_root = true
	_tree.custom_minimum_size.x = 320
	_tree.item_selected.connect(func() -> void:
		var it := _tree.get_selected()
		_sel = it.get_metadata(0) if it and it.get_metadata(0) != null else ""
		_show())
	s.add_child(_tree)
	s.add_child(UiKit.expand(UiKit.scroll(_info), true, true))
	_rebuild()
	_show()


func _rebuild() -> void:
	var boards := Game.boards()
	var sig := ""
	for b in boards:
		sig += "%s%s%s;" % [b.key, b.model.powered, b.inst.health]
	for d: NetworkSim.NetDevice in Game.network.devices.values():
		sig += "%s%s%s;" % [d.id, d.state, d.ip]
	if sig == _sig:
		return
	_sig = sig
	_tree.clear()
	var root := _tree.create_item()
	var g := _group(root, "Ports (COM and USB)", "chip")
	for b in boards:
		if b.inst.params.get("usb", true):
			_row(g, "%s  %s (%s, %s)" % [b.port, b.inst.def.display_name, b.bench.title, b.inst.id], "b:" + b.key, UiKit.GREEN if b.model.powered else UiKit.ORANGE)
	if boards.is_empty():
		_row(g, "No boards connected", "", UiKit.MUTED)
	g = _group(root, "Network stations", "wifi")
	for d: NetworkSim.NetDevice in Game.network.devices.values():
		_row(g, "%s  %s" % [d.name, d.ip if d.is_online() else "offline"], "n:" + d.id, UiKit.GREEN if d.is_online() else UiKit.MUTED)
	g = _group(root, "Bench instruments", "probe")
	for bench: Bench in Game.benches.values():
		for m: String in ["bench_psu", "multimeter", "oscilloscope"]:
			for i in bench.sim.graph.of_model(m):
				_row(g, "%s %s, %s" % [i.def.display_name, i.id, bench.title], "i:%s/%s" % [bench.id, i.id], UiKit.GREEN if not i.is_failed() else UiKit.RED)


func _group(root: TreeItem, t: String, ic: String) -> TreeItem:
	var g := _tree.create_item(root)
	g.set_text(0, t)
	g.set_icon(0, UiKit.icon(ic))
	g.set_icon_max_width(0, 15)
	g.set_selectable(0, false)
	return g


func _row(g: TreeItem, t: String, meta: String, col: Color) -> void:
	var i := _tree.create_item(g)
	i.set_text(0, t)
	i.set_custom_color(0, col)
	if meta != "":
		i.set_metadata(0, meta)


func _process(dt: float) -> void:
	_t += dt
	if _t > 0.5 and is_visible_in_tree():
		_t = 0.0
		_rebuild()
		if _sel != "":
			_show()


func _show() -> void:
	UiKit.clear(_info)
	if _sel == "":
		_info.add_child(UiKit.para("Select a device to see its data. Boards appear here when their USB cable is connected."))
		return
	var id := _sel.substr(2)
	if _sel.begins_with("b:"):
		var b := Game.board_by_key(id)
		if b.is_empty():
			_info.add_child(UiKit.para("This board was disconnected."))
			return
		var m: McuModel = b.model
		_info.add_child(UiKit.label(b.inst.def.display_name, 18, UiKit.TEXT, "bold"))
		var rows := [["Port", b.port], ["Workplace", "%s, %s" % [b.bench.title, b.inst.id]]] + m.readouts()
		rows.append(["Program", b.inst.state.get("file", "none")])
		rows.append(["Logic level", "%.1f V" % m.profile.vio])
		_table(rows)
		_info.add_child(UiKit.hbox([UiKit.button("Open program", func() -> void: os.launch("code", {"board": b.key}), "code"), UiKit.button("Serial Monitor", func() -> void: os.launch("serial", b.key), "serial"),
			UiKit.button("Reset", m.reset_board, "refresh")]))
		if m.vm.state == McuVm.State.FAULT:
			_info.add_child(UiKit.para("Runtime error in line %d: %s" % [m.vm.fault_line, m.vm.fault], 14, UiKit.RED))
		for n in m.notices:
			_info.add_child(UiKit.para(n, 13, UiKit.ORANGE))
		_info.add_child(UiKit.label("Pins in use", 14, UiKit.CYAN, "medium"))
		var pins := []
		for n: int in m.pins:
			var p: Dictionary = m.pins[n]
			if int(p.get("mode", -1)) > 0 or p.get("duty", -1.0) >= 0.0 or m.toggles(n) > 0:
				pins.append(["GPIO %d" % n, "%s  %s" % [{0: "input", 1: "output", 2: "input, pull-up", 3: "input, pull-down"}.get(int(p.mode), "input"), Eng.fmt(m.pin_voltage(n), "V")]])
		_table(pins if not pins.is_empty() else [["none", "the program has not configured a pin"]])
	elif _sel.begins_with("n:") and Game.network.devices.has(id):
		var d: NetworkSim.NetDevice = Game.network.devices[id]
		_info.add_child(UiKit.label(d.name, 18, UiKit.TEXT, "bold"))
		_table([["State", ["off", "connecting", "online", "failed"][d.state]], ["Reason", d.reason if d.reason != "" else "-"], ["IP address", d.ip if d.ip != "" else "-"], ["MAC address", d.mac],
			["Network", d.ssid if d.ssid != "" else "-"], ["Link", "cable" if d.wired else "Wi-Fi, %d dBm" % d.rssi]])
	elif _sel.begins_with("i:"):
		var bench: Bench = Game.benches[id.get_slice("/", 0)]
		var i := bench.sim.graph.get_component(id.get_slice("/", 1))
		if i:
			_info.add_child(UiKit.label(i.def.display_name, 18, UiKit.TEXT, "bold"))
			_table(i.model.readouts())


func _table(rows: Array) -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 18)
	for r: Array in rows:
		g.add_child(UiKit.label(str(r[0]), 13, UiKit.MUTED))
		var l := UiKit.label(str(r[1]), 13, UiKit.TEXT, "mono")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 320
		g.add_child(l)
	_info.add_child(g)
