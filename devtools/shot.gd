extends Node
## Dev-only: boot a scene, let it settle, and write a PNG of the viewport.
## Needs a real (non-headless) run, since headless renders nothing.
##   godot --path . devtools/shot.tscn -- <res://scene.tscn> <out.png> [frames]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var scene_path: String = args[0] if args.size() > 0 else "res://scenes/main_menu.tscn"
	var out: String = args[1] if args.size() > 1 else "user://shot.png"
	var frames: int = int(args[2]) if args.size() > 2 else 40
	add_child(load(scene_path).instantiate())
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out)
	print("SHOT ", out, " ", img.get_size())
	get_tree().quit()
