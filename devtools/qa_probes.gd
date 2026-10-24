extends Node
## Dev-only. One live reproduction per defect recorded in TODO.md's "Bugs found in
## testing" section, so each of them can be re-checked in one run rather than
## re-derived. Prints REPRO for a defect still present, CLEAR for one that is not.
##
##   godot --headless --path . devtools/qa_probes.tscn
##
## Written from reading the code rather than from stumbling into things; the
## melee-reach map in particular is what turned "cover seems unreliable" into an
## exact statement of when it fails.
##
## Every enemy here comes from `devtools/combat_room.tscn`, not from a level.
## These probes used to borrow level 1's melee and level 2's gunner, which tied a
## bug-regression suite to level design: the five levels are a puzzle tutorial
## with nothing to fight in them now, and the probes would simply have stopped
## reproducing anything. The fixture is a flat hall with a pit, a ledge, a gated
## exit and one of each archetype. `_solo()` frees everything but the one under
## test, because a full roster will otherwise write your measurement for you.
const COMBAT := "res://devtools/combat_room.tscn"
## A level used only as somewhere with a floor, a player and no enemies - the
## probes that are about blocks rather than about enemies.
const QUIET := "res://scenes/levels/level_01.tscn"

## Probes that trigger GameFlow navigation defer a real scene change, which frees
## the current scene - and this node *is* the current scene, so the awaits after
## it would never resume and the run would hang. Giving up the `current_scene`
## claim leaves us an ordinary child of the tree root, like an autoload: scene
## changes then come and go around the harness instead of deleting it, and no
## probe has to be kept last.
func _ready() -> void:
	get_tree().current_scene = null

	await _probe_melee_vertical_reach()
	await _probe_standing_in_a_sealed_door()
	await _probe_friendly_fire_reality()
	await _probe_cover_actually_covers()
	await _probe_gunner_through_adjacent_wall()
	await _probe_cover_adjacent_vs_buried()
	await _map_melee_reach()
	await _block_on_own_head()
	await _draw_order()
	await _probe_enemy_counted_twice()
	await _probe_cap_evicts_the_floor()
	await _probe_sandbox_death_identity()   # navigates, harmlessly now
	await _probe_death_at_the_exit()        # navigates too
	get_tree().quit()


func _say(repro: bool, what: String) -> void:
	print(("  REPRO  " if repro else "  CLEAR  "), what)


func _open(path: String, frames := 6) -> Node:
	var level: Node = load(path).instantiate()
	add_child(level)
	for i in frames:
		await get_tree().physics_frame
	return level


func _close(level: Node) -> void:
	level.queue_free()
	await get_tree().process_frame


## Free every enemy in the fixture but one, and hand it back.
##
## Without this each probe measures the whole roster: "the melee enemy hit the
## player" is true of any room where *something* hit the player, and a gunner
## two zones away is enough to make the melee probe lie.
func _solo(keep: String) -> Node:
	var kept: Node = null
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.name == keep:
			kept = e
		else:
			e.free()
	await get_tree().physics_frame
	return kept


## A probe that legitimately triggers GameFlow navigation leaves a whole level
## loaded behind it, and now that the harness survives the scene change that
## level would outlive the probe. Left in the tree it poisons everything after
## it - a second node in the "player" group is enough to make an enemy chase the
## wrong player - so drop it before moving on.
func _discard_navigation() -> void:
	await get_tree().process_frame   # let the deferred change_scene land
	var landed: Node = get_tree().current_scene
	if landed:
		landed.free()
	get_tree().current_scene = null
	await get_tree().process_frame


# 1. Enemy._physics_process measures the gap to the player as absf(to_player.x).
#    Y is dropped entirely, so a melee enemy's "contact range" is an infinitely
#    tall column rather than a circle. Standing on a block directly above one
#    should therefore still take hits.
func _probe_melee_vertical_reach() -> void:
	print("\n== melee attack range ignores vertical distance")
	var lv := await _open(COMBAT)
	var enemy: Enemy = await _solo("HumanMelee")
	var player: CharacterBody2D = lv.get_node("Player")

	# Park the player 4 tiles straight up: far out of arm's reach, same column.
	player.global_position = enemy.global_position + Vector2(0, -64)
	player.set_physics_process(false)  # hold the position; we are testing the enemy
	var before: float = player.health
	for i in 240:
		await get_tree().physics_frame
	var took: float = before - player.health
	_say(took > 0.0, "melee enemy hit the player standing 64px above it (%.0f damage)"
		% took)
	await _close(lv)


