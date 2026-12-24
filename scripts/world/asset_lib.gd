class_name AssetLib
extends RefCounted
## Instantiates glb assets with shared materials applied.

static var _scenes := {}


static func path_of(asset: String) -> String:
	return "res://assets/models/%s.glb" % asset


static func has_asset(asset: String) -> bool:
	return ResourceLoader.exists(path_of(asset))


## Returns the asset node (mesh children and collision boxes below it).
static func spawn(asset: String) -> Node3D:
	if not _scenes.has(asset):
		if not has_asset(asset):
			push_error("Missing 3D asset '%s'" % asset)
			return Node3D.new()
		_scenes[asset] = load(path_of(asset))
	var root: Node3D = (_scenes[asset] as PackedScene).instantiate()
	var node: Node3D = root
	if root.get_child_count() == 1 and root.get_child(0) is Node3D and not root is MeshInstance3D:
		node = root.get_child(0)
		root.remove_child(node)
		node.owner = null
		_clear_owner(node)
		root.free()
	MaterialLib.apply_to(node)
	return node


static func _clear_owner(n: Node) -> void:
	for c in n.get_children():
		c.owner = null
		_clear_owner(c)


static func find_node(root: Node, name: String) -> Node3D:
	return root.find_child(name, true, false) as Node3D


## Bounding box of all meshes below a node, in the node's own space.
static func bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var p: Node = m
		while p != root and p is Node3D:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var b := xf * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out
