extends Control
## Level picker. Buttons are built from GameFlow.LEVELS, so adding a level to that
## list adds an entry here with no extra wiring.

const LOCKED_TINT := Color(0.45, 0.44, 0.55, 1.0)


func _ready() -> void:
	$Menu/Back.pressed.connect(GameFlow.to_menu)
	_build()
	_focus_first_playable()


func _build() -> void:
	var list: VBoxContainer = $Menu/Levels
	for child in list.get_children():
		child.queue_free()
	for i in GameFlow.LEVELS.size():
		# No font override: the project theme's bitmap face is already the right
		# size, and anything not a multiple of 8 snaps and looks wrong.
		var b := Button.new()
		var is_unlocked: bool = i <= GameFlow.unlocked
		b.disabled = not is_unlocked
		if is_unlocked:
			b.text = GameFlow.level_name(i)
			b.pressed.connect(func(): GameFlow.start_level(i))
		else:
			b.text = "%s - locked" % GameFlow.level_name(i)
			b.add_theme_color_override("font_disabled_color", LOCKED_TINT)
			b.tooltip_text = "Reach it by finishing the level before it"
		list.add_child(b)


func _focus_first_playable() -> void:
	# Land the caret on the furthest level reached: that is what the player is
	# most likely coming here for.
	var list: VBoxContainer = $Menu/Levels
	var idx: int = mini(GameFlow.unlocked, list.get_child_count() - 1)
	if idx >= 0:
		list.get_child(idx).grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		GameFlow.to_menu()
