extends Node
## Dev-only headless test of the rules that are easy to get wrong and awkward to
## verify by hand: the exit gate, the world fence, the kill plane, the boss bar
## binding, the transmute-energy limiter, and what each tutorial level actually
## asks of the player.
##
##   godot --headless --path . devtools/test_gameplay.tscn
##
## Exits non-zero on the first failed expectation.

## The five levels are a puzzle tutorial with nothing to fight in them, so the
## rules that are *about* enemies - the exit gate, line of fire, reachability -
## need a room that has some. This is that room: a flat hall with a pit, a ledge,
## a gated exit, and one of each archetype spaced far enough apart that a test
## can keep one and free the rest (see `_solo`).
##
## It is a fixture, not a level. It is not on the level chain, nothing navigates
## to it, and redesigning a level can no longer break a combat assertion - which
## is what used to happen, because every one of these tests borrowed its enemies
## from whichever level happened to have the right archetype.
const COMBAT := "res://devtools/combat_room.tscn"
const SANDBOX := "res://scenes/test_level.tscn"

var _failures := 0


func _ready() -> void:
	await _test_door_gate()
	await _test_block_kill_plane()
	await _test_camera_and_fence()
	await _test_boss_bar()
	await _test_tutorial_is_peaceful()
	await _test_tutorial_barriers()
	await _test_out_of_bounds_shade()
	await _test_hidden_room()
	await _test_tutorial_is_solvable()
	await _test_energy_limiter()
	await _test_create_does_not_pass_walls()
	await _test_block_falling_on_the_player()
	await _test_player_and_enemies_collide()
	await _test_door_blocked_hint()
	await _test_crates()
	await _test_level5_cannon()
	await _test_line_of_fire()
	await _test_tutorial_gap()
	await _test_every_enemy_is_reachable()
	await _test_levels_are_traversable()
	await _test_guard_and_parry()
	await _test_cannon()
	await _test_potion()
	await _test_breakable_walls()
	await _test_sandbox_prototype()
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


## Free every enemy in the fixture but one.
##
## The roster is deliberately full, which makes it a hazard: a measurement about
## one archetype is written by whichever one happens to be in range, and this
## project has already shipped a probe that read another cannon's shot as its
## own. Pick the enemy under test and clear the room around it.
func _solo(keep: String) -> Node:
	var kept: Node = null
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.name == keep:
			kept = e
		else:
			e.free()
	await get_tree().physics_frame
	return kept


# ------------------------------------------------------------------ tests ---

func _test_door_gate() -> void:
	print("door stays sealed until the room is cleared")
	var level := await _open(COMBAT)
	var door: Door = level.get_node("Door")
	_ok(door.locked, "starts locked with enemies alive")

	for e in get_tree().get_nodes_in_group("enemy"):
		e.disintegrate(9999.0)
	for i in 4:
		await get_tree().physics_frame
	_ok(not door.locked, "unlocks once the last enemy dies")
	await _close(level)

	# The other half of the same rule, and the one the tutorial depends on: a
	# room with nothing to clear must not hold its exit shut waiting for a fight
	# that is never coming.
	print("a level with nothing to fight opens straight away")
	var tutorial := await _open(GameFlow.LEGACY_LEVELS[0])
	var exit: Door = tutorial.get_node("Door")
	_ok(not exit.locked, "level 1's exit is open from the first frame")
	await _close(tutorial)


func _test_block_kill_plane() -> void:
	print("blocks that leave the level are freed, not left falling")
	var level := await _open(COMBAT)
	var block: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
	# Straight down the pit between the fixture's two floor slabs. The pit is in
	# the fixture rather than in a level because no tutorial level has one: a
	# bottomless hole eats the blocks a puzzle is solved with.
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
	var level := await _open(GameFlow.LEGACY_LEVELS[0])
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
	print("a flagged enemy drives the HUD boss bar")
	# No level has a boss any more - the Archmage went when the project turned
	# toward puzzles, and the opening five are now a tutorial with nothing in
	# them to fight - but the boss bar is still a working mechanism and is worth
	# keeping covered. So the test makes its own boss rather than borrowing one,
	# and hosts it in a quiet room where nothing else can touch the HUD.
	var level := await _open(GameFlow.LEGACY_LEVELS[0], 8)
	var boss: Enemy = load("res://scenes/enemy.tscn").instantiate()
	boss.is_boss = true
	boss.display_name = "TEST BOSS"
	boss.max_health = 200.0
	level.add_child(boss)
	boss.global_position = level.get_node("Player").global_position + Vector2(64, -8)
	for i in 4:
		await get_tree().physics_frame

	var hud := get_tree().get_first_node_in_group("hud")
	_ok(boss.is_boss, "the enemy is flagged as a boss")
	_ok(hud != null, "HUD registered itself")
	_ok(hud != null and hud.boss_root.visible, "boss bar is showing")
	_ok(not boss.health_bar.visible, "boss does not also carry the small bar")

	boss.disintegrate(boss.max_health * 0.5)
	await get_tree().physics_frame
	_ok(absf(hud.boss_fill.value - 0.5) < 0.02, "bar follows boss health")
	await _close(level)


## What the rework is: the opening five levels are a puzzle tutorial, and a
## tutorial with a fight in it is teaching a different game. Asserted for all
## five rather than for level 5 alone, because "nothing to fight" is now the rule
## for the whole opening run rather than a fact about one redesigned room.
##
## The two tile assertions belong here for the same reason. A level whose map is
## painted from `solid_rects` at `_ready()` cannot be checked by opening it in
## the editor - the scene shows an empty layer and the shape only exists while
## the game is running - so "the tiles are in the scene" is a property of these
## levels, not an implementation detail.
func _test_tutorial_is_peaceful() -> void:
	print("the five tutorial levels have nothing to fight, and carry their own tiles")
	for i in GameFlow.LEGACY_LEVELS.size():
		var level := await _open(GameFlow.LEGACY_LEVELS[i], 6)
		var enemies := get_tree().get_nodes_in_group("enemy")
		_ok(enemies.is_empty(), "%s: no enemies (%d)" % [level.name, enemies.size()])
		_ok(not level.door_needs_clear,
			"%s: the exit is not gated on an encounter" % level.name)
		var door: Door = level.get_node("Door")
		_ok(not door.locked, "%s: so it starts open - the route is the lock" % level.name)
		_ok(level.solid_rects.is_empty(),
			"%s: nothing is painted from a rect list at load" % level.name)
		var cells: int = level.ground.get_used_cells().size()
		_ok(cells > 0, "%s: tiles are authored in the scene (%d cells)"
			% [level.name, cells])
		await _close(level)


