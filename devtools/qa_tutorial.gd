extends Node
## Adversarial pass over the five tutorial levels.
##
##   godot --headless --path . devtools/qa_tutorial.tscn
##
## Deliberately not written to pass. `test_gameplay` asserts that each level's
## barrier obstructs and that its intended solution works; this asks the
## questions a player asks by accident — what happens if I stand under the thing
## that moves, if I break only half of it, if I run out of energy at the bottom
## of a hole, if I seal myself in.
##
## Verdicts: PASS, FAIL (a broken claim), and BLOCKED (the player cannot get far
## enough for the question to be asked, which is worse than a failed assertion
## because everything downstream of it is unreachable).
##
## Two things about driving this headlessly, both learned the expensive way and
## both recorded in TODO.md:
##
## - **Aim cannot be set and left.** `_update_aim()` rewrites `aim_dir` from the
##   mouse every physics frame and there is no cursor here, so a forced aim
##   survives exactly zero frames. Where a probe needs the beam pointed
##   somewhere, it stops the player's own `_physics_process` first and calls
##   `_do_disintegrate()` by hand; where it needs a block thrown, it launches
##   one directly at `throw_speed` rather than through Create.
## - **Navigation frees the current scene.** A probe that walks into a door would
##   delete this node mid-await, so the harness gives up the `current_scene`
##   claim and lives under the root instead, like an autoload.

const LEVELS := [
	"res://scenes/levels/level_01.tscn",
	"res://scenes/levels/level_02.tscn",
	"res://scenes/levels/level_03.tscn",
	"res://scenes/levels/level_04.tscn",
	"res://scenes/levels/level_05.tscn",
]
const BlockScene := preload("res://scenes/created_block.tscn")

var _pass := 0
var _fail := 0
var _blocked := 0

var level: Node2D = null
var player: CharacterBody2D = null


func _ready() -> void:
	get_tree().current_scene = null
	# Probes finish levels for real, and finishing one unlocks the next and
	# writes `user://progress.cfg`. Put it back afterwards: a test run must not
	# hand the player progress they did not earn.
	var saved_unlocked: int = GameFlow.unlocked
	var saved_current: int = GameFlow.current
	await _probe_level_one_climb()
	await _probe_ditch_with_an_empty_pool()
	await _probe_sealing_yourself_in()
	await _probe_half_a_floor()
	await _probe_chamber_escape()
	await _probe_standing_under_the_tray()
	await _probe_tray_weighs_only_its_contents()
	await _probe_riding_the_tray_to_the_door()
	await _probe_blocks_thrown_at_a_tray()
	await _probe_block_knocked_out_of_the_tray()
	GameFlow.unlocked = saved_unlocked
	GameFlow.current = saved_current
	GameFlow._save_progress()
	print("\nTUTORIAL RESULT pass=%d fail=%d blocked=%d" % [_pass, _fail, _blocked])
	get_tree().quit(1 if (_fail + _blocked) > 0 else 0)


# ------------------------------------------------------------- scaffolding ---

func _ok(cond: bool, what: String) -> void:
	if cond:
		_pass += 1
		print("  PASS     ", what)
	else:
		_fail += 1
		printerr("  FAIL     ", what)


func _blocked_by(what: String) -> void:
	_blocked += 1
	printerr("  BLOCKED  ", what)


func _info(what: String) -> void:
	print("           ", what)


func _head(what: String) -> void:
	print("\n== ", what)


func _open(index: int) -> void:
	await _close()
	level = load(LEVELS[index]).instantiate() as Node2D
	add_child(level)
	for i in 8:
		await get_tree().physics_frame
	player = level.get_node("Player")


## Freed immediately rather than queued.
##
## `queue_free()` plus one frame is not enough: the old level is still in the
## tree while the next one settles, which means a second tilemap, a second set
## of bounds and a second player standing in the same coordinates. The first
## version of this suite reported a player "landing" three tiles above the floor
## and a chamber floor they could not stand on, and both were the previous
## level's geometry still being solid.
func _close() -> void:
	if level and is_instance_valid(level):
		level.free()
	level = null
	player = null
	await _discard_navigation()


