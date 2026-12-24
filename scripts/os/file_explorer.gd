class_name FileExplorer
extends OsApp
## File manager for the simulated disk.

const OPENERS := {"ino": "code", "py": "code", "h": "code", "cpp": "code", "c": "code", "circuit": "designer", "ladder": "ladder"}
const ICONS := {"ino": "code", "py": "code", "h": "code", "circuit": "circuit", "ladder": "ladder"}

var cwd := "/"
var _list := Tree.new()
var _path := UiKit.label("/", 14, UiKit.TEXT, "mono")
var _status := UiKit.label("", 12, UiKit.MUTED)


func app_id() -> String:
	return "files"


func start_size() -> Vector2:
	return Vector2(760, 500)


func build() -> void:
	add_child(UiKit.hbox([UiKit.button("", func() -> void: go(VirtualDisk.dir_of(cwd)), "up", "Parent folder"), UiKit.expand(_path), UiKit.button("New folder", _new_folder, "plus"),
		UiKit.button("Rename", _rename, "edit"), UiKit.button("Delete", _delete, "trash")]))
	_list.columns = 3
	_list.hide_root = true
	_list.column_titles_visible = true
	_list.allow_rmb_select = true
	for k in 3:
		_list.set_column_title(k, ["Name", "Size", "Changed"][k])
		_list.set_column_title_alignment(k, HORIZONTAL_ALIGNMENT_LEFT)
	_list.set_column_expand_ratio(0, 3)
	_list.item_activated.connect(open_selected)
	_list.item_mouse_selected.connect(func(_p: Vector2, button: int) -> void:
		if button == MOUSE_BUTTON_RIGHT:
			os.context([["Open", open_selected], ["Rename", _rename], ["Duplicate", _duplicate], [], ["Delete", _delete]], get_global_mouse_position()))
	UiKit.expand(_list, true, true)
	add_child(_list)
	add_child(_status)
	Game.disk.changed.connect(func(_p: String) -> void: go(cwd))
	go("/")


func open_arg(arg: Variant) -> void:
	go(str(arg))


func go(p: String) -> void:
	cwd = p if p == "/" or Game.disk.folders.has(p) else "/"
	_path.text = cwd
	_list.clear()
	var root := _list.create_item()
	var l := Game.disk.list(cwd)
	for e in l:
		var i := _list.create_item(root)
		i.set_text(0, e.name)
		i.set_icon(0, UiKit.icon("folder" if e.dir else ICONS.get(String(e.name).get_extension(), "file")))
		i.set_icon_max_width(0, 16)
		if e.dir:
			i.set_icon_modulate(0, UiKit.CYAN)
		i.set_text(1, "" if e.dir else "%d B" % e.size)
		i.set_text(2, "" if e.dir or e.time == 0 else Time.get_datetime_string_from_unix_time(e.time, true).left(16))
		i.set_metadata(0, e)
	_status.text = "%d item%s" % [l.size(), "" if l.size() == 1 else "s"]


func _sel() -> Dictionary:
	var i := _list.get_selected()
	return i.get_metadata(0) if i else {}


func open_selected() -> void:
	var e := _sel()
	if e.is_empty():
		return
	if e.dir:
		go(e.path)
		return
	var x: String = OPENERS.get(String(e.name).get_extension(), "")
	if x != "":
		os.launch(x, e.path)
	else:
		os.ask(e.name, Game.disk.read(e.path).left(1500), "Close", func(_t: String) -> void: pass)


func _new_folder() -> void:
	os.ask("New folder", "Name", "Create", func(t: String) -> void:
		var e := Game.disk.make_folder(cwd.path_join(t.strip_edges()))
		if e != "":
			say(e, 2), "New folder")


func _rename() -> void:
	var s := _sel()
	if s.is_empty():
		say("Select a file first", 1)
		return
	if s.path in VirtualDisk.FOLDERS:
		say("%s is a system folder" % s.name, 1)
		return
	os.ask("Rename", "New name", "Rename", func(t: String) -> void:
		var e := Game.disk.rename(s.path, VirtualDisk.dir_of(s.path).path_join(t.strip_edges()))
		if e != "":
			say(e, 2), s.name)


func _duplicate() -> void:
	var s := _sel()
	if not s.is_empty() and not s.dir:
		Game.disk.write(Game.disk.unique(s.path), Game.disk.read(s.path))


func _delete() -> void:
	var s := _sel()
	if s.is_empty():
		say("Select a file first", 1)
		return
	if s.path in VirtualDisk.FOLDERS:
		say("%s is a system folder" % s.name, 1)
		return
	os.ask("Delete %s" % s.name, "Delete %s? This cannot be undone." % s.name, "Delete", func(_t: String) -> void: Game.disk.remove(s.path))