## Each tutorial level has exactly one thing between the player and the exit,
## and every one of them is a relationship between numbers that live in
## different files: jump height and gravity in `player.gd`, the map in the
## scene. A level whose obstacle can be walked around teaches nothing, and that
## is invisible from the editor - the hole you can slip through looks the same
## as the wall you cannot.
##
## So each barrier is asserted against what the player can actually do, rather
## than against the number it was designed from.
func _test_tutorial_barriers() -> void:
	print("every tutorial level's obstacle actually obstructs")

	# Level 1 and level 5 end on a shelf out of jump range. How far out, and
	# that stacking fixes it, is _test_tutorial_gap.
	for i in [0, 4]:
		var lv := await _open(GameFlow.LEGACY_LEVELS[i])
		var p: CharacterBody2D = lv.get_node("Player")
		var rise := _rise_to_exit(lv)
		_ok(rise > _jump_height(p),
			"%s: the exit stands %.0fpx up, a jump reaches %.0fpx"
				% [lv.name, rise, _jump_height(p)])
		await _close(lv)

	# Levels 2 and 5 are split by a ditch wider than a running jump.
	for i in [1, 4]:
		var lv := await _open(GameFlow.LEGACY_LEVELS[i])
		var p: CharacterBody2D = lv.get_node("Player")
		var gap := _widest_gap(lv)
		_ok(float(gap) * 16.0 > _jump_reach(p),
			"%s: the ditch is %d tiles, a running jump clears %.1f"
				% [lv.name, gap, _jump_reach(p) / 16.0])
		await _close(lv)

	# Levels 3, 4 and 5 put something in the way that has to be unmade. Count
	# every plug as solid and the exit sits in a different pocket of air than the
	# spawn; count them as air and it is reachable. The difference between those
	# two answers is the right hand, and it is also the proof that there is no
	# way around: a gap anywhere else in the wall would show up as the exit being
	# reachable with the plugs still standing.
	for i in [2, 3, 4]:
		var lv := await _open(GameFlow.LEGACY_LEVELS[i])
		var spawn := _standing_cell(lv.get_node("Player"))
		var exit := _standing_cell(lv.get_node("Door"))
		_ok(not _air_from(lv, spawn, true).has(exit),
			"%s: the exit is sealed off while the plugs stand" % lv.name)
		_ok(_air_from(lv, spawn, false).has(exit),
			"%s: and reachable once they are gone" % lv.name)
		await _close(lv)


## The edge of the world has to be visible from inside it.
##
## The brick background is a `CanvasLayer` that fills the screen whether or not
## there is any level behind it, so the void above a short level used to look
## exactly like the room the player was standing in. The shade is built from the
## same rect the fence and the camera limits come from, and the test is that all
## three still agree - three descriptions of one boundary is two too many.
func _test_out_of_bounds_shade() -> void:
	print("everything outside the playfield is greyed out")
	for i in GameFlow.LEGACY_LEVELS.size():
		var level := await _open(GameFlow.LEGACY_LEVELS[i], 4)
		var shade: OutOfBounds = level.get_node_or_null("Outside")
		_ok(shade != null, "%s: has an out-of-bounds shade" % level.name)
		if shade != null:
			_ok(shade.play_area == level.play_area(),
				"%s: and it is drawn from the level's own play area" % level.name)
			# It must not cover a single tile: the shade is for the void, and a
			# shade over the floor would just be a dark level.
			var tiles := Rect2(level.ground.get_used_rect().position * 16,
				level.ground.get_used_rect().size * 16)
			_ok(shade.play_area.encloses(tiles),
				"%s: and covers nothing the level is made of" % level.name)
			_ok(shade.z_index < 0,
				"%s: and sits behind the terrain" % level.name)
		await _close(level)


## A secret is only a secret if it is sealed, hidden, and openable - and the
## three are separate claims. A room you can walk into is not hidden, a room you
## can see into is not secret, and a room whose wall cannot be broken is just a
## room nobody will ever see.
func _test_hidden_room() -> void:
	print("the hidden room stays hidden until its wall comes down")
	var level := await _open(GameFlow.LEGACY_LEVELS[2], 6)
	var room: HiddenRoom = level.get_node("HiddenRoom")
	_ok(room.cover() > 0.9, "it starts greyed out (cover %.2f)" % room.cover())
	_ok(not room.is_revealed(), "and counts itself unrevealed")

	var rect := Rect2(room.global_position, Vector2(room.size) * 16.0)
	_ok(rect.size.x >= 32.0 and rect.size.y >= 16.0,
		"it is a room rather than a crack (%s tiles)" % room.size)

	# Sealed, by the same flood fill the plugged levels are measured with. The
	# cell asked about is the middle of the room itself: it holds nothing at the
	# moment, and a test that asks about its contents would be a test of what
	# happens to be standing there rather than of the seal.
	var spawn := _standing_cell(level.get_node("Player"))
	var inside := Level.cell_of(rect.get_center())
	_ok(not _air_from(level, spawn, true).has(inside),
		"the room cannot be walked into while the wall stands")
	_ok(_air_from(level, spawn, false).has(inside),
		"and can be once it is gone")

	# The secret has to be optional. The exit is behind a plug of its own, so
	# the honest check is: clear what is on the way to the door, leave the
	# seal standing, and the door is reachable while the room still is not.
	var exit := _standing_cell(level.get_node("Door"))
	for n in level.get_children():
		if n is BreakableWall and absf(n.position.x - (room.global_position.x - 8.0)) >= 1.0:
			n.disintegrate(9999.0)
		elif n is RigidBody2D and n.is_in_group("destructible"):
			n.disintegrate(9999.0)
	for i in 3:
		await get_tree().physics_frame
	var on_route := _air_from(level, spawn, true)
	_ok(on_route.has(exit),
		"the level can still be finished without ever finding it")
	_ok(not on_route.has(inside),
		"and finishing it does not open the room by accident")

	var seal: Array = []
	for w: BreakableWall in level.breakable_walls():
		if absf(w.position.x - (room.global_position.x - 8.0)) < 1.0:
			seal.append(w)
	_ok(seal.size() == 2, "two breakable tiles seal it (%d)" % seal.size())
	for w: BreakableWall in seal:
		w.disintegrate(9999.0)
	await get_tree().physics_frame
	_ok(room.is_revealed(), "breaking the seal reveals the room")
	for i in 60:
		await get_tree().physics_frame
	_ok(room.cover() <= 0.0,
		"and the grey fades off it entirely (cover %.2f)" % room.cover())
	await _close(level)


## Peak of a standing jump, in pixels.
func _jump_height(player: CharacterBody2D) -> float:
	return player.jump_velocity * player.jump_velocity / (2.0 * player.gravity)


## How far a running jump carries, in pixels. A jump is symmetric, so airtime is
## 2v/g - the same yardstick qa_sandbox measures the sandbox's gaps against.
func _jump_reach(player: CharacterBody2D) -> float:
	return player.speed * 2.0 * absf(player.jump_velocity) / player.gravity


