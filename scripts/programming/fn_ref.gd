class_name FnRef
extends RefCounted
## Reference to a user function of a dynamic (MicroPython) program.

var idx := 0


func _init(i := 0) -> void:
	idx = i
