extends Node
## Measures frame cost of the world with single features switched off.
##   godot --path . res://tests/visual/profile.tscn -- --fixed-window [--view=corridor]

var cam := Camera3D.new()
var f: Facility


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var views := PackedStringArray(["corridor", "basic"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--view="):
			views = a.substr(7).split(",")
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	Game.reset()
	Game.start(Game.Mode.FREE)
	f = Facility.new()
	add_child(f)
	f.build()
	add_child(cam)
	cam.fov = 72
	cam.make_current()
	for v in views:
		var p: Array = preload("res://tests/visual/capture.gd").VIEWS[v]
		cam.look_at_from_position(p[0], p[1])
		await _measure(v + " base", 1.2)
	var lamps := []
	for r: Dictionary in f.rooms.values():
		lamps.append_array(r.lamps)
	var env: Environment = f.get_node("WorldEnvironment").environment
	await _measure("again", 0.6)
	for q: int in [0, 1, 2]:
		RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW][q])
		await _measure("lamp filter %d" % q, 0.6)
	for l: Light3D in lamps:
		l.shadow_blur = 0.0
	await _measure("lamp filter blur 0", 0.6)
	env.ssao_enabled = false
	await _measure("no ssao", 0.6)
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	await _measure("no msaa", 0.6)
	for l: Light3D in lamps:
		l.shadow_enabled = false
	await _measure("no lamp shadows", 0.6)
	f.get_node("Sun").shadow_enabled = false
	await _measure("no sun shadow", 0.6)
	for l: Light3D in lamps:
		l.visible = false
	await _measure("no lamps", 0.6)
	f.queue_free()
	await get_tree().process_frame
	get_tree().quit()


func _measure(label: String, secs: float) -> void:
	for k in 30:
		await get_tree().process_frame
	var n := 0
	var gpu := 0.0
	var cpu := 0.0
	var t0 := Time.get_ticks_usec()
	var vp := get_viewport().get_viewport_rid()
	while Time.get_ticks_usec() - t0 < secs * 1e6:
		await get_tree().process_frame
		n += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
	print("%-20s %6.1f fps  gpu %5.2f ms  cpu %5.2f ms  process %5.2f ms  physics %5.2f ms  draws %d" % [label, n * 1e6 / (Time.get_ticks_usec() - t0), gpu / n, cpu / n,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