## Throw away whatever a probe's navigation loaded.
##
## A probe that walks a player into an exit calls `GameFlow.next_level()` for
## real, and the level that arrives is parented to `/root` rather than to this
## harness - so it survives every `_close()`, and a second level standing in the
## same coordinates as the one under test is *solid*.
##
## This is not hypothetical. The first run of this suite reported eleven
## failures and almost all of them were level 1's floor - loaded by the player
## walking into level 1's exit in the very first probe - lying three tiles above
## every level opened afterwards: a one-tile hole that could not be fallen
## through, a ditch that could not be climbed out of, a tray that appeared to
## crush the player into the ground, and four blocks that froze in mid-air short
## of it. The game was fine. `qa_probes.gd` hit the same trap first and this fix
## is its.
func _discard_navigation() -> void:
	await get_tree().process_frame
	var landed: Node = get_tree().current_scene
	if landed:
		landed.free()
	get_tree().current_scene = null
	await get_tree().process_frame


func _settle(frames := 4) -> void:
	for i in frames:
		await get_tree().physics_frame


## Hold actions for N frames; tapped actions are pressed for one frame so
## `is_action_just_pressed` sees them.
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


## Run in a direction, jumping every `every` frames. This is how a player
## crosses anything with a step in it, and it is the only way to find out that a
## step is really a wall.
func _run_jumping(dir: String, frames: int, every := 24) -> void:
	Input.action_press(dir)
	for i in frames:
		if i % every == 0:
			Input.action_press("jump")
			await get_tree().physics_frame
			Input.action_release("jump")
		else:
			await get_tree().physics_frame
	Input.action_release(dir)


## A landed block, the way a thrown one ends up.
func _block_at(cell: Vector2i) -> RigidBody2D:
	var b: RigidBody2D = BlockScene.instantiate()
	level.add_child(b)
	b.global_position = Vector2(cell.x * 16 + 8, cell.y * 16 + 8)
	b.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	b.freeze = true
	b.collision_layer = 8
	b.landed = true
	return b


## Point the beam somewhere and hold it there. The player's own aim would
## overwrite this on the next frame, so their physics is stopped for the
## duration - the claim is about what the beam reaches, not about aiming.
func _beam_at(dir: Vector2, seconds: float) -> void:
	player.set_physics_process(false)
	player.aim_dir = dir.normalized()
	var frames := int(seconds * 60.0)
	for i in frames:
		player.aim_dir = dir.normalized()
		player._do_disintegrate(1.0 / 60.0)
		await get_tree().physics_frame
	player.set_physics_process(true)


# ------------------------------------------------------------------ probes ---

## Level 1 is the first thing anyone plays, so the route has to survive being
## walked rather than reasoned about: a ledge you cannot pass, or a shelf you
## cannot stand on once you are up there, is the whole level gone.
func _probe_level_one_climb() -> void:
	_head("level 1: walking the route, then climbing the shelf")
	await _open(0)
	var start := player.global_position.x
	await _run_jumping("move_right", 300)
	# Long enough for the last jump of the run to land. Ten frames was not, and
	# the probe spent a run reporting that the player was not on the floor at
	# the end of a jump it had just told them to make.
	await _settle(40)
	_info("ran right for 5s: x %.0f -> %.0f" % [start, player.global_position.x])
	if player.global_position.x < 30.0 * 16.0:
		_blocked_by("level 1: running and jumping right does not reach the foot "
			+ "of the exit shelf (stopped at x=%.0f)" % player.global_position.x)
		return
	_ok(player.is_on_floor(), "level 1: still on the floor at the shelf")

	# Two blocks under the shelf lip, then climb them for real.
	_block_at(Vector2i(30, 10))
	_block_at(Vector2i(30, 9))
	await _settle()
	player.global_position = Vector2(29 * 16 + 8, 11 * 16)
	player.velocity = Vector2.ZERO
	await _settle(6)
	var door: Node2D = level.get_node("Door")
	# Counted at the door itself: the level the exit loads is parented to /root
	# and shares these coordinates, so a player still running after the exit can
	# walk into *its* door too and move `current` on a second time.
	var advanced := [false]
	door.entered.connect(func(): advanced[0] = true)
	await _run_jumping("move_right", 140, 20)
	await _settle(20)
	_info("after climbing: player at %s, door at %s"
		% [player.global_position, door.global_position])
	_ok(player.global_position.y <= 7.0 * 16.0 + 1.0,
		"level 1: the two-block stack can actually be climbed (y=%.0f, shelf is 112)"
			% player.global_position.y)
	_ok(absf(player.global_position.x - door.global_position.x) < 120.0,
		"level 1: and it lands the player on the shelf the exit is on")
	# Running along the shelf walks into the exit, so the level advances under
	# us. Worth asserting rather than merely tolerating: it is the only probe
	# here that finishes a level the way a player does.
	_ok(advanced[0] and GameFlow.current >= 0,
		"level 1: and walking into the exit advances the game (current=%d)"
			% GameFlow.current)
	await _close()


