class_name ErrorTrap
extends Logger
## Collects script errors while the tests run. GDScript leaves a function after
## a runtime error without telling the caller, so without this trap a test that
## broke off half way would count as passed.

var _lock := Mutex.new()
var _list := PackedStringArray()


func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
	if type != ERROR_TYPE_SCRIPT:
		return
	_lock.lock()
	_list.append("%s (%s, %s:%d)" % [rationale if rationale != "" else code, function, file.get_file(), line])
	_lock.unlock()


## Errors since the last call.
func take() -> PackedStringArray:
	_lock.lock()
	var out := _list.duplicate()
	_list.clear()
	_lock.unlock()
	return out
