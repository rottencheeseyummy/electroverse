class_name PartPreview
extends SubViewportContainer
## Turntable picture of a component model. Drag to rotate.

var _pivot := Node3D.new()
var _spin := true


static func create(d: ComponentDef) -> PartPreview:
	var p := PartPreview.new()
	p.custom_minimum_size = Vector2(260, 220)
	p.stretch = true
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	p.add_child(vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("131d2f")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.87, 1.0)
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	we.environment = e
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 32, 0)
	sun.light_energy = 1.6
	vp.add_child(sun)
	var n := AssetLib.spawn("components/" + d.mesh)
	p._pivot.add_child(n)
	vp.add_child(p._pivot)
	var b := AssetLib.bounds(n)
	n.position = -b.get_center()
	var cam := Camera3D.new()
	cam.fov = 32
	cam.near = 0.002
	vp.add_child(cam)
	var r := maxf(b.size.length() * 0.5, 0.004)
	cam.look_at_from_position(Vector3(0, 0.55, 1.0).normalized() * r * 3.7, Vector3.ZERO)
	p._pivot.rotation.y = 0.5
	return p


func _process(dt: float) -> void:
	if _spin:
		_pivot.rotation.y += dt * 0.5


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_spin = false
		_pivot.rotate_y(ev.relative.x * 0.012)
		_pivot.rotate(Vector3.RIGHT, ev.relative.y * 0.012)
