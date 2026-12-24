extends Node
## Root of the game: owns the world, the player and every full-screen layer and
## decides which of them receives input.

enum View { MENU, WALK, BENCH, OVERLAY }

var view := View.MENU
var facility: Facility
var player: Player
var hud: Hud
var bench_ui: BenchUi
var bench_cam: BenchCamera
var overlay: Control                 ## OS, menus and dialogs shown over the world
var os_ui: ElectroOs                 ## kept alive so that open programs survive
var _ui := CanvasLayer.new()
var _top := CanvasLayer.new()
var _menu_cam: Camera3D
var _menu_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ui)
	_top.layer = 5
	add_child(_top)
	get_tree().root.theme = UiKit.theme()
	get_tree().auto_accept_quit = false
	Game.carry_requested.connect(func(b: Bench, oid: String) -> void:
		if view == View.WALK:
			player.pick_up(b, oid))
	Game.missions.completed.connect(_on_mission_completed)
	Game.open_app_requested.connect(open_computer)
	build_world()
	show_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


func quit_game() -> void:
	if Game.mode != Game.Mode.MENU:
		save_now()
	get_tree().quit()


# --- world ------------------------------------------------------------------------------

func build_world() -> void:
	if bench_ui:                         # its bench belongs to the old world
		bench_ui.get_parent().remove_child(bench_ui)
		bench_ui.queue_free()
		bench_ui = null
	if os_ui:
		os_ui.queue_free()
		os_ui = null
	overlay = null if overlay is ElectroOs else overlay
	if facility:
		remove_child(facility)
		facility.queue_free()
		remove_child(player)
		player.queue_free()
		remove_child(bench_cam)
		bench_cam.queue_free()
	facility = Facility.new()
	facility.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(facility)
	facility.build()
	facility.use_requested.connect(_on_use)
	player = Player.new()
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	bench_cam = BenchCamera.new()
	add_child(bench_cam)
	if hud:
		hud.queue_free()
	hud = Hud.new()
	_ui.add_child(hud)
	hud.attach(player, facility)
	hud.visible = false
	_restore_player()
	for id: String in Game.room_states:
		if facility.rooms.has(id) and not Game.room_states[id]:
			facility.set_room_lights(id, false)


func _restore_player() -> void:
	var p := Game.player_state
	if p.has("pos"):
		player.global_position = Vector3(p.pos[0], p.pos[1], p.pos[2])
		player.set_look(p.yaw, p.pitch)
		var held: Dictionary = p.get("held", {})
		if Bench.OBJECTS.has(held.get("type", "")):
			player.hold(held.type, held.get("on", false))
	else:
		player.global_position = Vector3(1.8, 0.05, 0.0)
		player.set_look(-PI / 2.0 + 0.35, -0.05)


func capture_player() -> void:
	var l := player.look_angles()
	var g := player.global_position
	Game.player_state = {"pos": [g.x, g.y, g.z], "yaw": l.x, "pitch": l.y, "held": player.held_state()}
	for id: String in facility.rooms:
		Game.room_states[id] = facility.rooms[id].on


func save_now() -> bool:
	capture_player()
	return Game.save_game()


func _physics_process(dt: float) -> void:
	if not Game.running or facility == null:
		return
	# the PIR sensors of the bench the player is near see real movement
	for id: String in facility.workstations:
		var ws: Workstation = facility.workstations[id]
		var d := player.global_position.distance_to(ws.surface.global_position)
		var goal := player.speed_now if d < 4.0 else 0.0
		ws.bench.player_motion = lerpf(ws.bench.player_motion, goal, 1.0 - exp(-6.0 * dt))
		if facility.rooms.has(ws.bench.room):
			ws.bench.room_light = 420.0 if facility.rooms[ws.bench.room].on else 35.0


func _process(dt: float) -> void:
	if view == View.MENU and _menu_cam:
		_menu_t += dt * 0.05
		_menu_cam.position = Vector3(20.6 + sin(_menu_t) * 1.6, 1.62, -4.4 + cos(_menu_t * 0.7) * 0.7)
		_menu_cam.look_at(Vector3(20.4 + sin(_menu_t * 0.6) * 0.8, 1.05, -8.8))
	if view == View.WALK and bench_cam.station and bench_cam.is_released():
		bench_cam.station = null


# --- views --------------------------------------------------------------------------------

func _set_view(v: View) -> void:
	view = v
	player.set_active(v == View.WALK)
	hud.set_fp(v == View.WALK)
	hud.set_mission_visible(v == View.WALK or v == View.BENCH)
	hud.place_mission(16.0 if v == View.WALK else 288.0, 16.0 if v == View.WALK else 64.0)


func show_menu() -> void:
	Game.stop()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.visible = false
	if _menu_cam == null:
		_menu_cam = Camera3D.new()
		_menu_cam.fov = 62.0
		add_child(_menu_cam)
	_menu_cam.make_current()
	view = View.MENU
	player.set_active(false)
	_close_overlay()
	var m := MainMenu.new()
	m.main = self
	_open(m)


func enter_world() -> void:
	_close_overlay()
	hud.visible = true
	player.camera.make_current()
	_set_view(View.WALK)


func new_game(mode: Game.Mode) -> void:
	Game.reset()
	Game.start(mode)
	Game._grant_kits()
	build_world()
	enter_world()
	if mode == Game.Mode.CAREER:
		Game.notify.emit("Welcome to the ELECTROVERSE training centre. The career desk is in the reception on your left. Press %s for the assignment journal." % Settings.key_name("journal"), 0)
	else:
		Game.notify.emit("Free practice: every part is unlocked and unlimited.", 0)


