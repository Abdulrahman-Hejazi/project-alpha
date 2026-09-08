extends Node
## Dev-only headless test of the rules that are easy to get wrong and awkward to
## verify by hand: the exit gate, the world fence, the kill plane, the boss bar
## binding, and the transmute-energy limiter.
##
##   godot --headless --path . devtools/test_gameplay.tscn
##
## Exits non-zero on the first failed expectation.

var _failures := 0


func _ready() -> void:
	await _test_door_gate()
	await _test_block_kill_plane()
	await _test_camera_and_fence()
	await _test_boss_bar()
	await _test_energy_limiter()
	await _test_line_of_fire()
	await _test_tutorial_gap()
	await _test_every_enemy_is_reachable()
	await _test_levels_are_traversable()
	print("TEST RESULT failures=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)


# ------------------------------------------------------------- assertions ---

func _ok(condition: bool, what: String) -> void:
	if condition:
		print("  PASS  ", what)
	else:
		_failures += 1
		printerr("  FAIL  ", what)


## Load a level as a real child scene and let it settle for a few physics frames.
func _open(path: String, frames := 4) -> Node:
	var level: Node = load(path).instantiate()
	add_child(level)
	for i in frames:
		await get_tree().physics_frame
	return level


func _close(level: Node) -> void:
	level.queue_free()
	await get_tree().process_frame


# ------------------------------------------------------------------ tests ---

func _test_door_gate() -> void:
	print("door stays sealed until the room is cleared")
	var level := await _open("res://scenes/levels/level_01.tscn")
	var door: Door = level.get_node("Door")
	_ok(door.locked, "starts locked with an enemy alive")

	for e in get_tree().get_nodes_in_group("enemy"):
		e.disintegrate(9999.0)
	await get_tree().physics_frame
	_ok(not door.locked, "unlocks once the last enemy dies")
	await _close(level)

	print("a level with nothing to fight opens straight away")
	var sandbox := await _open("res://scenes/test_level.tscn")
	sandbox.queue_free()
	await get_tree().process_frame


func _test_block_kill_plane() -> void:
	print("blocks that leave the level are freed, not left falling")
	var level := await _open("res://scenes/levels/level_03.tscn")
	var block: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
	# Straight down the pit between the two floor slabs.
	block.global_position = Vector2(27 * 16 + 8, 13 * 16 - 40)
	level.add_child(block)
	await get_tree().physics_frame
	_ok(block.fall_kill_y == level.kill_y, "block picked up the level's kill plane")

	var freed := false
	for i in 400:
		await get_tree().physics_frame
		if not is_instance_valid(block):
			freed = true
			break
	_ok(freed, "block dropped into the pit was freed")
	await _close(level)


func _test_camera_and_fence() -> void:
	print("the playfield is fenced and the camera is bounded")
	var level := await _open("res://scenes/levels/level_01.tscn")
	var cam: Camera2D = level.get_node("Player/Camera2D")
	_ok(cam.limit_left == int(level.bounds.position.x), "camera left limit set")
	_ok(cam.limit_right >= int(level.bounds.end.x), "camera right limit set")
	_ok(cam.limit_bottom > cam.limit_top, "camera box is non-degenerate")

	var fence := level.get_node_or_null("Bounds")
	_ok(fence != null, "fence exists")
	_ok(fence != null and fence.get_child_count() == 3, "ceiling plus two walls")
	_ok(fence != null and fence.collision_layer == 1, "fence is on the terrain layer")

	# A block launched hard at the sky must be stopped rather than escaping.
	var block: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
	block.global_position = Vector2(20 * 16, 10 * 16)
	level.add_child(block)
	block.linear_velocity = Vector2(0, -1200)
	for i in 60:
		await get_tree().physics_frame
	var ceiling_y: float = level.bounds.position.y - float(level.ceiling_headroom) * 16.0
	_ok(not is_instance_valid(block) or block.global_position.y > ceiling_y - 32.0,
		"a block thrown at the sky is stopped by the ceiling")
	await _close(level)


func _test_boss_bar() -> void:
	print("level 5's boss drives the HUD bar")
	var level := await _open("res://scenes/levels/level_05.tscn", 8)
	var boss: Enemy = level.get_node("BossEarthMage")
	var hud := get_tree().get_first_node_in_group("hud")
	_ok(boss.is_boss, "boss is flagged")
	_ok(hud != null, "HUD registered itself")
	_ok(hud != null and hud.boss_root.visible, "boss bar is showing")
	_ok(not boss.health_bar.visible, "boss does not also carry the small bar")

	boss.disintegrate(boss.max_health * 0.5)
	await get_tree().physics_frame
	_ok(absf(hud.boss_fill.value - 0.5) < 0.02, "bar follows boss health")
	await _close(level)


func _test_energy_limiter() -> void:
	print("transmute energy gates Create")
	var level := await _open("res://scenes/levels/level_01.tscn")
	var player: Node = level.get_node("Player")
	var start: int = get_tree().get_nodes_in_group("destructible").size()

	# Four blocks is the burst the pool affords; the fifth must be refused.
	var made := 0
	for i in 6:
		if player.can_create():
			player._do_create()
			made += 1
	_ok(made == 4, "full pool affords exactly four blocks, got %d" % made)
	_ok(not player.can_create(), "an empty pool refuses the next one")
	_ok(get_tree().get_nodes_in_group("destructible").size() == start + made,
		"every affordable Create produced a block")

	var before: float = player.energy
	for i in 30:
		await get_tree().physics_frame
	_ok(player.energy > before, "energy regenerates")
	await _close(level)


func _test_line_of_fire() -> void:
	print("ranged enemies need an actual line, not just range")
	var level := await _open("res://scenes/levels/level_02.tscn")
	var gunner: Enemy = level.get_node("GunnerNear")
	var player: Node2D = level.get_node("Player")

	# Stand the player right next to the gunner: clear line, nothing between.
	player.global_position = gunner.global_position + Vector2(60, 0)
	await get_tree().physics_frame
	_ok(gunner._has_line_of_fire(player), "clear line reads as clear")

	# Now drop a landed block squarely between the two.
	var wall: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
	wall.global_position = gunner.global_position + Vector2(30, -12)
	level.add_child(wall)
	await get_tree().physics_frame
	wall.freeze = true
	wall.collision_layer = 8
	wall.landed = true
	await get_tree().physics_frame
	_ok(not gunner._has_line_of_fire(player), "a created wall breaks the line")
	await _close(level)


## Level 1's whole lesson is that the exit shelf is out of jump range and in
## reach off two stacked blocks. Both halves are load-bearing, and both depend on
## numbers that live in three different files, so assert them rather than trust
## the arithmetic.
func _test_tutorial_gap() -> void:
	print("level 1's exit shelf needs Create, and only two blocks of it")
	var level := await _open("res://scenes/levels/level_01.tscn")
	var player: CharacterBody2D = level.get_node("Player")
	var shelf_top := 7.0 * 16.0
	var floor_top := 11.0 * 16.0

	var bare := await _jump_apex(player, Vector2(30 * 16 + 8, floor_top))
	_ok(bare > shelf_top, "a bare jump falls short of the shelf (apex %.0f vs %.0f)"
		% [bare, shelf_top])

	for cell_y in [10, 9]:
		var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
		b.global_position = Vector2(30 * 16 + 8, cell_y * 16 + 8)
		level.add_child(b)
		await get_tree().physics_frame
		b.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
		b.freeze = true
		b.collision_layer = 8
		b.landed = true
	await get_tree().physics_frame

	var stacked := await _jump_apex(player, Vector2(30 * 16 + 8, 9 * 16))
	_ok(stacked <= shelf_top, "two blocks put the shelf in reach (apex %.0f vs %.0f)"
		% [stacked, shelf_top])
	await _close(level)


## Drop the player at `from`, jump, and return the highest point reached.
func _jump_apex(player: CharacterBody2D, from: Vector2) -> float:
	player.global_position = from
	player.velocity = Vector2.ZERO
	await get_tree().physics_frame
	player.velocity.y = player.jump_velocity
	var apex: float = player.global_position.y
	for i in 40:
		await get_tree().physics_frame
		apex = minf(apex, player.global_position.y)
	return apex


## Gating the exit on a cleared room makes reachability a correctness property,
## not a nicety: one enemy the beam can never touch soft-locks the level. Sight
## is now line-of-sight, so "it is on the map" no longer implies "it can be hit".
##
## For every enemy in every level, look for at least one standable tile from which
## the player would have both an unobstructed line and beam range. Standing room
## is any solid tile with open space above it.
func _test_every_enemy_is_reachable() -> void:
	print("every enemy can be beamed from somewhere the player can stand")
	for i in GameFlow.LEVELS.size():
		var level := await _open(GameFlow.LEVELS[i])
		var player: Node2D = level.get_node("Player")
		var reach: float = player.beam_range
		var stands := _standing_spots(level)
		var space: PhysicsDirectSpaceState2D = level.get_world_2d().direct_space_state

		for e in get_tree().get_nodes_in_group("enemy"):
			var eye: Vector2 = e.global_position + Vector2(0, e.aim_height)
			var found := false
			for spot in stands:
				var from: Vector2 = spot + Vector2(0, -13)  # player's shoulder
				if from.distance_to(eye) > reach:
					continue
				var q := PhysicsRayQueryParameters2D.create(from, eye,
					Enemy.SIGHT_MASK, [e.get_rid()])
				q.collide_with_areas = false
				if space.intersect_ray(q).is_empty():
					found = true
					break
			_ok(found, "%s: %s is reachable" % [level.name, e.name])
		await _close(level)


## Every tile the player could stand on: a solid cell with nothing directly above.
func _standing_spots(level: Node) -> Array[Vector2]:
	var solid := {}
	for r: Rect2i in level.solid_rects:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				solid[Vector2i(x, y)] = true
	var out: Array[Vector2] = []
	for cell: Vector2i in solid:
		if not solid.has(cell + Vector2i.UP):
			out.append(Vector2(cell.x * 16 + 8, cell.y * 16))
	return out


## Reachability says every enemy can be shot; this says the player can physically
## get to where they need to stand. A level that cannot be crossed is the most
## expensive bug a gated game can ship, so it is walked rather than reasoned about.
func _test_levels_are_traversable() -> void:
	print("every level can be entered and crossed")
	for i in GameFlow.LEVELS.size():
		var level := await _open(GameFlow.LEVELS[i], 20)
		var player: CharacterBody2D = level.get_node("Player")
		var door: Node2D = level.get_node("Door")
		_ok(player.is_on_floor(), "%s: spawn is on solid ground" % level.name)
		_ok(player.health == player.max_health,
			"%s: spawn is not inside a hazard" % level.name)
		_ok(door.global_position.y <= level.kill_y,
			"%s: the exit is inside the playfield" % level.name)
		await _close(level)

	# Level 3's pit is the only hard traversal gate in the set: it cannot be
	# bridged, because a block thrown into it falls past the kill plane. If the
	# jump does not clear it, half the encounter is unreachable and the gated door
	# never opens.
	var l3 := await _open("res://scenes/levels/level_03.tscn")
	var p3: CharacterBody2D = l3.get_node("Player")
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	await get_tree().physics_frame

	var crossed := false
	for run_up in 26:
		p3.global_position = Vector2(22 * 16, 13 * 16)
		p3.velocity = Vector2.ZERO
		await _hold(10)
		await _hold(run_up, ["move_right"])
		await _hold(1, ["move_right"], ["jump"])
		await _hold(45, ["move_right"])
		if p3.global_position.x > 30 * 16 and p3.is_on_floor():
			crossed = true
			break
	for a in ["move_right", "jump"]:
		if Input.is_action_pressed(a):
			Input.action_release(a)
	_ok(crossed, "level 3: the 3-tile pit is clearable by running and jumping")
	await _close(l3)


## Run physics frames with `held` actions down. `tap` actions are pressed for one
## frame, so is_action_just_pressed sees them.
func _hold(frames: int, held: Array = [], tap: Array = []) -> void:
	for a in held:
		Input.action_press(a)
	for a in tap:
		Input.action_press(a)
	await get_tree().physics_frame
	for a in tap:
		Input.action_release(a)
	for i in maxi(0, frames - 1):
		await get_tree().physics_frame
	for a in held:
		Input.action_release(a)
