extends Control
## Title screen. Level picking lives on its own screen (scenes/level_select.tscn).

const HINT := "{A/D move   Space jump   Mouse aim   LMB create   RMB disintegrate   Esc menu|L-stick move   A jump   R-stick aim   LT create   RT disintegrate   Start menu|stick move   JUMP jump   AIM pad aim   MAKE create   BEAM disintegrate   II pause}"

func _ready() -> void:
	$Menu/Start.pressed.connect(GameFlow.start_game)
	$Menu/Levels.pressed.connect(GameFlow.to_level_select)
	$Menu/Sandbox.pressed.connect(GameFlow.open_sandbox)
	$Menu/Licenses.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/licenses.tscn"))
	$Menu/Quit.pressed.connect(func(): get_tree().quit())
	# Named from the same rule Start uses, so the label says where it goes
	# (tester MIN-5: it named the highest open level instead).
	$Menu/Start.text = "Continue - %s" % GameFlow.level_name(GameFlow.next_to_play()) \
		if GameFlow.done_count() > 0 else "Start"
	$Menu/Start.grab_focus()
	# The control list, for whatever the player is holding.
	InputMode.bind($Hint, HINT)
