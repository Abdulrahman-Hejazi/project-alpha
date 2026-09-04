extends Control
## Title screen. Keeps the game's palette so the menu doesn't look bolted on.

func _ready() -> void:
	$Menu/Start.pressed.connect(GameFlow.start_game)
	$Menu/Sandbox.pressed.connect(GameFlow.open_sandbox)
	$Menu/Quit.pressed.connect(func(): get_tree().quit())
	$Menu/Start.grab_focus()