# 2. Door only reacts to body_entered. Clearing the last enemy while already
#    standing in the doorway should leave the door inert until you step out.
func _probe_standing_in_a_sealed_door() -> void:
	print("\n== clearing the room while standing in the sealed door")
	var lv := await _open(COMBAT)
	var door: Door = lv.get_node("Door")
	var player: CharacterBody2D = lv.get_node("Player")
	var before: int = GameFlow.current

	player.set_physics_process(false)
	player.global_position = door.global_position
	for i in 10:
		await get_tree().physics_frame
	for e in get_tree().get_nodes_in_group("enemy"):
		e.disintegrate(9999.0)
	for i in 30:
		await get_tree().physics_frame
	_say(not door.locked and GameFlow.current == before,
		"door unlocked but did not fire while the player was already inside it")
	GameFlow.current = before
	await _close(lv)
	await _discard_navigation()


# 3. player_died() used to clamp `current` (negative outside a level) to 0, so
#    dying in the Sandbox was reported and retried as level 1. The sandbox now
#    carries its own index; this asserts it is not folded back into level 1.
func _probe_sandbox_death_identity() -> void:
	print("\n== dying in the Sandbox")
	var before: int = GameFlow.current
	GameFlow.current = GameFlow.SANDBOX_INDEX  # what open_sandbox() leaves behind
	GameFlow.player_died("fall")
	var named := GameFlow.level_name(GameFlow.died_on)
	_say(GameFlow.died_on == 0,
		"death in the sandbox is reported as '%s', and Retry would load it" % named)
	GameFlow.current = before
	await _discard_navigation()


# 5. The line-of-fire fix is described as stopping enemies shooting each other.
#    Check what a shot actually does to an ally, since Projectile's mask decides
#    that, not the aiming code.
func _probe_friendly_fire_reality() -> void:
	print("\n== what an enemy shot actually does to another enemy")
	var lv := await _open(COMBAT)
	var shooter: Enemy = lv.get_node("GunnerLedge")
	var victim: Enemy = lv.get_node("MeleeFront")
	var before: float = victim._health

	var shot: Area2D = load("res://scenes/projectile.tscn").instantiate()
	shot.configure(Enemy.SHOTS["bullet"], 2, Vector2.RIGHT, 25.0, 120.0, 0.0)
	shot.global_position = victim.global_position + Vector2(-40, -12)
	lv.add_child(shot)
	for i in 60:
		await get_tree().physics_frame
	print("     projectile collision_mask=%d (enemy layer is 4)"
		% load("res://scenes/projectile.tscn").instantiate().collision_mask)
	_say(victim._health < before,
		"a shot fired into an ally damaged it (%.0f -> %.0f)"
			% [before, victim._health])
	await _close(lv)


# 6. The design pitch is "Create a wall for cover". Sight is a ray from the
#    enemy's eye, and a ray that *starts inside* a collider reports no hit by
#    default. An enemy standing next to a block column it is partly buried in may
#    therefore see straight through it - and melee's range check ignores Y, so it
#    can also swing straight up through it.
func _probe_cover_actually_covers() -> void:
	print("\n== does standing on your own blocks protect you from a melee enemy")
	var lv := await _open(COMBAT)
	var enemy: Enemy = await _solo("HumanMelee")
	var player: CharacterBody2D = lv.get_node("Player")
	var floor_y: float = enemy.global_position.y
	# Fix the column up front. The enemy patrols while the blocks go in, so
	# re-reading its position between placements scattered the "tower" sideways:
	# the two blocks ended up side by side 70px from where the enemy finished,
	# and the probe was really measuring a player with nothing above them.
	var col: float = enemy.global_position.x

	# Two blocks stacked in the enemy's own column, player on top of them.
	for cell in [1, 2]:
		var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
		b.global_position = Vector2(col, floor_y - float(cell) * 16.0 + 8.0)
		lv.add_child(b)
		await get_tree().physics_frame
		b.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
		b.freeze = true
		b.collision_layer = 8
		b.landed = true
	await get_tree().physics_frame

	player.global_position = Vector2(col, floor_y - 32.0)
	player.set_physics_process(false)
	var before: float = player.health
	for i in 240:
		# Hold the enemy at the foot of the tower: the question is whether the
		# blocks stop it, not whether it happens to wander off.
		enemy.global_position = Vector2(col, floor_y)
		await get_tree().physics_frame
	var took: float = before - player.health
	_say(took > 0.0,
		"player on a 2-block tower directly above a melee enemy took %.0f damage "
		% took + "through the blocks")
	_say(enemy._can_see(player),
		"the enemy still reports line of sight through the block column "
		+ "(after 4s of free movement it sits %+.0f,%+.0f from the player)"
			% [enemy.global_position.x - player.global_position.x,
				enemy.global_position.y - player.global_position.y])
	await _close(lv)


