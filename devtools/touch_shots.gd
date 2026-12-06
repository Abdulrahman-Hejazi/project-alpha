extends Node
## Screenshots of a level with the touch controls up, at the window size the
## command line gives (`--resolution 1200x540` is a 20:9 phone at 600x270).
## Not headless: it needs a renderer.
##
##   godot --path . --resolution 1200x540 res://devtools/touch_shots.tscn -- 01 20x9
##
## Level 0 is the main menu, -1 the level select, -2 the licences screen.
## A third argument picks the wording (InputMode): keyboard, gamepad or touch
## (the default); the touch controls only show in touch.
##
## Saves `level_shots/touch_<level>_<tag>.png` (level_shots/ is git-ignored).

func _ready() -> void:
	GameFlow.persist = false
	var args := OS.get_cmdline_user_args()
	var which := int(args[0]) - 1 if args.size() > 0 else 0
	if which < 0:
		which = int(args[0]) - 1
	var tag: String = args[1] if args.size() > 1 else "shot"
	var mode: String = args[2] if args.size() > 2 else "touch"
	TouchControls.active = mode == "touch"
	TouchControls.touchscreen = mode == "touch"
	InputMode.set_mode(mode)
	await get_tree().process_frame
	if which < 0:
		var screens := [GameFlow.MENU, GameFlow.LEVEL_SELECT, "res://scenes/licenses.tscn"]
		var scene: PackedScene = load(screens[-which - 1])
		get_tree().root.add_child.call_deferred(scene.instantiate())
	else:
		GameFlow.current = which
		get_tree().root.add_child.call_deferred(PuzzleLevel.make(GameFlow.LEVELS[which]))
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://level_shots"))
	img.save_png(ProjectSettings.globalize_path("res://level_shots/touch_%02d_%s.png" % [which + 1, tag]))
	TouchControls.restore_mouse_buttons()
	get_tree().quit()
