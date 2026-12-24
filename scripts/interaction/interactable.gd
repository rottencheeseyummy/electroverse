class_name Interactable
extends StaticBody3D
## Something the player can point at and use. Only reports the request; the
## owner decides what happens, so the player controller knows no game rules.

signal used(kind: String)          ## "interact" (E), "primary" (LMB), "secondary" (RMB)

const LAYER := 4                    ## collision layer bit reserved for interaction rays

var title := ""
var verb := "Use"
var enabled := true
var prompt_fn: Callable             ## optional: returns the current prompt text


static func box(size: Vector3, center: Vector3, p_title: String, p_verb: String) -> Interactable:
	var i := Interactable.new()
	i.title = p_title
	i.verb = p_verb
	i.collision_layer = LAYER
	i.collision_mask = 0
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = center
	i.add_child(cs)
	return i


func prompt() -> String:
	if prompt_fn.is_valid():
		return prompt_fn.call()
	return "[%s]  %s %s" % [Settings.key_name("interact"), verb, title]


func use(kind := "interact") -> void:
	if enabled:
		used.emit(kind)