## How far above the spawn floor the exit stands, in pixels.
func _rise_to_exit(level: Node) -> float:
	var player: Node2D = level.get_node("Player")
	var door: Node2D = level.get_node("Door")
	return player.position.y - door.position.y


## The cell a node is standing *in*: feet sit on the floor's top edge, so the
## occupied cell is the one above that row.
func _standing_cell(node: Node2D) -> Vector2i:
	return Vector2i(floori(node.position.x / 16.0), floori(node.position.y / 16.0) - 1)


## The widest hole in the floor the player spawns on, in tiles.
func _widest_gap(level: Node) -> int:
	var solid: Dictionary = level.solid_cells()
	var row: int = _standing_cell(level.get_node("Player")).y + 1
	var used: Rect2i = level.ground.get_used_rect()
	var best := 0
	var run := 0
	for x in range(used.position.x, used.end.x):
		if solid.has(Vector2i(x, row)):
			run = 0
		else:
			run += 1
			best = maxi(best, run)
	return best


## Flood the open space out from a cell, four-connected, and return everything
## reached. `plugs_solid` decides whether the things the beam can remove -
## breakable walls and loose blocks - are walls or air.
func _air_from(level: Node, start: Vector2i, plugs_solid: bool) -> Dictionary:
	var blocked: Dictionary = level.solid_cells()
	for cell: Vector2i in _plug_cells(level):
		if plugs_solid:
			blocked[cell] = true
		else:
			blocked.erase(cell)

	# Bounded by the box the fence actually builds: walls at the sides, floor at
	# the bottom, and `ceiling_headroom` tiles of air above the highest tile. That
	# headroom is part of the question rather than a detail - a level that leaves
	# a walkable gap over its own walls can be climbed over with a tall enough
	# block tower, and the fill finds that route exactly as a player would.
	var used: Rect2i = level.ground.get_used_rect()
	var headroom: int = level.ceiling_headroom
	var area := Rect2i(used.position - Vector2i(0, headroom),
		used.size + Vector2i(0, headroom))
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = cell + step
			if seen.has(next) or blocked.has(next) or not area.has_point(next):
				continue
			seen[next] = true
			queue.append(next)
	return seen


## Every cell holding something the right hand can remove: a breakable wall, or
## a loose block the level was authored with.
func _plug_cells(level: Node) -> Dictionary:
	var out := {}
	for w: BreakableWall in level.breakable_walls():
		out[Level.cell_of(w.position)] = true
	for child in level.get_children():
		if child is RigidBody2D and child.is_in_group("destructible"):
			out[Level.cell_of(child.position)] = true
	return out


## The other half of a barrier: the way past it has to work.
##
## `_test_tutorial_barriers` proves each level cannot be walked through, which on
## its own is equally true of a level that cannot be finished at all. This drives
## the intended solution with real physics instead - land a block in the ditch,
## stand on it, beam out the tile under your own feet, load the balance and ride
## it - and checks the player ends up where the solution says they should.
func _test_tutorial_is_solvable() -> void:
	print("the solution each level asks for actually works")

	# --- level 2: the ditch takes blocks, and one block climbs back out -----
	var l2 := await _open(GameFlow.LEGACY_LEVELS[1])
	var p2: CharacterBody2D = l2.get_node("Player")
	p2.global_position = Vector2(18 * 16, 13 * 16)
	await get_tree().physics_frame

	# Thrown flat off the near lip, the way a player would. Blocks are launched
	# directly rather than through Create: `_update_aim()` rewrites `aim_dir`
	# from the mouse every physics frame and headless has no cursor, so a forced
	# aim does not survive to the next frame.
	var landed := 0
	for i in 3:
		var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
		b.thrower = p2
		l2.add_child(b)
		b.global_position = Vector2(19 * 16, 12 * 16 + 8)
		b.linear_velocity = Vector2.RIGHT * p2.throw_speed
		for f in 45:
			await get_tree().physics_frame
		if is_instance_valid(b) and b.landed:
			landed += 1
	_ok(landed == 3,
		"level 2: blocks thrown into the ditch come to rest in it (%d of 3)"
			% landed)

	# And the far side is one block high from the ditch floor, so a player who
	# drops in is never stuck down there.
	_place_block(l2, Vector2i(26, 15))
	await get_tree().physics_frame
	var out := await _jump_apex(p2, Vector2(26 * 16 + 8, 15 * 16))
	_ok(out <= 13.0 * 16.0,
		"level 2: one block off the ditch floor reaches the lip (apex %.0f vs %.0f)"
			% [out, 13.0 * 16.0])
	await _close(l2)

	# --- level 4: beam out the floor you are standing on --------------------
	var l4 := await _open(GameFlow.LEGACY_LEVELS[3])
	var p4: CharacterBody2D = l4.get_node("Player")
	var patch: BreakableWall = null
	for w: BreakableWall in l4.breakable_walls():
		if Level.cell_of(w.position) == Vector2i(20, 8):
			patch = w
	_ok(patch != null, "level 4: the floor patch is where the map says")

	p4.global_position = Vector2(20 * 16 + 8, 8 * 16)
	for i in 6:
		await get_tree().physics_frame
	_ok(p4.is_on_floor(), "level 4: the patch holds you up like any other floor")

	# Aim is forced for this one, which only works with the player's own
	# `_physics_process` off - it would overwrite `aim_dir` from the (absent)
	# mouse on the very next frame. The claim is about the beam's reach, not
	# about the player's aiming, so freezing them is honest here.
	p4.set_physics_process(false)
	p4.aim_dir = Vector2.DOWN
	for i in 60:
		p4._do_disintegrate(1.0 / 60.0)
		await get_tree().physics_frame
	_ok(not is_instance_valid(patch),
		"level 4: a second of beam straight down removes the tile beneath you")

	# Then the hole has to be big enough to fall through.
	for w: BreakableWall in l4.breakable_walls():
		w.disintegrate(9999.0)
	await get_tree().physics_frame
	p4.set_physics_process(true)
	for i in 90:
		await get_tree().physics_frame
	_ok(p4.global_position.y > 14.0 * 16.0,
		"level 4: and the player drops through it into the chamber (y %.0f)"
			% p4.global_position.y)

	# The exit shelf inside the chamber is the two-block climb again.
	_place_block(l4, Vector2i(25, 14))
	_place_block(l4, Vector2i(25, 13))
	await get_tree().physics_frame
	var up := await _jump_apex(p4, Vector2(25 * 16 + 8, 13 * 16))
	_ok(up <= 11.0 * 16.0,
		"level 4: two blocks put the exit shelf in reach (apex %.0f vs %.0f)"
			% [up, 11.0 * 16.0])
	await _close(l4)

	# --- level 5: load the tray, ride the other pan up ----------------------
	var l5 := await _open(GameFlow.LEGACY_LEVELS[4])
	var p5: CharacterBody2D = l5.get_node("Player")
	var scale: BalanceScale = l5.get_node("Scale")
	var tray: Node2D = scale.get_node("PanLeft")
	var lift: Node2D = scale.get_node("PanRight")
	var lift_rest: float = lift.global_position.y
	_ok(is_equal_approx(scale.tilt_target(), 0.0),
		"level 5: the scale starts level with nothing in it")

	# Four blocks dropped into the left tray, one at a time, the way they arrive
	# in play. The load-bearing claim is that they stay *objects*: a block that
	# froze here would be terrain, and terrain has no weight to put on a scale.
	var loose := 0
	for i in 4:
		var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
		l5.add_child(b)
		b.global_position = tray.global_position + Vector2([-16.0, 0.0, 16.0, 0.0][i], -40.0)
		for f in 30:
			await get_tree().physics_frame
		if is_instance_valid(b) and b.in_pan:
			loose += 1
	_ok(loose == 4,
		"level 5: blocks in the tray stay objects instead of freezing (%d of 4)"
			% loose)
	_ok(scale.load_on(tray) >= 4.0,
		"level 5: the tray weighs all four (%.0f)" % scale.load_on(tray))
	_ok(lift.global_position.y < lift_rest,
		"level 5: and the far pan has risen (%.0f -> %.0f)"
			% [lift_rest, lift.global_position.y])

	# Now stand in the other pan. The player counts as a block, so four is what
	# it takes to tip it all the way with them aboard - and the pan has to carry
	# them rather than slide out from under them.
	p5.global_position = lift.global_position + Vector2(0, 2)
	for f in 120:
		await get_tree().physics_frame
	_ok(is_equal_approx(scale.tilt_target(), 1.0),
		"level 5: four blocks against the player is full tilt (%.2f)"
			% scale.tilt_target())
	_ok(p5.global_position.y <= lift_rest - 24.0,
		"level 5: the rising pan carries the player up with it (%.0f -> %.0f)"
			% [lift_rest, p5.global_position.y])

	# And from up there the exit shelf is a step across.
	var top := await _jump_apex(p5, p5.global_position)
	_ok(top <= 8.0 * 16.0,
		"level 5: the shelf is in reach from the raised pan (apex %.0f vs %.0f)"
			% [top, 8.0 * 16.0])

	# The step beside the pan is two tiles so the loaded pan can be boarded from
	# it. Any taller and it would reach the shelf on its own, and the balance
	# would be scenery.
	var step_top := 11.0 * 16.0
	_ok(l5.solid_cells().has(Vector2i(49, 11))
			and not l5.solid_cells().has(Vector2i(49, 10)),
		"level 5: the step beside the lift is two tiles tall")
	_ok(step_top - _jump_height(p5) > 8.0 * 16.0,
		"level 5: and the shelf is out of reach from it (apex %.0f vs %.0f)"
			% [step_top - _jump_height(p5), 8.0 * 16.0])
	_ok(step_top - _jump_height(p5) <= lift_rest - scale.travel + 3.0,
		"level 5: but the fully raised pan is not (apex %.0f vs deck %.0f)"
			% [step_top - _jump_height(p5), lift_rest - scale.travel + 3.0])
	await _close(l5)