## The ditch is the one place in the game a player can end up at the bottom of
## with nothing: no floor to build from, no energy to build with. If the pool
## does not refill fast enough to climb out, the level is a trap rather than a
## puzzle.
func _probe_ditch_with_an_empty_pool() -> void:
	_head("level 2: at the bottom of the ditch with an empty pool")
	await _open(1)
	player.global_position = Vector2(23 * 16, 16 * 16)
	player.velocity = Vector2.ZERO
	player.energy = 0.0
	await _settle(12)
	if not player.is_on_floor():
		_blocked_by("level 2: could not stand the player on the ditch floor")
		return
	_ok(player.is_on_floor(), "level 2: the ditch has a floor to stand on")

	# How long until the first block is affordable, measured rather than derived.
	var frames := 0
	while not player.can_create() and frames < 60 * 20:
		await get_tree().physics_frame
		frames += 1
	_ok(frames < 60 * 20,
		"level 2: the pool refills to one block in %.1fs" % (float(frames) / 60.0))

	# The climb out: one block against the far wall, then a jump.
	_block_at(Vector2i(26, 15))
	await _settle()
	player.global_position = Vector2(26 * 16 + 8, 15 * 16)
	player.velocity = Vector2.ZERO
	await _settle(6)
	await _run_jumping("move_right", 90, 18)
	await _settle(20)
	_info("after the climb the player is at %s" % player.global_position)
	_ok(player.global_position.y <= 13.0 * 16.0 + 1.0
		and player.global_position.x > 27.0 * 16.0,
		"level 2: one block and a jump gets back out of the ditch")
	_ok(not player.is_dead(), "level 2: and nobody died doing it")
	await _close()


## Blocks are permanent and the player can put one anywhere. "Created blocks can
## seal your own exit" is a standing trade-off in TODO.md; in a corridor level it
## is a soft-lock question, so ask it directly: wall the tunnel up from inside
## and see whether the beam is a way back out.
##
## Run once pressed against each wall. Pressed against the west one, the start
## of the beam's cast - which reaches back behind the hand for bodies standing
## inside the player - used to touch the west block and take it instead of the
## east one being aimed at (defect E in TODO.md).
func _probe_sealing_yourself_in() -> void:
	for press in ["move_left", "move_right"]:
		await _seal_and_beam_out(press)


func _seal_and_beam_out(press: String) -> void:
	var side := "back" if press == "move_left" else "front"
	_head("level 3: sealed into the tunnel, pressed against the %s wall" % side)
	await _open(2)
	# Blocks first, player second. Placing a block in the cell a player is
	# standing in shoves them sideways (TODO's standing trade-off). And the gap
	# has to be empty: the first version of this probe used cell 11, which is
	# where the level's own loose-block plug stands, so the player was shoved
	# *into* the west block and the beam ate the block they were inside.
	const GAP := 6
	var west := _block_at(Vector2i(GAP - 1, 12))
	var east := _block_at(Vector2i(GAP + 1, 12))
	_block_at(Vector2i(GAP - 1, 11))
	_block_at(Vector2i(GAP + 1, 11))
	await _settle(8)
	player.global_position = Vector2(GAP * 16 + 8, 13 * 16)
	player.velocity = Vector2.ZERO
	await _settle(10)
	await _hold(40, [press])
	await _settle(4)
	# A 10px body in a 16px gap is at most 3px off centre. More than that and it
	# is inside one of the walls, which is a different test.
	var offset: float = player.global_position.x - (GAP * 16 + 8)
	_ok(absf(offset) <= 3.5 and signf(offset) == (-1.0 if side == "back" else 1.0),
		"level 3: pressed against the %s wall, inside the gap (offset %.1f)"
			% [side, offset])

	# Beaming out has to work, or this is a soft-lock in a level with no restart.
	await _beam_at(Vector2.RIGHT, 1.2)
	await _settle(4)
	_ok(not is_instance_valid(east),
		"level 3: the beam cuts through the wall it is aimed at (%s pressed)" % side)
	_ok(is_instance_valid(west),
		"level 3: and not the one at the player's back (%s pressed)" % side)
	await _hold(60, ["move_right"])
	await _settle(4)
	_info("after beaming east the player is at %s" % player.global_position)
	_ok(player.global_position.x > (GAP + 1) * 16.0,
		"level 3: and the player can walk out through the hole (%s pressed)" % side)
	await _close()


