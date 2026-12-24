class_name SettingsApp
extends OsApp
## Preferences inside ELECTRO OS plus information about the computer.


func app_id() -> String:
	return "settings"


func start_size() -> Vector2:
	return Vector2(720, 560)


func build() -> void:
	add_child(SettingsPanel.new())
	add_child(UiKit.label("ELECTRO OS %s, address %s, disk %d files" % [ElectroOs.VERSION, Game.dashboard.device.ip, Game.disk.files.size()], 12, UiKit.MUTED))
