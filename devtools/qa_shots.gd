extends Node
## Dev-only: stage specific in-game moments and screenshot them, so the visual
## side of a QA pass is looked at rather than assumed.
##   godot --path . devtools/qa_shots.tscn -- <outdir>

var _dir := "user://"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_dir = args[0]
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


# The sealed exit and its enemy counter, which the player sees every level.
func _sealed_door() -> void:
	var lv := await _stage("res://scenes/levels/level_02.tscn")
	var door: Node2D = lv.get_node("Door")
	var player: CharacterBody2D = lv.get_node("Player")
	player.global_position = door.global_position + Vector2(-56, 0)
	player.set_physics_process(false)
	await _snap("qa_sealed_door")


# Mid-fight: damage numbers, enemy bars, projectiles in the air.
func _combat() -> void:
	var lv := await _stage("res://scenes/levels/level_04.tscn")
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
	var lv := await _stage("res://scenes/levels/level_01.tscn")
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
	var lv := await _stage("res://scenes/levels/level_01.tscn")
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