## Put a landed block in a cell, the way a thrown one ends up: frozen, on the
## landed-block layer, snapped to the grid.
func _place_block(level: Node, cell: Vector2i) -> RigidBody2D:
	var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
	level.add_child(b)
	b.global_position = Vector2(cell.x * 16 + 8, cell.y * 16 + 8)
	b.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	b.freeze = true
	b.collision_layer = 8
	b.landed = true
	return b


func _test_energy_limiter() -> void:
	print("transmute energy gates Create")
	var level := await _open(GameFlow.LEGACY_LEVELS[0])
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


## A block is made in front of the hand, and the hand is in front of the body -
## so a player pressed against a wall used to make the block *inside* the wall,
## and the physics server resolved the overlap by pushing it out the far side.
## Create reached through a one-tile wall. Every aim that points into the wall
## has to end with the block on the player's side of it, or not made at all.
func _test_create_does_not_pass_walls() -> void:
	print("Create does not put a block on the far side of a wall")
	var level := await _open(GameFlow.LEGACY_LEVELS[0])
	var player: Node = level.get_node("Player")
	const WALL := 7
	var wall: Array[RigidBody2D] = []
	for row in [8, 9, 10]:
		wall.append(_place_block(level, Vector2i(WALL, row)))
	var aims := {
		"flat": Vector2.RIGHT,
		"up 45": Vector2(1, -1).normalized(),
		"down 45": Vector2(1, 1).normalized(),
		"shallow up": Vector2.RIGHT.rotated(-PI / 16.0),
	}
	for aim_name in aims:
		var before: Array = player._blocks.duplicate()
		player.energy = player.max_energy
		player.global_position = Vector2(4 * 16 + 8, 11 * 16)
		player.velocity = Vector2.ZERO
		await _hold(30, ["move_right"])
		var face: float = WALL * 16.0
		_ok(face - player.global_position.x < 6.5,
			"pressed against the wall before creating (%s, %.1fpx off it)"
				% [aim_name, face - player.global_position.x])
		player.set_physics_process(false)
		player.aim_dir = aims[aim_name]
		var energy_before: float = player.energy
		player._do_create()
		var spent: bool = player.energy < energy_before
		for i in 40:
			player.aim_dir = aims[aim_name]
			await get_tree().physics_frame
		player.set_physics_process(true)
		for i in 10:
			await get_tree().physics_frame
		var made := 0
		for b in player._blocks:
			if b in before or not is_instance_valid(b):
				continue
			made += 1
			_ok(b.global_position.x < face,
				"a block created into the wall stays on the player's side (%s, at %s)"
					% [aim_name, b.global_position])
			var gap: Vector2 = (b.global_position - (player.global_position
				+ Vector2(0, -10))).abs()
			_ok(gap.x >= 13.0 or gap.y >= 18.0,
				"and it does not overlap the player (%s)" % aim_name)
		_ok(spent == (made == 1),
			"energy is spent exactly when a block is made (%s, made %d)" % [aim_name, made])
		# A block landing in the player's own cell used to shove them into the wall.
		_ok(player.global_position.x <= face - 4.5,
			"and the player is not pushed into the wall (%s, x %.1f)"
				% [aim_name, player.global_position.x])
		for b in player._blocks.duplicate():
			if not (b in before) and is_instance_valid(b):
				b.free()
		await get_tree().physics_frame
	for w in wall:
		_ok(is_instance_valid(w) and w.global_position.x == WALL * 16 + 8,
			"and the wall itself is not moved")

	# The level's own wall is tilemap, not a block, and thick. Same rule.
	player.energy = player.max_energy
	player.global_position = Vector2(3 * 16 + 8, 11 * 16)
	await _hold(40, ["move_left"])
	player.set_physics_process(false)
	player.aim_dir = Vector2.LEFT
	var count: int = player._blocks.size()
	var energy_before: float = player.energy
	player._do_create()
	for i in 40:
		player.aim_dir = Vector2.LEFT
		await get_tree().physics_frame
	player.set_physics_process(true)
	if player._blocks.size() > count:
		var b: Node2D = player._blocks.back()
		_ok(b.global_position.x > 16.0,
			"a block created into the level's wall is not made inside it (x %.0f)"
				% b.global_position.x)
	else:
		_ok(is_equal_approx(player.energy, energy_before),
			"a create refused at the level's wall costs nothing")
	await _close(level)


