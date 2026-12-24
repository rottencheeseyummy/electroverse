class_name OsApp
extends VBoxContainer
## Base class of every ELECTRO OS application.

var os: ElectroOs
var window: OsWindow


func title() -> String:
	return ElectroOs.APPS[app_id()][0]


func icon() -> String:
	return ElectroOs.APPS[app_id()][1]


func app_id() -> String:
	return ""


func start_size() -> Vector2:
	return Vector2(900, 580)


func build() -> void:
	pass


## Called when the app is launched or activated again with an argument.
func open_arg(_arg: Variant) -> void:
	pass


## Return false to keep the window open (for example with unsaved work).
func can_close() -> bool:
	return true


func on_close() -> void:
	pass


func say(text: String, sev := 0) -> void:
	os.toast(text, sev, title())
