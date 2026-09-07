extends Control
## Title screen. Level picking lives on its own screen (scenes/level_select.tscn).

func _ready() -> void:
	$Menu/Start.pressed.connect(GameFlow.start_game)
	$Menu/Levels.pressed.connect(GameFlow.to_level_select)
	$Menu/Sandbox.pressed.connect(GameFlow.open_sandbox)
	$Menu/Quit.pressed.connect(func(): get_tree().quit())
	$Menu/Start.text = "Continue - %s" % GameFlow.level_name(GameFlow.unlocked) \
		if GameFlow.unlocked > 0 else "Start"
	$Menu/Start.grab_focus()