## A block in flight passes through characters, so one thrown up comes back down
## through the player and lands in their cell. It used to freeze there and the
## player was ejected ~17px sideways; now it is caught, in the cell above them.
func _test_block_falling_on_the_player() -> void:
	print("a block that comes down on the player lands on top of them")
	var level := await _open(GameFlow.LEGACY_LEVELS[0])
	var player: Node = level.get_node("Player")
	player.global_position = Vector2(5 * 16 + 8, 11 * 16)
	player.velocity = Vector2.ZERO
	for i in 10:
		await get_tree().physics_frame
	var x_before: float = player.global_position.x
	var b: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
	b.thrower = player
	level.add_child(b)
	b.global_position = Vector2(5 * 16 + 8, 4 * 16 + 8)
	b.linear_velocity = Vector2(0, 200)
	for i in 60:
		await get_tree().physics_frame
	_ok(b.landed, "the block landed")
	_ok(absf(player.global_position.x - x_before) < 1.0,
		"the player is not shoved sideways (moved %.1fpx)"
			% (player.global_position.x - x_before))
	var player_top: float = player.global_position.y - 20.0
	_ok(b.global_position.y + 8.0 <= player_top + 0.5,
		"the block is above the player's head (block bottom %.0f, head %.0f)"
			% [b.global_position.y + 8.0, player_top])
	_ok(is_equal_approx(fmod(b.global_position.y - 8.0, 16.0), 0.0),
		"and it is on the grid (y %.1f)" % b.global_position.y)
	await _close(level)


## The player and enemies are solid to each other. They used to walk through
## one another, which is how a melee enemy ended up standing inside the player.
## Contact must still be close enough for melee to land: `attack_range` is 22px
## and two touching 10px bodies are 10px apart.
func _test_player_and_enemies_collide() -> void:
	print("the player and enemies do not pass through each other")
	var level := await _open(COMBAT)
	var player: Node = level.get_node("Player")
	var melee: Enemy = await _solo("MeleeFront")
	var hp_before: float = player.health
	var closest := INF
	var passed := false
	var start_side := signf(melee.global_position.x - player.global_position.x)
	Input.action_press("move_right")
	for i in 180:
		await get_tree().physics_frame
		closest = minf(closest, absf(melee.global_position.x - player.global_position.x))
		if signf(melee.global_position.x - player.global_position.x) != start_side:
			passed = true
	Input.action_release("move_right")
	_ok(closest >= 9.5,
		"walking into a melee enemy stops at contact (closest %.1fpx)" % closest)
	_ok(not passed, "and the player does not end up on its far side")
	_ok(player.health < hp_before,
		"melee still lands from contact (health %.0f -> %.0f)" % [hp_before, player.health])

	# Contact is now the normal case, and it is the one CONTACT_REACH exists
	# for: the enemy's body starts inside the first 10px of the beam.
	var enemy_hp: float = melee._health
	var gap: float = absf(melee.global_position.x - player.global_position.x)
	player.set_physics_process(false)
	for i in 20:
		player.aim_dir = Vector2.RIGHT
		player._do_disintegrate(1.0 / 60.0)
		await get_tree().physics_frame
	player.set_physics_process(true)
	_ok(not is_instance_valid(melee) or melee._health < enemy_hp,
		"and the beam hits an enemy in contact (%.1fpx apart)" % gap)
	await _close(level)


## Sealing your own exit is allowed - it is a puzzle, and the beam is free - but
## an open door you cannot walk into has to say why.
func _test_door_blocked_hint() -> void:
	print("an open door walled off by your own block says so")
	var level := await _open(GameFlow.LEGACY_LEVELS[0])
	var player: Node = level.get_node("Player")
	var door: Door = level.find_child("Door", true, false)
	var door_cell := Level.cell_of(door.global_position - Vector2(0, 8))
	var wall: Array[RigidBody2D] = []
	for dy in [0, 1]:
		var b := _place_block(level, door_cell + Vector2i(-2, -dy))
		b.thrower = player
		wall.append(b)
	player.global_position = Vector2((door_cell.x - 4) * 16 + 8, door.global_position.y)
	player.velocity = Vector2.ZERO
	await _hold(60, ["move_right"])
	_ok(not door.locked, "the door is open")
	_ok(door.label.visible and door.label.text.contains("in the way"),
		"walled off from it by your own block, the hint shows (\"%s\")"
			% door.label.text.replace("\n", " "))
	for b in wall:
		b.thrower = null
	for i in 5:
		await get_tree().physics_frame
	_ok(not door.label.visible, "a block that is not yours does not trigger it")
	for b in wall:
		b.thrower = player
	for i in 50:
		await get_tree().physics_frame
	for b in wall:
		b.free()
	for i in 5:
		await get_tree().physics_frame
	_ok(not door.label.visible, "and it clears once the way is open")
	await _close(level)


