class_name MaterialLib
extends RefCounted
## Shared PBR materials. The glb files only carry material names; the values
## come from data/world/materials.json, the file Blender uses as well.
## Names starting with "T_" are printed surfaces: T_faces/psu -> assets/textures/faces/psu.png

const PATH := "res://data/world/materials.json"

static var _defs := {}
static var _cache := {}


static func definitions() -> Dictionary:
	if _defs.is_empty():
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if j is Dictionary:
			_defs = j
		else:
			push_error("Material table %s is missing or damaged" % PATH)
			_defs = {"wall": {"color": "#ffffff", "rough": 0.8}}
	return _defs


static func texture(path: String) -> Texture2D:
	var p := "res://assets/textures/%s.png" % path
	return load(p) if ResourceLoader.exists(p) else null


static func get_material(name: String) -> StandardMaterial3D:
	if _cache.has(name):
		return _cache[name]
	var m := StandardMaterial3D.new()
	m.resource_name = name
	if name.begins_with("T_"):
		m.albedo_texture = texture(name.substr(2))
		if m.albedo_texture == null:
			push_error("Missing printed texture " + name)
		m.roughness = 0.45
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	else:
		_fill(m, name)
	_cache[name] = m
	return m


static func _fill(m: StandardMaterial3D, name: String) -> void:
	var d: Dictionary = definitions().get(name, {})
	if d.is_empty():
		push_error("Unknown material '%s'" % name)
		return
	m.albedo_color = Color(String(d.color))
	m.roughness = d.rough
	m.metallic = d.get("metal", 0.0)
	m.metallic_specular = 0.5
	if d.has("alpha"):
		m.albedo_color.a = d.alpha
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if d.has("emit"):
		m.emission_enabled = true
		m.emission = Color(String(d.emit_color))
		m.emission_energy_multiplier = d.emit
	if d.has("tex"):
		var s: float = d.scale
		m.uv1_scale = Vector3(s, s, s)
		m.albedo_texture = texture("pbr/%s_albedo" % d.tex)
		m.roughness_texture = texture("pbr/%s_rough" % d.tex)
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.normal_enabled = true
		m.normal_texture = texture("pbr/%s_normal" % d.tex)
		m.normal_scale = d.get("normal", 0.8)
		m.roughness = 1.0
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


## Replaces every imported material below a node with the shared version.
static func apply_to(n: Node) -> void:
	if n is MeshInstance3D and n.mesh:
		for i in n.mesh.get_surface_count():
			var src: Material = n.mesh.surface_get_material(i)
			if src and src.resource_name != "":
				n.set_surface_override_material(i, get_material(src.resource_name))
	for c in n.get_children():
		apply_to(c)