# 7. Same question for a gunner: can it shoot a player standing behind a wall it
#    is itself standing against?
func _probe_gunner_through_adjacent_wall() -> void:
	print("\n== can a gunner shoot through a wall it is standing against")
	var lv := await _open(COMBAT)
	var gunner: Enemy = await _solo("GunnerNear")
	var player: CharacterBody2D = lv.get_node("Player")
	var floor_y: float = gunner.global_position.y

	# A block column immediately in front of the gunner, player just behind it.
	for cell in [1, 2]:
		var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
		b.global_position = Vector2(gunner.global_position.x + 16.0,
			floor_y - float(cell) * 16.0 + 8.0)
		lv.add_child(b)
		await get_tree().physics_frame
		b.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
		b.freeze = true
		b.collision_layer = 8
		b.landed = true
	await get_tree().physics_frame

	player.global_position = Vector2(gunner.global_position.x + 40.0, floor_y)
	player.set_physics_process(false)
	await get_tree().physics_frame
	_say(gunner._has_line_of_fire(player),
		"gunner reports a clear shot through the block wall in front of it")
	var before: float = player.health
	for i in 240:
		await get_tree().physics_frame
	var took: float = before - player.health
	_say(took > 0.0, "and actually landed %.0f damage through it" % took)
	await _close(lv)


# 8. Narrow down probe 6: is the see-through-blocks case only reachable when the
#    enemy is buried inside the block, or does ordinary adjacent cover leak too?
#    This is the difference between "a niche placement bug" and "cover is broken".
func _probe_cover_adjacent_vs_buried() -> void:
	print("\n== cover: enemy beside the tower vs enemy inside it")
	for buried in [false, true]:
		var lv := await _open(COMBAT)
		var enemy: Enemy = await _solo("HumanMelee")
		var player: CharacterBody2D = lv.get_node("Player")
		var floor_y: float = enemy.global_position.y
		# Tower either in the enemy's own column, or one tile to its right.
		var col: float = enemy.global_position.x + (0.0 if buried else 16.0)
		for cell in [1, 2]:
			var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
			b.global_position = Vector2(col, floor_y - float(cell) * 16.0 + 8.0)
			lv.add_child(b)
			await get_tree().physics_frame
			b.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
			b.freeze = true
			b.collision_layer = 8
			b.landed = true
		await get_tree().physics_frame

		player.global_position = Vector2(col, floor_y - 32.0)
		player.set_physics_process(false)
		await get_tree().physics_frame
		var label := "enemy INSIDE the block column" if buried else "enemy BESIDE it"
		_say(enemy._can_see(player), "%s: enemy reports sight of the player on top"
			% label)
		await _close(lv)


func _map_melee_reach() -> void:
	print("\n== melee reach vs a player standing on a block step")
	print("   attack_range=22px, measured as a true distance, so the in-range")
	print("   column below is the old horizontal-only test kept for comparison.")
	print("   height  dx      sight   in-range   damage over 2s")
	for probe in [[1, 0], [1, 8], [1, 16], [1, 20], [1, 24], [2, 0], [2, 16],
			[2, 20], [2, 24], [3, 0], [3, 16], [3, 20], [0, 16]]:
		var tower: int = probe[0]
		var dx: int = probe[1]
		var lv: Node = load(COMBAT).instantiate()
		add_child(lv)
		for i in 6:
			await get_tree().physics_frame
		var enemy: Enemy = await _solo("HumanMelee")
		var player: CharacterBody2D = lv.get_node("Player")
		var floor_y: float = enemy.global_position.y
		var col: float = enemy.global_position.x + 200.0  # clear of the start pos

		for cell in range(1, tower + 1):
			var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
			b.global_position = Vector2(col, floor_y - float(cell) * 16.0 + 8.0)
			lv.add_child(b)
			await get_tree().physics_frame
			b.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
			b.freeze = true
			b.collision_layer = 8
			b.landed = true

		player.global_position = Vector2(col, floor_y - float(tower) * 16.0)
		player.set_physics_process(false)
		enemy.set_physics_process(false)   # pin it; we are probing geometry
		enemy.global_position = Vector2(col + float(dx), floor_y)
		await get_tree().physics_frame

		var sight: bool = enemy._can_see(player)
		var in_range: bool = absf(player.global_position.x
			- enemy.global_position.x) <= enemy.attack_range
		# Now let the enemy act, still pinned in place.
		enemy.set_physics_process(true)
		var before: float = player.health
		for i in 120:
			enemy.global_position = Vector2(col + float(dx), floor_y)
			await get_tree().physics_frame
		var took: float = before - player.health
		print("   %dx16   %+4dpx   %-5s   %-8s   %.0f"
			% [tower, dx, sight, in_range, took])

		lv.queue_free()
		await get_tree().process_frame