## The loose crate is the object half of "terrain or object": it never freezes.
## Every claim here is about a physical consequence - where it ended up - since
## "a crate exists" says nothing about whether it behaves like one.
func _test_crates() -> void:
	print("loose crates fall, stack, get pushed, and weigh")
	var level := await _open(GameFlow.LEGACY_LEVELS[0])
	var player: CharacterBody2D = level.get_node("Player")
	var CrateScene := load("res://scenes/crate.tscn")

	# Dropped from height, it falls to the floor and stays loose.
	var a: Crate = CrateScene.instantiate()
	level.add_child(a)
	a.global_position = Vector2(8 * 16 + 8, 4 * 16 + 8)
	var b: Crate = CrateScene.instantiate()
	level.add_child(b)
	b.global_position = Vector2(8 * 16 + 8, 1 * 16 + 8)
	for i in 90:
		await get_tree().physics_frame
	_ok(absf(a.global_position.y - (10 * 16 + 8)) < 1.0,
		"a dropped crate comes to rest on the floor (y %.1f)" % a.global_position.y)
	_ok(absf(b.global_position.y - (9 * 16 + 8)) < 1.0
		and absf(b.global_position.x - a.global_position.x) < 2.0,
		"a second one stacks on the first (y %.1f)" % b.global_position.y)
	_ok(not a.freeze and not b.freeze, "and neither has frozen into terrain")

	# Stood on, it holds the player up and does not drift.
	player.global_position = Vector2(b.global_position.x, b.global_position.y - 8)
	player.velocity = Vector2.ZERO
	var under := a.global_position
	for i in 40:
		await get_tree().physics_frame
	_ok(player.is_on_floor() and player.global_position.y <= b.global_position.y - 7.0,
		"the player can stand on a crate stack")
	_ok(a.global_position.distance_to(under) < 1.0,
		"and standing on it does not move it")

	# Unmade from below, the one above falls - a stack is not terrain.
	player.global_position = Vector2(4 * 16 + 8, 11 * 16)
	player.velocity = Vector2.ZERO
	await get_tree().physics_frame
	a.disintegrate(9999.0)
	for i in 60:
		await get_tree().physics_frame
	_ok(absf(b.global_position.y - (10 * 16 + 8)) < 1.0,
		"beam the bottom crate and the top one drops (y %.1f)" % b.global_position.y)

	# Walked into from the side, it is pushed - and the player stays behind it.
	var start_x := b.global_position.x
	# The step at tile 11 stops it at 168, which is the far end of this push.
	await _hold(90, ["move_right"])
	for i in 30:
		await get_tree().physics_frame
	_ok(b.global_position.x > start_x + 24.0,
		"walking into a crate pushes it (%.0f -> %.0f)" % [start_x, b.global_position.x])
	_ok(player.global_position.x < b.global_position.x - 12.0,
		"and the player does not pass into it")
	_ok(absf(b.global_position.y - (10 * 16 + 8)) < 1.0,
		"and it slides along the floor rather than climbing or sinking")

	await _close(level)

	# A balance weighs a crate in its pan, the way it weighs a loose block.
	var l5 := await _open(GameFlow.LEGACY_LEVELS[4])
	var scale: BalanceScale = l5.get_node("Scale")
	var tray: Node2D = scale.get_node("PanLeft")
	var c: Crate = CrateScene.instantiate()
	l5.add_child(c)
	c.global_position = tray.global_position + Vector2(0, -40)
	for i in 60:
		await get_tree().physics_frame
	_ok(is_equal_approx(scale.load_on(tray), scale.block_weight),
		"a crate in a balance pan is weighed (%.0f)" % scale.load_on(tray))
	await _close(l5)


## Level 5's cannon waits behind the plug: it is what the guard is taught
## against. While the plug stands it shoots into the plug's back; once the plug
## is broken it has to reach the player on the near side, or the lesson is a
## cannon firing at a wall. Asserted by where the shots get to, not that they
## exist - a cannon whose shots travelled 0px passed "a projectile appeared".
func _test_level5_cannon() -> void:
	print("level 5's cannon covers the way through the plug")
	var level := await _open(GameFlow.LEGACY_LEVELS[4])
	var player: Node = level.get_node("Player")
	var cannon: Cannon = level.get_node_or_null("Cannon")
	_ok(cannon != null, "level 5 has a cannon")
	if cannon == null:
		await _close(level)
		return
	_ok(get_tree().get_nodes_in_group("enemy").is_empty(),
		"and it is not an enemy, so the level is still clear from the start")
	var plug: Array = level.breakable_walls()
	var plug_x: float = plug[0].global_position.x
	var furthest := INF
	var plug_hp: float = plug[0].health_ratio()
	for i in 300:
		await get_tree().physics_frame
		for shot in get_tree().get_nodes_in_group("projectile"):
			furthest = minf(furthest, shot.global_position.x)
	_ok(furthest > plug_x and furthest < cannon.global_position.x - 32.0,
		"with the plug standing, shots fly and stop at it (furthest x %.0f, plug %.0f)"
			% [furthest, plug_x])
	_ok(is_equal_approx(plug[0].health_ratio(), plug_hp),
		"and enemy fire does not break the plug for you")

	for w: BreakableWall in plug:
		w.disintegrate(9999.0)
	player.global_position = Vector2(plug_x - 48.0, 13 * 16)
	var hp: float = player.health
	for i in 300:
		await get_tree().physics_frame
	_ok(player.health < hp,
		"with it broken, a shot reaches the player beside the hole (%.0f -> %.0f)"
			% [hp, player.health])
	_ok(not player.is_dead(), "and one volley is a lesson, not a death")
	await _close(level)


func _test_line_of_fire() -> void:
	print("ranged enemies need an actual line, not just range")
	var level := await _open(COMBAT)
	var gunner: Enemy = await _solo("GunnerNear")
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
	var level := await _open(GameFlow.LEGACY_LEVELS[0])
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
## For every enemy in every room, look for at least one standable tile from which
## the player would have both an unobstructed line and beam range. Standing room
## is any solid tile with open space above it.
##
## The tutorial levels contribute no enemies today, and are swept anyway: the
## check is wired to the level list so that the first level to grow a fight is
## covered the day it does. The fixture is what keeps the sweep honest in the
## meantime - `checked` is asserted, because a sweep over nothing passes.
func _test_every_enemy_is_reachable() -> void:
	print("every enemy can be beamed from somewhere the player can stand")
	var rooms: Array[String] = [COMBAT]
	rooms.append_array(GameFlow.LEGACY_LEVELS)
	var checked := 0
	for path in rooms:
		var level := await _open(path)
		var player: Node2D = level.get_node("Player")
		var reach: float = player.beam_range
		var stands := _standing_spots(level)
		var space: PhysicsDirectSpaceState2D = level.get_world_2d().direct_space_state

		for e in get_tree().get_nodes_in_group("enemy"):
			checked += 1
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
	_ok(checked > 0, "the sweep had enemies to check (%d)" % checked)


