class_name PauseMenu
extends OverlayDialog


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	setup("Paused", "pause", Vector2(860, 600))
	closed.connect(func() -> void: main.close_overlay())
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 210
	for r: Array in [["Resume", "play", func() -> void: closed.emit()], ["Save game", "save", _save], ["Assignment journal", "target", func() -> void: main.open_journal()],
			["Main menu", "home", func() -> void:
				main.save_now()
				main.show_menu()], ["Save and quit", "power", func() -> void: main.quit_game()]]:
		var b := UiKit.button(r[0], r[2], r[1])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 40
		list.add_child(b)
	list.add_child(UiKit.para("The simulation is stopped while this menu is open.", 13))
	var row := UiKit.hbox([list, UiKit.expand(SettingsPanel.new(), true, true)], 18)
	body.add_child(UiKit.expand(row, true, true))


func _save() -> void:
	if main.save_now():
		Game.notify.emit("Game saved.", 3)