## The floor patch in level 4 is two tiles. A player will beam one and step into
## the hole, so a single-tile hole has to be something a 10px-wide body fits
## through - otherwise the level teaches that breaking the floor does nothing.
func _probe_half_a_floor() -> void:
	_head("level 4: breaking one tile of the floor and stepping into it")
	await _open(3)
	var walls: Array = level.breakable_walls()
	if walls.size() < 2:
		_blocked_by("level 4: expected two breakable floor tiles, found %d"
			% walls.size())
		return
	var first: BreakableWall = walls[0]
	var cell := Level.cell_of(first.position)
	first.disintegrate(9999.0)
	await _settle(4)
	_info("broke the tile at %s, leaving a one-tile hole" % cell)

	player.global_position = Vector2(cell.x * 16 + 8, 8 * 16)
	player.velocity = Vector2.ZERO
	await _settle(90)
	_info("after 1.5s the player is at %s" % player.global_position)
	_ok(player.global_position.y > 12.0 * 16.0,
		"level 4: a one-tile hole is enough to fall through (y=%.0f)"
			% player.global_position.y)
	_ok(not player.is_dead(), "level 4: the drop into the chamber is survivable")
	await _close()


## The chamber is a sealed box with a hole in its ceiling. Getting in is the
## puzzle; getting back out needs the same blocks, and a player who cannot will
## be stuck in a room with an exit they may not have the energy to reach.
func _probe_chamber_escape() -> void:
	_head("level 4: climbing back out of the chamber")
	await _open(3)
	for w: BreakableWall in level.breakable_walls():
		w.disintegrate(9999.0)
	await _settle(4)
	player.global_position = Vector2(20 * 16 + 8, 15 * 16)
	player.velocity = Vector2.ZERO
	await _settle(10)
	if not player.is_on_floor():
		_blocked_by("level 4: could not stand the player on the chamber floor")
		return

	# A staircase under the hole, one tile per step.
	for step in [Vector2i(17, 14), Vector2i(18, 13), Vector2i(19, 12),
			Vector2i(20, 11), Vector2i(21, 10)]:
		_block_at(step)
	await _settle(8)
	player.global_position = Vector2(16 * 16 + 8, 15 * 16)
	player.velocity = Vector2.ZERO
	await _settle(6)
	await _run_jumping("move_right", 240, 20)
	await _settle(20)
	_info("after climbing the staircase the player is at %s"
		% player.global_position)
	_ok(player.global_position.y <= 9.0 * 16.0,
		"level 4: a staircase of five blocks gets back out of the chamber")
	await _close()


## The one thing in the game that moves on its own and is solid. A player will
## stand under it - to throw blocks into it, or by walking past at the wrong
## moment - and a kinematic body that descends onto a `CharacterBody2D` is
## exactly the shape of a crush bug.
func _probe_standing_under_the_tray() -> void:
	_head("level 5: standing under the tray while it comes down")
	await _open(4)
	var scale: BalanceScale = level.get_node("Scale")
	var tray: Node2D = scale.get_node("PanLeft")

	player.global_position = Vector2(tray.global_position.x, 13 * 16)
	player.velocity = Vector2.ZERO
	await _settle(10)
	var hp_before: float = player.health
	var floor_y: float = player.global_position.y

	# Load the tray so it descends onto them.
	for i in 4:
		var b: RigidBody2D = BlockScene.instantiate()
		level.add_child(b)
		b.global_position = tray.global_position + Vector2([-16.0, 0.0, 16.0, 0.0][i], -40.0)
		await _settle(24)
	await _settle(120)

	_info("tray at y=%.0f, player at %s, hp %.0f -> %.0f"
		% [tray.global_position.y, player.global_position, hp_before, player.health])
	_ok(not player.is_dead(),
		"level 5: a descending tray does not kill the player under it")
	_ok(player.global_position.y <= floor_y + 1.0,
		"level 5: and does not push them down through the floor (y=%.0f, floor %.0f)"
			% [player.global_position.y, floor_y])

	# Whatever it did, the player has to be able to leave afterwards.
	var held_at: float = tray.global_position.y
	var stuck_at := player.global_position.x
	await _hold(60, ["move_right"])
	await _settle(4)
	_ok(absf(player.global_position.x - stuck_at) > 24.0,
		"level 5: and they can walk out from under it afterwards (moved %.0fpx)"
			% absf(player.global_position.x - stuck_at))

	# A tray that refuses to come down on someone has to come down once they
	# have gone, or holding it up is a way to jam the level for good.
	await _settle(90)
	_ok(tray.global_position.y > held_at + 8.0,
		"level 5: and the tray finishes coming down once they have (%.0f -> %.0f)"
			% [held_at, tray.global_position.y])
	await _close()