## Every tile the player could stand on: a solid cell with nothing directly above.
##
## Asks the level for its cells rather than reading `solid_rects`, which says
## nothing at all about a level whose tiles are authored in the scene.
func _standing_spots(level: Node) -> Array[Vector2]:
	var solid: Dictionary = level.solid_cells()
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
	for i in GameFlow.LEGACY_LEVELS.size():
		var level := await _open(GameFlow.LEGACY_LEVELS[i], 20)
		var player: CharacterBody2D = level.get_node("Player")
		var door: Node2D = level.get_node("Door")
		_ok(player.is_on_floor(), "%s: spawn is on solid ground" % level.name)
		_ok(player.health == player.max_health,
			"%s: spawn is not inside a hazard" % level.name)
		_ok(door.global_position.y <= level.kill_y,
			"%s: the exit is inside the playfield" % level.name)
		await _close(level)

	# Level 1 is walked for real, rather than reasoned about: the route from the
	# spawn to the foot of the exit shelf has to be passable, or the lesson the
	# level is built around is never reached. Jumping as it goes, because the
	# ledge on the way is meant to be jumped - it is the level's first lesson.
	var l1 := await _open(GameFlow.LEGACY_LEVELS[0])
	var p1: CharacterBody2D = l1.get_node("Player")
	Input.action_press("move_right")
	for i in 300:
		if i % 24 == 0:
			Input.action_press("jump")
			await get_tree().physics_frame
			Input.action_release("jump")
		else:
			await get_tree().physics_frame
	Input.action_release("move_right")
	_ok(p1.global_position.x > 30.0 * 16.0,
		"level 1: running and jumping reaches the shelf (x %.0f)"
			% p1.global_position.x)
	await _close(l1)

	# And level 2's ditch is driven at, because the whole level rests on it being
	# uncrossable. The arithmetic says a running jump clears four tiles and the
	# ditch is eight, but arithmetic is what every one of this project's wrong
	# assertions had on its side - so run at it from every run-up length and
	# check nobody lands on the far side.
	var l2 := await _open(GameFlow.LEGACY_LEVELS[1])
	var p2: CharacterBody2D = l2.get_node("Player")
	var crossed := false
	for run_up in 26:
		p2.global_position = Vector2(18 * 16, 13 * 16)
		p2.velocity = Vector2.ZERO
		await _hold(10)
		await _hold(run_up, ["move_right"])
		await _hold(1, ["move_right"], ["jump"])
		await _hold(45, ["move_right"])
		if p2.global_position.x > 27 * 16 and p2.is_on_floor():
			crossed = true
			break
	for a in ["move_right", "jump"]:
		if Input.is_action_pressed(a):
			Input.action_release(a)
	_ok(not crossed,
		"level 2: the ditch cannot be jumped from any run-up (x %.0f)"
			% p2.global_position.x)
	await _close(l2)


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


# ------------------------------------------------- block, parry and pickups ---
#
# The guard is a timing mechanic, so every claim here is about *when* rather
# than what: the parry window is measured from the press, which means holding
# the button has to stop parrying. Input is driven through Input.action_press
# so the real `_update_guard()` clock runs, rather than poking `_guard_elapsed`.

func _press(action: String) -> void:
	Input.action_press(action)


func _release(action: String) -> void:
	Input.action_release(action)


func _test_guard_and_parry() -> void:
	print("the guard blocks, and a well-timed guard parries")
	var level := await _open(GameFlow.LEGACY_LEVELS[0])
	var player: Node = get_tree().get_first_node_in_group("player")

	# --- unguarded baseline -------------------------------------------------
	player.health = 100.0
	player.take_damage(20.0)
	_ok(is_equal_approx(player.health, 80.0), "an unguarded hit lands in full")

	# --- guard up, timing missed -------------------------------------------
	_press("block")
	await get_tree().physics_frame
	_ok(player.is_blocking(), "holding the action raises the guard")
	# Run past the perfect window so this is a plain block, not a parry.
	for i in 20:
		await get_tree().physics_frame
	_ok(not player.is_parrying(),
		"the parry window closes while the guard is still held")
	player.health = 100.0
	player._invuln = 0.0
	player.take_damage(20.0)
	var blocked: float = 100.0 - player.health
	_ok(blocked < 20.0 and blocked > 0.0,
		"a late guard softens the hit but does not erase it (%.1f of 20)" % blocked)

	# --- the hands are busy -------------------------------------------------
	var before: float = player.energy
	player._blocks.clear()
	Input.action_press("create")
	await get_tree().physics_frame
	Input.action_release("create")
	_ok(is_equal_approx(player.energy, before),
		"Create is refused while the guard is up")

	# --- perfect block ------------------------------------------------------
	_release("block")
	await get_tree().physics_frame
	_press("block")
	await get_tree().physics_frame
	_ok(player.is_parrying(), "a fresh guard is inside the perfect window")
	player.health = 100.0
	player._invuln = 0.0
	player.energy = 0.0
	player.take_damage(20.0)
	_ok(is_equal_approx(player.health, 100.0), "a parry takes no damage at all")
	_ok(player.energy > 0.0,
		"a parry pays transmute energy back (%.0f)" % player.energy)
	_release("block")
	await get_tree().physics_frame
	await _close(level)

	await _test_parry_reflects()


## The payload of the mechanic: a parried shot has to change sides, not just
## expire. Driven by walking a real projectile into the player rather than by
## calling _reflect() directly, so the Area2D handoff is what gets tested.
func _test_parry_reflects() -> void:
	print("a parried shot changes sides")
	var level := await _open(GameFlow.LEGACY_LEVELS[0])
	var player: Node = get_tree().get_first_node_in_group("player")
	# aim_dir cannot be forced here: _update_aim() rewrites it from the mouse
	# every physics frame, and headless has no cursor, so it points at wherever
	# the origin sits. That is fine - the contract is "the shot leaves along the
	# player's aim", not "the shot leaves to the right" - so the assertion below
	# compares against the live aim rather than a direction chosen by the test.

	var shot: Projectile = load("res://scenes/projectile.tscn").instantiate()
	shot.configure(load("res://assets/sprites/projectiles/bullet.png"), 2,
		Vector2.LEFT, 10.0, 120.0)
	level.add_child(shot)
	# Start it just to the right of the player, flying left into them.
	shot.global_position = player.global_position + Vector2(14, -8)
	var before_damage := shot.damage

	_press("block")
	await get_tree().physics_frame
	_ok(player.is_parrying(), "the guard is inside the window when it arrives")
	player.health = 100.0
	player._invuln = 0.0
	for i in 12:
		await get_tree().physics_frame
		if shot.collision_mask == Projectile.REFLECTED_MASK:
			break
	_release("block")

	_ok(is_instance_valid(shot), "the shot survives a parry instead of bursting")
	if is_instance_valid(shot):
		_ok(shot.collision_mask == Projectile.REFLECTED_MASK,
			"it is re-masked onto enemies and off the player (%d)" % shot.collision_mask)
		_ok(shot.direction.is_equal_approx(player.aim_dir),
			"it leaves along the parrying player's aim %s, not back the way it came (%s)"
				% [player.aim_dir, shot.direction])
		_ok(shot.damage > before_damage,
			"a parried shot hits harder (%.1f -> %.1f)" % [before_damage, shot.damage])
	_ok(is_equal_approx(player.health, 100.0), "the parry cost no health")
	await _close(level)


