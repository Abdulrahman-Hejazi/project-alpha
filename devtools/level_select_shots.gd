extends Node
## Pictures of the level select for review, from made-up progress held only in
## memory (the player's save is never read into them or written).
##
##   godot --path . res://devtools/level_select_shots.tscn   (not headless)
##
## Writes `level_shots/select_<case>.png` at the window's size.

const OUT_DIR := "res://level_shots"
const SCENE := "res://scenes/level_select.tscn"


func _ready() -> void:
	GameFlow.persist = false
	GameFlow._leaving = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	# Part-done tier: tier 1 done (level 3 short of par, level 5's shard found),
	# tier 2 at 2/5 with level 8 to play next and 9 open by skipping.
	await _shoot("part_done", [0, 1, 2, 3, 4, 5, 6], {2: 1}, [], 1, 2, "keyboard")
	# Locked tier: the same save, looking at tier 3.
	await _shoot("locked_tier", [0, 1, 2, 3, 4, 5, 6], {}, [], 2, 0, "gamepad")
	# A locked tier whose GO TO names a long tier (the button grows).
	await _shoot("locked_long_name", [0, 1, 2, 3, 4, 10, 11], {}, [], 3, 0, "keyboard")
	# Fresh save: nothing done.
	await _shoot("fresh_save", [], {}, [], -1, -1, "keyboard")
	GameFlow.records = {}
	get_tree().quit()


func _shoot(name: String, done: Array, over_par: Dictionary, shards: Array,
		tier: int, column: int, device: String) -> void:
	var r := {}
	for i: int in done:
		var par: int = GameFlow.LEVEL_PAR[i]
		var b: int = maxi(par, 0) + int(over_par.get(i, 0))
		var shard: bool = GameFlow.LEVEL_HAS_SHARD[i] and (shards.has(i) or shards.is_empty())
		r[GameFlow.LEVEL_IDS[i]] = {"done": true, "best_creates": b,
			"stars": GameFlow.stars_for(i, b, shard), "shard": shard}
	GameFlow.records = r
	var ls: Control = load(SCENE).instantiate()
	add_child(ls)
	await get_tree().process_frame
	if tier >= 0:
		ls.change_tier(tier)
	if column >= 0:
		ls.column = column
	ls.device = device
	for k in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("%s/select_%s.png" % [OUT_DIR, name]))
	print("shot select_%s.png" % name)
	ls.free()
