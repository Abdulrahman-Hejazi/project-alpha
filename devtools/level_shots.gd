extends Node
## One overview picture per catalogue level, for review.
##
##   godot --path . res://devtools/level_shots.tscn [-- 01 02]   (not headless:
##   it needs a renderer)
##
## Each level is built inside a SubViewport the size of its whole play area, so
## the picture shows the full room at 1:1 rather than the 480x270 window the
## camera would, then scaled up by a whole number (nearest neighbour, so pixels
## stay square) to at most 1200px wide. Files land in `level_shots/` next to
## the project, named `NN_<id>.png`.

const MAX_W := 1200
const OUT_DIR := "res://level_shots"


func _ready() -> void:
	get_tree().current_scene = null
	GameFlow.persist = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var only: PackedStringArray = OS.get_cmdline_user_args()
	for i in GameFlow.LEVELS.size():
		var id: String = GameFlow.LEVEL_IDS[i]
		if not only.is_empty() and not only.has(id.substr(0, 2)):
			continue
		await _shoot(i)
	get_tree().quit()


func _shoot(index: int) -> void:
	GameFlow.current = index
	var vp := SubViewport.new()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(vp)
	var level := PuzzleLevel.make(GameFlow.LEVELS[index])
	vp.add_child(level)
	for i in 3:
		await get_tree().physics_frame
	var area: Rect2 = level.play_area()
	vp.size = Vector2i(area.size)
	var player: Node2D = level.get_node("Player")
	player.set_physics_process(false)
	var pcam: Camera2D = player.get_node("Camera2D")
	pcam.enabled = false
	var cam := Camera2D.new()
	cam.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	cam.position = area.position
	level.add_child(cam)
	cam.make_current()
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var k := maxi(1, MAX_W / img.get_width())
	if k > 1:
		img.resize(img.get_width() * k, img.get_height() * k, Image.INTERPOLATE_NEAREST)
	var out := ProjectSettings.globalize_path(OUT_DIR).path_join(
		"%02d_%s.png" % [index + 1, GameFlow.LEVEL_IDS[index].substr(3)])
	img.save_png(out)
	print("SHOT %s  %dx%d" % [out, img.get_width(), img.get_height()])
	vp.queue_free()
	await get_tree().process_frame
