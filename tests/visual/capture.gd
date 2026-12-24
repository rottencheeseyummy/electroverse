extends Node
## Renders fixed views to PNG files for visual checks.
##   godot --path . res://tests/visual/capture.tscn -- --fixed-window --out=<dir> --views=a,b

const VIEWS := {
	"reception": [Vector3(1.0, 1.65, -2.0), Vector3(5.0, 1.0, -7.5)],
	"corridor": [Vector3(1.0, 1.65, 0.2), Vector3(30, 1.3, 0)],
	"classroom": [Vector3(15.8, 1.65, -2.2), Vector3(10.0, 1.1, -8.0)],
	"basic": [Vector3(18.0, 1.65, -2.4), Vector3(23.5, 0.95, -8.2)],
	"basic2": [Vector3(25.2, 1.65, -8.6), Vector3(19.0, 1.0, -3.0)],
	"advanced": [Vector3(27.0, 1.65, -2.4), Vector3(31.5, 0.95, -8.2)],
	"storage": [Vector3(35.0, 1.65, -2.2), Vector3(38.5, 1.0, -8.0)],
	"presentation": [Vector3(1.2, 1.65, 2.4), Vector3(7.0, 1.0, 7.5)],
	"computer": [Vector3(10.8, 1.65, 2.2), Vector3(14.5, 0.9, 7.8)],
	"iot": [Vector3(18.0, 1.65, 2.4), Vector3(22.5, 0.95, 8.0)],
	"installation": [Vector3(25.8, 1.65, 2.4), Vector3(29.0, 1.1, 8.4)],
	"industrial": [Vector3(32.0, 1.65, 2.2), Vector3(37.0, 1.0, 7.5)],
	"industrial2": [Vector3(39.3, 1.65, 2.2), Vector3(33.0, 1.0, 8.0)],
}
var facility: Facility
var cam := Camera3D.new()


func _ready() -> void:
	var out := "user://shots"
	var names := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--views="):
			names = a.substr(8).split(",")
	if names.is_empty():
		names = PackedStringArray(VIEWS.keys())
	DirAccess.make_dir_recursive_absolute(out)
	Game.reset()
	Game.start(Game.Mode.FREE)
	facility = Facility.new()
	add_child(facility)
	var t := Time.get_ticks_msec()
	facility.build()
	print("world built in %d ms" % (Time.get_ticks_msec() - t))
	add_child(cam)
	cam.fov = 68
	cam.make_current()
	for n in names:
		cam.look_at_from_position(VIEWS[n][0], VIEWS[n][1])
		for k in 40:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(out + "/" + n + ".png")
		print("%s: %d fps, %d draw calls, %d k prims, %.1f ms cpu, %.1f ms gpu" % [n, Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()),
			RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())])
	facility.queue_free()
	await get_tree().process_frame
	get_tree().quit()