func continue_game(slot: String) -> bool:
	if not Game.load_game(slot):
		return false
	Game.start(Game.mode)
	build_world()
	enter_world()
	return true


func _open(c: Control) -> void:
	overlay = c
	_top.add_child(c)


func _close_overlay() -> void:
	if overlay == null:
		return
	if overlay == os_ui:
		os_ui.visible = false
		_show_on_monitors()
	else:
		overlay.queue_free()
	overlay = null


## Shows a full-screen interface over the world; the simulation keeps running.
func open_overlay(c: Control) -> void:
	get_tree().paused = false
	if overlay:
		_close_overlay()
	if c == os_ui:
		overlay = c
		c.visible = true
	else:
		_open(c)
	if bench_ui:
		bench_ui.visible = false
	_set_view(View.OVERLAY)


func close_overlay() -> void:
	_close_overlay()
	get_tree().paused = false
	if bench_ui:
		bench_ui.visible = true
		bench_ui.grab_focus()
		_set_view(View.BENCH)
	else:
		_set_view(View.WALK)


func open_bench(id: String) -> void:
	if bench_ui or not facility.workstations.has(id):
		return
	var ws: Workstation = facility.workstations[id]
	bench_cam.focus(ws, player.camera)
	bench_ui = BenchUi.new()
	_ui.add_child(bench_ui)
	bench_ui.open(ws, bench_cam)
	bench_ui.closed.connect(_on_bench_closed)
	_set_view(View.BENCH)
	hud.move_to_front()


func _on_bench_closed() -> void:
	bench_ui = null
	bench_cam.release()
	player.camera.make_current()
	if view == View.BENCH:
		_set_view(View.WALK)


func open_computer(app := "", arg: Variant = null) -> void:
	if os_ui == null:
		os_ui = ElectroOs.new()
		_top.add_child(os_ui)
		os_ui.shut_down.connect(close_overlay)
	open_overlay(os_ui)
	if app != "":
		os_ui.launch(app, arg)


func _on_use(what: String, info: Dictionary) -> void:
	if view != View.WALK:
		return
	match what:
		"bench":
			open_bench(info.id)
		"computer":
			open_computer()
		"router":
			open_computer("network")
		"broker":
			open_computer("dashboard")
		"career":
			_dialog(CareerUi.new())
		"lesson":
			_dialog(LessonUi.new())
		"storage":
			_dialog(StorageUi.new())
		"solder":
			_dialog(SolderUi.new())
		"present":
			_dialog(PresentationUi.new())


func _dialog(d: Control) -> void:
	if "main" in d:
		d.main = self
	open_overlay(d)
	d.connect("closed", close_overlay)


# --- screens in the world -----------------------------------------------------------------

## Puts a copy of the ELECTRO OS picture on every monitor in the building.
func _show_on_monitors() -> void:
	if DisplayServer.get_name() == "headless":       # nothing is rendered there
		return
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return
	img.resize(960, 540, Image.INTERPOLATE_BILINEAR)
	img.generate_mipmaps()
	var mat := _screen_material(ImageTexture.create_from_image(img), 0.9)
	for m in facility.monitors:
		m.set_surface_override_material(0, mat)


static func _screen_material(tex: Texture2D, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.01, 0.01, 0.012)
	m.roughness = 0.25
	m.emission_enabled = true
	m.emission_texture = tex
	m.emission_energy_multiplier = energy
	return m


## Shows a page on a projection screen ("lesson" or "presentation").
func project_slide(screen: String, bb: String) -> void:
	if not facility.screens.has(screen):
		return
	var old := facility.get_node_or_null("Slide_" + screen)
	if old:
		old.name = "old"
		old.queue_free()
	var vp := SubViewport.new()
	vp.name = "Slide_" + screen
	vp.size = Vector2i(1280, 800)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var bg := ColorRect.new()
	bg.color = Color("0f1a2c")
	bg.size = Vector2(1280, 800)
	vp.add_child(bg)
	var r := UiKit.rich(bb, 26)
	r.position = Vector2(70, 50)
	r.size = Vector2(1140, 700)
	r.fit_content = false
	bg.add_child(r)
	facility.add_child(vp)
	(facility.screens[screen] as MeshInstance3D).set_surface_override_material(0, _screen_material(vp.get_texture(), 1.1))


func open_journal() -> void:
	_dialog(CareerUi.new())


func open_inventory() -> void:
	_dialog(StorageUi.new())


func open_pause() -> void:
	var p := PauseMenu.new()
	p.main = self
	open_overlay(p)
	get_tree().paused = true


func _on_mission_completed(rep: Dictionary) -> void:
	save_now()
	var r := ReportUi.new()
	r.report = rep
	if view == View.OVERLAY:
		Game.notify.emit("Assignment complete: %s, grade %s. The report is in the journal." % [rep.title, rep.grade], 3)
		r.free()
		return
	_dialog(r)


func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_echo():
		return
	if view == View.WALK:
		if ev.is_action_pressed("pause"):
			open_pause()
		elif ev.is_action_pressed("journal"):
			open_journal()
		elif ev.is_action_pressed("inventory"):
			open_inventory()
		else:
			return
		get_viewport().set_input_as_handled()
	elif view == View.BENCH and ev.is_action_pressed("journal"):
		open_journal()
		get_viewport().set_input_as_handled()
