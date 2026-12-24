class_name LibObject
extends RefCounted
## Base of the library objects a sketch can use. Methods are named m_<name>.

var vm: McuVm
var host: McuModel


func bind(v: McuVm) -> void:
	vm = v
	host = v.host


func call_method(m: String, args: Array) -> Variant:
	var fn := "m_" + m
	if not has_method(fn):
		vm.raise("AttributeError: '%s' object has no attribute '%s'" % [type_label(), m])
		return 0
	vm.ops_idle = 0
	return call(fn, args)


func get_prop(_name: String) -> Variant:
	return 0


func type_label() -> String:
	return "object"