## A scale that reacts to someone walking past it is a scale nobody can read.
## The load column is tall enough for a stack of blocks, which is exactly the
## shape of a false positive.
func _probe_tray_weighs_only_its_contents() -> void:
	_head("level 5: what the tray thinks is in it")
	await _open(4)
	var scale: BalanceScale = level.get_node("Scale")
	var tray: Node2D = scale.get_node("PanLeft")
	_ok(is_equal_approx(scale.load_on(tray), 0.0),
		"level 5: an empty tray weighs nothing (%.0f)" % scale.load_on(tray))

	# Standing on the floor directly under it.
	player.global_position = Vector2(tray.global_position.x, 13 * 16)
	player.velocity = Vector2.ZERO
	await _settle(10)
	_ok(is_equal_approx(scale.load_on(tray), 0.0),
		"level 5: a player standing under the tray is not in it (%.0f)"
			% scale.load_on(tray))

	# Jumping over it.
	player.global_position = Vector2(tray.global_position.x - 40.0, 13 * 16)
	await _settle(6)
	await _hold(1, ["move_right"], ["jump"])
	var leaned := 0.0
	for i in 40:
		await get_tree().physics_frame
		leaned = maxf(leaned, scale.load_on(tray))
	Input.action_release("move_right")
	_ok(is_equal_approx(leaned, 0.0),
		"level 5: and jumping over it does not lean on it (%.0f)" % leaned)
	await _close()


## The ride, measured rather than attempted.
##
## Loading the tray is what raises the other pan, and the player has to be
## standing in that pan for it to be worth anything - so the order is forced:
## load first, board second. This walks the load from empty to full and asks,
## at each step, whether the pan the player is supposed to ride is still within
## a jump of the step beside it.
func _probe_riding_the_tray_to_the_door() -> void:
	_head("level 5: boarding the pan you are meant to ride")
	await _open(4)
	var scale: BalanceScale = level.get_node("Scale")
	var tray: Node2D = scale.get_node("PanLeft")
	var lift: Node2D = scale.get_node("PanRight")
	# The step beside the lift, and what a standing jump off it reaches. Read off
	# the map rather than written down, because the step's height is the fix
	# for this probe's own finding and a constant here would outlive a redraw.
	var solid: Dictionary = level.solid_cells()
	var col := floori(lift.global_position.x / 16.0)
	while not solid.has(Vector2i(col, 12)):
		col += 1
	var row := 12
	while solid.has(Vector2i(col, row - 1)):
		row -= 1
	var step_top := float(row) * 16.0
	var apex: float = step_top - (player.jump_velocity * player.jump_velocity
		/ (2.0 * player.gravity))
	_info("the step beside the lift tops out at y=%.0f; a jump from it peaks at y=%.0f"
		% [step_top, apex])

	var reachable_at_full := false
	for loaded in 5:
		for c in level.get_children():
			if c is RigidBody2D:
				c.free()
		await _settle(2)
		for i in loaded:
			var b: RigidBody2D = BlockScene.instantiate()
			level.add_child(b)
			b.global_position = tray.global_position + Vector2([-16.0, 0.0, 16.0, 0.0][i], -40.0)
			await _settle(24)
		await _settle(150)
		var deck: float = lift.global_position.y + 3.0
		var within: bool = deck >= apex
		_info("   %d blocks: tilt %.2f, lift deck y=%.0f, %.0fpx above the step - %s"
			% [loaded, scale.tilt_target(), deck, step_top - deck,
				"boardable" if within else "OUT OF REACH"])
		if loaded == 4:
			reachable_at_full = within
	_ok(reachable_at_full,
		"level 5: the pan is still boardable when the tray is loaded the way "
		+ "the level's own hint says to load it (four blocks)")
	await _close()