func _test_cannon() -> void:
	print("a cannon fires on its own clock and can be beamed")
	var level := await _open(SANDBOX)
	var cannon: Node = level.get_node("CannonRight")
	_ok(cannon != null, "the sandbox has a cannon")

	for p in get_tree().get_nodes_in_group("projectile"):
		p.queue_free()
	await get_tree().physics_frame

	# It must fire with nobody watching: that is what separates it from an enemy.
	var player: Node = get_tree().get_first_node_in_group("player")
	player.global_position = Vector2(400, -400)
	# Counted in physics frames, not seconds: get_process_delta_time() is 0.0
	# headless, because there are no render frames to measure. Accumulating it
	# gives a loop that never advances and so never times out.
	var budget := int(cannon.fire_interval * 1.5 / get_physics_process_delta_time())
	while budget > 0 and get_tree().get_nodes_in_group("projectile").is_empty():
		await get_tree().physics_frame
		budget -= 1
	var live := get_tree().get_nodes_in_group("projectile")
	_ok(not live.is_empty(), "it fired without the player in the room")
	# "A projectile existed" was the whole assertion here, and that is not the
	# same claim as "the cannon threatens anything": muzzle_offset put the shot
	# exactly tangent to the cannon's own collider, so every cannon in the game
	# fired shots that travelled 0px and this test passed anyway.
	if not live.is_empty():
		var tracked: Node2D = live[0]
		var origin: Vector2 = tracked.global_position
		var reached := 0.0
		for i in 120:
			if not is_instance_valid(tracked):
				break
			reached = maxf(reached, tracked.global_position.distance_to(origin))
			await get_tree().physics_frame
		_ok(reached > 48.0,
			"the shot clears the cannon's own barrel (%.0fpx)" % reached)

	_ok(cannon.has_method("disintegrate"), "it answers to the right hand")
	cannon.disintegrate(9999.0)
	await get_tree().process_frame
	_ok(not is_instance_valid(cannon), "a beamed cannon is destroyed")
	await _close(level)


func _test_potion() -> void:
	print("a potion heals, and declines when there is nothing to heal")
	var level := await _open(SANDBOX)
	var player: Node = get_tree().get_first_node_in_group("player")
	var potion: Node = level.get_node("PotionCover")
	_ok(potion != null, "the sandbox has a potion")

	# Full health: the pickup must survive being walked over.
	player.health = player.max_health
	_ok(is_equal_approx(player.heal(40.0), 0.0),
		"heal() reports nothing restored at full health")
	player.global_position = potion.global_position
	for i in 4:
		await get_tree().physics_frame
	_ok(is_instance_valid(potion),
		"the potion is still standing after a full-health player walks over it")

	# Hurt: it should be consumed and the health capped at max.
	player.global_position = Vector2(400, -400)
	await get_tree().physics_frame
	player.health = 20.0
	var given: float = player.heal(1000.0)
	_ok(is_equal_approx(player.health, player.max_health),
		"a big heal is capped at max health")
	_ok(is_equal_approx(given, 80.0),
		"heal() reports what it actually restored (%.0f)" % given)
	await _close(level)


func _test_breakable_walls() -> void:
	print("breakable walls are bodies, show damage, and leave a hole")
	var level := await _open(SANDBOX)
	var walls: Array = []
	for n in level.get_children():
		if n is BreakableWall:
			walls.append(n)
	_ok(walls.size() > 0, "the sandbox spawns breakable walls (%d)" % walls.size())
	if walls.is_empty():
		await _close(level)
		return

	var w: BreakableWall = walls[0]
	var cell := Vector2i(int(w.position.x / 16.0), int(w.position.y / 16.0))
	# The whole point of not painting these cells: a tilemap tile underneath
	# would survive the wall and leave invisible collision in the hole.
	_ok(level.ground.get_cell_source_id(cell) == -1,
		"no tilemap tile is painted under a breakable wall")

	_ok(w.sprite.frame == 0, "a full-health wall shows the pristine frame")
	w.disintegrate(w.max_health * 0.5)
	await get_tree().physics_frame
	_ok(w.sprite.frame > 0,
		"taking damage advances the crack frame (%d)" % w.sprite.frame)
	_ok(w.health_ratio() < 1.0, "health ratio tracks the damage")

	_ok(w.is_in_group("destructible"), "it answers the beam like anything else")
	w.disintegrate(9999.0)
	await get_tree().process_frame
	_ok(not is_instance_valid(w), "a fully beamed wall is gone")
	await _close(level)

	# The authored levels place their walls as instances and leave those cells
	# unpainted by hand. Same arrangement, arrived at differently, and the same
	# thing goes wrong if it is got wrong: a tile under a broken wall leaves
	# invisible collision in the hole the player just made.
	print("an authored level's walls are instances with no tile beneath them")
	var l3 := await _open(GameFlow.LEGACY_LEVELS[2])
	var authored: Array = l3.breakable_walls()
	# Two seal the second tunnel, two seal the hidden room behind the exit.
	_ok(authored.size() == 4,
		"level 3 carries its four breakable tiles (%d)" % authored.size())
	_ok(l3.breakable_rects.is_empty(),
		"placed by hand, not expanded from a rect list at load")
	for wall: BreakableWall in authored:
		var at := Level.cell_of(wall.position)
		_ok(l3.ground.get_cell_source_id(at) == -1,
			"no tile painted under the wall at %s" % at)
	await _close(l3)


func _test_sandbox_prototype() -> void:
	print("the sandbox is a prototyping space, not a test room")
	var level := await _open(SANDBOX)

	# Big enough to lay something out in. The old one was 60x14 tiles.
	var tiles_w: float = level.bounds.size.x / 16.0
	var tiles_h: float = level.bounds.size.y / 16.0
	_ok(tiles_w >= 100.0, "the map is wide (%d tiles)" % int(tiles_w))
	_ok(tiles_h >= 30.0, "the map is tall (%d tiles)" % int(tiles_h))
	_ok(level.ceiling_headroom >= 8,
		"there is headroom to build towers in (%d tiles)" % level.ceiling_headroom)

	# Every mechanic has somewhere to be tried.
	var kinds := {"cannon": 0, "potion": 0, "wall": 0, "enemy": 0, "door": 0, "crate": 0}
	for n in level.get_children():
		if n is Cannon: kinds["cannon"] += 1
		elif n is Crate: kinds["crate"] += 1
		elif n is Potion: kinds["potion"] += 1
		elif n is BreakableWall: kinds["wall"] += 1
		elif n is Door: kinds["door"] += 1
	kinds["enemy"] = get_tree().get_nodes_in_group("enemy").size()
	for k: String in kinds:
		_ok(kinds[k] > 0, "the sandbox contains a %s (%d)" % [k, kinds[k]])

	# The standing note said door_needs_clear was dead configuration because
	# there was no door at all. There is one now, and it is deliberately open.
	var door: Door = null
	for n in level.get_children():
		if n is Door:
			door = n
	_ok(door != null and not door.locked,
		"the sandbox exit is open - it is a way out, not an encounter gate")

	var controls := level.get_node_or_null("Controls")
	_ok(controls != null, "the sandbox has its controls overlay")
	_ok(controls != null and controls.has_method("reset"),
		"the overlay exposes reset()")
	_ok(controls != null and controls.get_node_or_null("Reset") != null,
		"reset is an on-screen button, not only a keybind")
	await _close(level)
