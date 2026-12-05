extends Node
## Dev-only: stage specific in-game moments and screenshot them, so the visual
## side of a QA pass is looked at rather than assumed.
##   godot --path . devtools/qa_shots.tscn -- <outdir>
##
## Not headless: --headless renders nothing, so these have to come from a real
## run with a window.

## The combat moments stage in the fixture rather than in a level, because the
## levels are a puzzle tutorial with nothing to fight. See test_gameplay.gd.
const COMBAT := "res://devtools/combat_room.tscn"

var _dir := "user://"

func _ready() -> void:
	# Give up the `current_scene` claim before staging anything. A staged player
	# standing on an exit navigates for real, and the scene change frees
	# whatever is current - which is this node, mid-await. Level 3's secret sits
	# two tiles past its door and found that the hard way.
	get_tree().current_scene = null
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_dir = args[0]
	await _tutorial()
	await _secret()
	await _balance()
	await _sealed_door()
	await _combat()
	await _tower()
	await _block_on_player()
	get_tree().quit()


func _stage(path: String) -> Node:
	for c in get_children():
		c.queue_free()
	await get_tree().process_frame
	var lv: Node = load(path).instantiate()
	add_child(lv)
	for i in 8:
		await get_tree().physics_frame
	return lv


func _snap(name: String, frames := 30) -> void:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var out := _dir.path_join(name + ".png")
	img.save_png(out)
	print("SHOT ", out)


# One frame of each tutorial level at its spawn. These are the shots that get
# looked at after a level is edited: a map that is wrong is obvious in a picture
# and invisible in an assertion.
func _tutorial() -> void:
	for i in GameFlow.LEGACY_LEVELS.size():
		var lv := await _stage(GameFlow.LEGACY_LEVELS[i])
		var player: CharacterBody2D = lv.get_node("Player")
		player.set_physics_process(false)
		await _snap("qa_level_%02d" % (i + 1), 12)


# Level 3's hidden room, before and after. The whole mechanic is "can the player
# tell there is something there", which is a question about pixels and nothing
# else - an assertion that the cover faded says nothing about whether the reveal
# reads.
func _secret() -> void:
	var lv := await _stage(GameFlow.LEGACY_LEVELS[2])
	var room: HiddenRoom = lv.get_node("HiddenRoom")
	var player: CharacterBody2D = lv.get_node("Player")
	# Clear of the exit, which is eight pixels to the left of here.
	player.global_position = Vector2(624, 208)
	player.set_physics_process(false)
	await _snap("qa_secret_sealed", 12)
	for w: BreakableWall in lv.breakable_walls():
		if absf(w.position.x - (room.global_position.x - 8.0)) < 1.0:
			w.disintegrate(9999.0)
	for i in 60:
		await get_tree().physics_frame
	await _snap("qa_secret_open", 12)


# Level 5's balance, loaded and tipped. The one thing in the game whose state is
# a physical arrangement rather than a number, so it is worth a picture: if the
# arm, the pans and the pile disagree about which way it is leaning, that shows
# up here and nowhere else.
func _balance() -> void:
	var lv := await _stage(GameFlow.LEGACY_LEVELS[4])
	var scale: BalanceScale = lv.get_node("Scale")
	var tray: Node2D = scale.get_node("PanLeft")
	var lift: Node2D = scale.get_node("PanRight")
	var player: CharacterBody2D = lv.get_node("Player")
	for i in 4:
		var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
		lv.add_child(b)
		b.global_position = tray.global_position + Vector2([-16.0, 0.0, 16.0, 0.0][i], -40.0)
		for f in 30:
			await get_tree().physics_frame
	player.global_position = lift.global_position + Vector2(0, 2)
	for f in 120:
		await get_tree().physics_frame
	await _snap("qa_balance", 6)


# The sealed exit and its enemy counter, which a gated room shows the player.
func _sealed_door() -> void:
	var lv := await _stage(COMBAT)
	var door: Node2D = lv.get_node("Door")
	var player: CharacterBody2D = lv.get_node("Player")
	player.global_position = door.global_position + Vector2(-56, 0)
	player.set_physics_process(false)
	await _snap("qa_sealed_door")


# Mid-fight: damage numbers, enemy bars, projectiles in the air.
func _combat() -> void:
	var lv := await _stage(COMBAT)
	var mage: Enemy = lv.get_node("FireMage")
	var player: CharacterBody2D = lv.get_node("Player")
	player.global_position = mage.global_position + Vector2(-90, 0)
	for i in 20:
		await get_tree().physics_frame
	mage.disintegrate(18.0)
	player.take_damage(9.0)
	await _snap("qa_combat", 6)


# A block tower against the ceiling: the QA-4 fix, seen rather than asserted.
func _tower() -> void:
	var lv := await _stage(GameFlow.LEGACY_LEVELS[0])
	var player: CharacterBody2D = lv.get_node("Player")
	player.global_position = Vector2(20 * 16 + 8, 11 * 16)
	player.set_physics_process(false)
	var col := 22 * 16 + 8
	for row in range(0, 11):
		var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
		b.global_position = Vector2(col, float(10 - row) * 16.0 + 8.0)
		lv.add_child(b)
		await get_tree().physics_frame
		b.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
		b.freeze = true
		b.collision_layer = 8
		b.landed = true
	await _snap("qa_tower")


# A block landed in the player's own cell: the P3 draw-order fix, which is
# entirely a visual claim and so is worth a pixel rather than an assertion. The
# player carries z_index = 1, so they should read as standing *in front of* the
# block even though the block is added to the level after them.
func _block_on_player() -> void:
	var lv := await _stage(GameFlow.LEGACY_LEVELS[0])
	var player: CharacterBody2D = lv.get_node("Player")
	player.global_position = Vector2(18 * 16 + 8, 11 * 16)
	for i in 10:
		await get_tree().physics_frame
	player.set_physics_process(false)

	var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
	b.global_position = player.global_position + Vector2(0, -8)
	lv.add_child(b)
	await get_tree().physics_frame
	b.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	b.freeze = true
	b.collision_layer = 8
	b.landed = true
	b.global_position = (b.global_position - Vector2(8, 8)).snapped(Vector2(16, 16)) 		+ Vector2(8, 8)
	await _snap("qa_block_on_player")