## Blocks arrive in a tray thrown, not placed. A tray that spits them back out
## is a tray the player cannot load, however good the arithmetic is.
##
## Thrown through the player's own Create, at each of the nine aim steps from
## flat to straight up, from the two places a player loads it from: the step
## beside it and the floor short of it. The first version of this probe launched
## blocks flat at deck height from a fixed point, which is a throw into the
## outside of the rim - a wall doing its job - and it reported that as the tray
## being unloadable. The question is whether the throws a player makes get in.
func _probe_blocks_thrown_at_a_tray() -> void:
	_head("level 5: throwing blocks into the tray rather than placing them")
	var spots := {"the step": Vector2(36 * 16 + 8, 12 * 16),
		"the floor": Vector2(35 * 16, 13 * 16)}
	var litter := 0
	var weightless := 0
	for spot: String in spots:
		var landed_in := []
		for k in 9:
			await _open(4)
			var b := await _throw_from(spots[spot], -k * PI / 16.0)
			await _settle(150)
			var scale: BalanceScale = level.get_node("Scale")
			var weighed := scale.load_on(scale.get_node("PanLeft"))
			if is_instance_valid(b):
				if b.in_pan:
					landed_in.append(k)
					if weighed < 1.0:
						weightless += 1
				elif not b.landed:
					litter += 1
			await _close()
		_info("from %s, the aim steps that land in the tray: %s" % [spot, landed_in])
		_ok(not landed_in.is_empty(),
			"level 5: a block thrown from %s can land in the tray" % spot)
	_ok(litter == 0,
		"level 5: every throw that misses ends as terrain, not loose (%d loose)"
			% litter)
	_ok(weightless == 0,
		"level 5: and every one that lands is weighed (%d not)" % weightless)

	# The hint says four. A single block landing is not the same as four
	# staying: the later ones arrive on top of a pile and can roll off it. So:
	# is there an aim from the step at which four in a row all stay in? Not every
	# angle that lands one is one - 45 degrees only gets its first block in by
	# clipping the rim, and the rest sail over the tray.
	var full := []
	for k in [4, 5, 6, 7]:
		await _open(4)
		var scale: BalanceScale = level.get_node("Scale")
		for i in 4:
			await _throw_from(spots["the step"], -k * PI / 16.0)
			await _settle(60)
		await _settle(90)
		if scale.load_on(scale.get_node("PanLeft")) >= 4.0:
			full.append(k)
		await _close()
	_info("aim steps at which four from the step all stay in: %s" % [full])
	_ok(not full.is_empty(),
		"level 5: four lobbed from the step can all stay in the tray")


## A block that leaves the tray stops being part of it.
##
## The tray rule is what lets a block in a pan stay an object, and it used to be
## a latch: once in, never terrain, so a block knocked out of the tray stayed a
## loose body for the rest of the level.
func _probe_block_knocked_out_of_the_tray() -> void:
	_head("level 5: a block knocked out of the tray")
	await _open(4)
	var scale: BalanceScale = level.get_node("Scale")
	var tray: Node2D = scale.get_node("PanLeft")
	var b: RigidBody2D = BlockScene.instantiate()
	level.add_child(b)
	b.global_position = tray.global_position + Vector2(0.0, -40.0)
	await _settle(60)
	_ok(b.in_pan and not b.freeze, "level 5: a block dropped in is a loose object")
	# Knocked up and over the rim, out onto the floor beside the tray.
	b.global_position = tray.global_position + Vector2(-56.0, -24.0)
	b.linear_velocity = Vector2.ZERO
	await _settle(90)
	_info("block at %s, in_pan %s, frozen %s" % [b.global_position, b.in_pan, b.freeze])
	_ok(not b.in_pan and b.freeze,
		"level 5: out of the tray it lands as terrain like any other block")
	_ok(is_equal_approx(scale.load_on(tray), 0.0),
		"level 5: and the tray stops weighing it (%.0f)" % scale.load_on(tray))
	await _close()


## Throw one block through the player's own Create from `feet`, at `angle`.
##
## Aim cannot be set and left (see the top of the file), so the player's own
## physics is stopped first and Create is called by hand.
func _throw_from(feet: Vector2, angle: float) -> RigidBody2D:
	player.global_position = feet
	player.velocity = Vector2.ZERO
	await _settle(10)
	player.set_physics_process(false)
	player.facing = 1
	player.aim_dir = Vector2(cos(angle), sin(angle))
	player.energy = player.max_energy
	player._do_create()
	var b: RigidBody2D = player._blocks.back()
	player.set_physics_process(true)
	return b