func _block_on_own_head() -> void:
	print("
== dropping a created block into the cell you are standing in")
	var lv: Node = load(QUIET).instantiate()
	add_child(lv)
	for i in 6:
		await get_tree().physics_frame
	var player: CharacterBody2D = lv.get_node("Player")

	# Open floor, deliberately. The first version of this probe stood the player
	# at x=296, which is 19px from a wall - so once the block shoved them 13px
	# clear they had 6px of run left, and the probe called that "pinned". Give
	# them room, or this measures the wall instead of the block.
	var start := Vector2(100.0, 11 * 16)
	player.global_position = start
	for i in 10:
		await get_tree().physics_frame
	var cell := player.global_position

	# Spawn a block squarely on the player and freeze it there, which is what a
	# straight-down throw at your own feet resolves to after the grid snap.
	var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
	b.global_position = cell + Vector2(0, -8)
	lv.add_child(b)
	for i in 2:
		await get_tree().physics_frame
	b.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	b.freeze = true
	b.collision_layer = 8
	b.landed = true
	b.global_position = (b.global_position - Vector2(8, 8)).snapped(Vector2(16, 16)) 		+ Vector2(8, 8)
	for i in 10:
		await get_tree().physics_frame

	# The precondition is that the block really did land on the cell the player
	# was standing in - measured against where they *were*, not where they are.
	# Physics ejects them sideways the moment it lands, so comparing against
	# their current position tests the ejection and calls a successful stage a
	# failure (the old check missed by 0.07px and printed the wrong verdict).
	# Within half a tile, i.e. the block's 16px cell still contains the spot the
	# player was standing on. It will not be a 0px match: blocks snap to the
	# 16px grid and the player does not, so a few px of offset is the snap doing
	# its job, not a miss.
	var landed_on_player: bool = absf(b.global_position.x - cell.x) < 8.0
	print("     block landed %.0fpx from the cell the player occupied; they were "
		% absf(b.global_position.x - cell.x)
		+ "pushed %.0fpx clear of it" % absf(player.global_position.x - cell.x))
	if not landed_on_player:
		_say(true, "STAGING FAILED - the block missed the player's cell entirely")
		lv.queue_free()
		await get_tree().process_frame
		return

	# Can they walk out of it? A block in your cell displaces you; the question
	# is whether it *holds* you. Anything short of a clear run is the defect.
	Input.action_press("move_right")
	var before: float = player.global_position.x
	for i in 90:
		await get_tree().physics_frame
	Input.action_release("move_right")
	var moved: float = player.global_position.x - before
	_say(moved < 32.0,
		"player moved only %.0fpx in 1.5s of holding right - a block in your "
		% moved + "own cell holds you there")

	# And can they beam their way out regardless? Disintegrate costs no energy
	# (player.gd spends only on Create), so this is the guaranteed escape.
	b.disintegrate(9999.0)
	await get_tree().physics_frame
	_say(is_instance_valid(b),
		"the block survived a full-power Disintegrate, so beaming out is not a "
		+ "guaranteed escape")

	lv.queue_free()
	await get_tree().process_frame


func _draw_order() -> void:
	print("\n== draw order of created blocks against the player")
	var lv: Node = load(QUIET).instantiate()
	add_child(lv)
	for i in 6:
		await get_tree().physics_frame
	var player: CharacterBody2D = lv.get_node("Player")
	var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
	lv.add_child(b)
	await get_tree().physics_frame
	print("     player z_index=%d, child index=%d" % [player.z_index,
		player.get_index()])
	print("     block  z_index=%d, child index=%d" % [b.z_index, b.get_index()])
	# Later child index means drawn later, so a block added after the player wins
	# any overlap - unless z_index breaks the tie first. The comparison has to be
	# `>=`: the block only draws over the player while its z_index is no *lower*
	# than theirs. (Written `<=` originally, which was true only because both
	# sat at 0 and would have stayed REPRO after the fix.)
	_say(b.get_index() > player.get_index() and b.z_index >= player.z_index,
		"blocks are added after the player and do not sit below them in "
		+ "z_index, so a block sharing the player's cell draws over them")
	lv.queue_free()
	await get_tree().process_frame


# 11. Enemy.disintegrate() has no guard once _health is already <= 0, and
#     _fall_out() emits `killed` unconditionally, so an enemy finished by the
#     beam that also crosses the kill plane emits `killed` twice.
#     Level._on_enemy_down() counts emissions, not bodies, so the exit can
#     unlock with enemies still alive. The door hint shows the slip first.
func _probe_enemy_counted_twice() -> void:
	print("
== an enemy killed by the beam that also falls out of the level")
	var lv := await _open(COMBAT)
	var door: Door = lv.get_node("Door")
	var victim: Enemy = null
	for e in get_tree().get_nodes_in_group("enemy"):
		victim = e
		break
	if victim == null:
		_say(false, "SKIPPED - the fixture had no enemies")
		await _close(lv)
		return

	# Below the kill plane and dead in the same beat: the ordinary case is an
	# enemy beamed off a created block as it drops into the pit.
	victim.global_position = Vector2(victim.global_position.x, lv.kill_y + 1.0)
	victim.disintegrate(999999.0)
	for i in 20:
		await get_tree().physics_frame

	var alive: int = get_tree().get_nodes_in_group("enemy").size()
	print("     %d enemies still alive, door hint reads '%s'" % [alive, door.label.text])
	_say(door.label.text != "%d left" % alive,
		"one death took two off the counter, so the exit opens early")
	await _close(lv)


# 12. Player._do_create() evicts the oldest block once max_created_blocks is
#     exceeded, without caring whether the player is standing on it. Over a pit
#     that is fatal, and the cap is reachable in ordinary play: the energy pool
#     is a rate limit, not a total.
func _probe_cap_evicts_the_floor() -> void:
	print("
== creating past the block cap while stood on your own oldest block")
	var lv := await _open(QUIET)
	var player: CharacterBody2D = lv.get_node("Player")

	var under: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
	under.global_position = Vector2(104, 152)
	lv.add_child(under)
	await get_tree().physics_frame
	under.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	under.freeze = true
	under.collision_layer = 8
	under.landed = true
	under.global_position = Vector2(104, 152)
	player._blocks.append(under)
	under.tree_exited.connect(func(): player._blocks.erase(under))
	player.global_position = Vector2(104, 142)
	for i in 20:
		await get_tree().physics_frame
	if player.global_position.y > 170.0:
		_say(false, "SKIPPED - could not perch the player on the block")
		await _close(lv)
		return

	for n in player.max_created_blocks:
		player.energy = 99999.0
		player.aim_dir = Vector2(1, 0)
		player._do_create()
		await get_tree().physics_frame
	for i in 30:
		await get_tree().physics_frame

	var gone: bool = not is_instance_valid(under)
	print("     oldest block freed=%s, player now at y=%.0f (was 144)"
		% [gone, player.global_position.y])
	_say(gone and player.global_position.y > 170.0,
		"the cap deleted the block under the player and dropped them")
	await _close(lv)


# 13. GameFlow has no latch for "a transition is already queued", and the door
#     never checks whether the body entering it is dead. Dying in the same frame
#     you reach the open exit therefore lands somewhere it should not.
func _probe_death_at_the_exit() -> void:
	print("
== dying in the same frame you step into the open exit")
	var before: int = GameFlow.current
	# Level 2 rather than the fixture: the claim is about a door the player can
	# actually walk into, and a tutorial exit is open from the first frame, which
	# is precisely the case that used to advance the level for a corpse.
	var lv := await _open("res://scenes/levels/level_02.tscn")
	GameFlow.current = 1                       # as if we were playing level 2
	var player: CharacterBody2D = lv.get_node("Player")
	var door: Door = lv.get_node("Door")
	for e in get_tree().get_nodes_in_group("enemy"):
		e.disintegrate(999999.0)
	for i in 10:
		await get_tree().physics_frame

	player.take_damage(999999.0)               # lethal, then the door fires
	door._on_body_entered(player)
	for i in 10:
		await get_tree().physics_frame

	print("     after dying at level 2's exit: GameFlow.current=%d, died_on=%d"
		% [GameFlow.current, GameFlow.died_on])
	_say(GameFlow.current != -1,
		"the door advanced the level for a dead player instead of leaving the "
		+ "death screen to it")
	GameFlow.current = before
	await _close(lv)
	await _discard_navigation()
