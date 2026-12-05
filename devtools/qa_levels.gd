extends Node
## Replays every catalogue level's stored solution through real input.
##
##   godot --headless --fixed-fps 60 --path . res://devtools/qa_levels.tscn [-- 03 04] [touch]
##
## The rule this suite exists for (LEVEL_PLAN.md §6): no level ships unless its
## solution can be *played*. Movement, jump, Create, Disintegrate and guard go
## through `Input.action_press`; aim comes from injected mouse-motion events, so
## the player's own `_update_aim()` reads it. Nothing writes `aim_dir`, nothing
## teleports the player, nothing launches a block by hand. The old level 5 passed
## `test_gameplay` because a test teleported the player into the tray; that is
## the failure this replaces.
##
## Verbs (one per line in a level's [solution]):
##   walk_to C          walk until the feet are on column C's centre
##   push_to C          the same, but it is the move that shoves a crate (counted)
##   hop R|L            jump while holding the direction until landed
##   leap R|L           a full-height jump (jump held 12 frames)
##   hop_to C           jump towards column C, let go of the direction over it
##   jump               jump straight up
##   throw F            aim at frame F (0 east, 8 up, 16 west, 24 down), Create
##   beam F SECS        hold Disintegrate at frame F for SECS
##   beam_until F NODE  hold Disintegrate at frame F until NODE is gone
##   aim F              just aim
##   wait SECS          stand still
##   wait_energy E      stand still until energy >= E
##   wait_shot_pass     stand still until a shot passes over / by the player
##   wait_fired NODE [S] stand still until cannon NODE fires, then S seconds more
##   parry F            face frame F, raise the guard as the next shot arrives
##   parry_until F NODE [now]  parry every shot at frame F until NODE is gone
##                      (`now`: stop the moment it is, even with shots in flight)
##   guard_to C         walk to column C holding the guard
##   expect_shard       the level's shard must have been picked up by now
##   expect_door [SECS] finish: the exit must be entered within SECS (default 3)
##
## A level passes when the exit is entered, the player never died, and the
## Creates spent equal the level's `par` (par is defined as what this solution
## uses, so a mismatch means one of the two is wrong).

const COUNTED := ["throw", "push_to", "beam", "beam_until", "parry", "parry_until",
	"guard_to", "wait_shot_pass", "wait_energy", "wait_fired"]

var _pass := 0
var _fail := 0
var level: PuzzleLevel = null
var player: CharacterBody2D = null
var _door_used := false
var _aim_frame := -1
var _shots_seen := {}
var _parried := false
var _log: PackedStringArray = []
## `-- v` prints the player's position after every step.
var _verbose := false
var _thrown_from := Vector2.ZERO
var _thrown_frame := -1


func _ready() -> void:
	# Without --fixed-fps the replays run on the wall clock: a full pass then
	# takes over ten minutes and timed out for the tester (exit 124). With it,
	# the whole suite takes about 20 s. Relaunch ourselves the right way.
	# Godot keeps engine flags out of the script's args, so tell the two apart
	# by the clock: at a fixed fps 60 physics frames go by in milliseconds, in
	# real time they take a second. The env var stops a relaunch looping.
	var t0 := Time.get_ticks_msec()
	for i in 60:
		await get_tree().physics_frame
	var real_time := Time.get_ticks_msec() - t0 > 600
	if real_time and OS.get_environment("QA_LEVELS_CHILD") != "":
		printerr("qa_levels: still running in real time after a relaunch - giving up")
		get_tree().quit(2)
		return
	if real_time:
		print("qa_levels: running in real time (no --fixed-fps); relaunching with --fixed-fps 60")
		OS.set_environment("QA_LEVELS_CHILD", "1")
		var args := PackedStringArray(["--headless", "--fixed-fps", "60", "--path",
			ProjectSettings.globalize_path("res://"), "res://devtools/qa_levels.tscn", "--"])
		args.append_array(OS.get_cmdline_user_args())
		var out: Array = []
		var code := OS.execute(OS.get_executable_path(), args, out, true)
		for chunk in out:
			print(chunk)
		get_tree().quit(code)
		return
	get_tree().current_scene = null
	GameFlow.persist = false
	var only: PackedStringArray = OS.get_cmdline_user_args()
	_verbose = only.has("v")
	if _verbose:
		only.remove_at(only.find("v"))
	_touch_mode = only.has("touch")
	if _touch_mode:
		only.remove_at(only.find("touch"))
		TouchControls.touchscreen = true
		TouchControls.active = true
		print("QA LEVELS: touch mode - every input goes through the on-screen controls")
	if only.is_empty() and not _touch_mode or only.has("reg"):
		await _regressions()
	elif only.has("sc"):
		await _regression_shortcuts()
		await _regression_rim_stand()
		await _regression_pan_bounce()
		await _regression_par_margins()
	only.erase("reg")
	only.erase("sc")
	print("QA LEVELS: replaying %d level(s) with real input" % GameFlow.LEVELS.size())
	for i in GameFlow.LEVELS.size():
		var id: String = GameFlow.LEVEL_IDS[i]
		if not only.is_empty() and not only.has(id.substr(0, 2)):
			continue
		await _replay(i)
	print("\nLEVELS RESULT pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


# ---------------------------------------------------------------- replay ---

func _replay(index: int) -> void:
	var path: String = GameFlow.LEVELS[index]
	await _open(index)
	var data := level.data
	print("\n== %s  (%s)" % [GameFlow.level_name(index), data.id])
	var t0 := Time.get_ticks_msec()
	var frames0 := Engine.get_physics_frames()
	var ok := true
	var why := ""
	var counted := 0
	var n := 0
	for step: Array in data.solution:
		n += 1
		if COUNTED.has(step[0]):
			counted += 1
		var err: String = await _do(step)
		if _verbose and is_instance_valid(player):
			print("        %-22s -> feet %s on_floor=%s energy=%.0f%s" % [" ".join(step),
				player.global_position.round(), player.is_on_floor(), player.energy, _crates()])
		if err == "" and (not is_instance_valid(player) or player.is_dead()) and not _door_used:
			err = "the player died"
		if err == "" and is_instance_valid(level) and not _door_used and level.lost_reason() != "":
			err = "the level says it is lost: " + level.lost_reason()
		if err != "":
			ok = false
			why = "step %d `%s`: %s" % [n, " ".join(step), err]
			break
		if _door_used:
			break
	var used: int = player.creates_used if is_instance_valid(player) else -1
	var par := data.get_int("par", -1)
	var budget := data.get_int("budget", -1)
	if ok and not _door_used:
		ok = false
		why = "solution ended without reaching the exit"
	if ok and par >= 0 and used != par:
		ok = false
		why = "par is %d but the solution spent %d Creates" % [par, used]
	if ok and budget >= 0 and used > budget:
		ok = false
		why = "spent %d Creates over a budget of %d" % [used, budget]
	var secs := float(Engine.get_physics_frames() - frames0) / 60.0
	if ok:
		_pass += 1
		print("  PASS  replayed to the exit: %d steps (%d counted), %d Creates (par %d), %.1fs game time"
			% [n, counted, used, par, secs])
	else:
		_fail += 1
		printerr("  FAIL  %s" % why)
		if is_instance_valid(player):
			var bl: PackedStringArray = []
			for b in player._blocks:
				if is_instance_valid(b):
					bl.append("%s%s" % [b.global_position.round(), "" if b.freeze else "(loose)"])
			print("        blocks: %s" % " ".join(bl))
		print("        player at %s, energy %.0f, Creates %d" % [
			str(Level.cell_of(player.global_position - Vector2(0, 8))) if is_instance_valid(player) else "-",
			player.energy if is_instance_valid(player) else 0.0, used])
	await _close()


# ----------------------------------------------------------- regressions ---

## Bugs found by replaying levels, pinned with the exact input that found them.
func _regressions() -> void:
	print("== regressions")
	await _regression_floating_block()
	await _regression_gate()
	await _regression_crystal_rope()
	await _regression_scale_crate()
	await _regression_ledge_lip_throw()
	await _regression_lost_cue()
	await _regression_seated_crate()
	await _regression_side_beam()
	await _regression_seam_snag()
	await _regression_shot_reach()
	await _regression_shortcuts()
	await _regression_rim_stand()
	await _regression_pan_bounce()
	await _regression_par_margins()


## A created block must freeze in the cell where it first touched something.
##
## Found building level 6: standing on the third block of a bridge at x=232 and
## throwing at aim frame 27, the block touched the end of the bridge, kept
## flying for the deferred step before `_land()`, and snapped one cell further
## out - frozen in mid-air at (16, 8) with (15, 8) empty. This is that stance,
## through real input.
func _regression_floating_block() -> void:
	var index := GameFlow.LEVEL_IDS.find("06_stepping_stones")
	await _open(index)
	var steps := [["walk_to", "11"], ["throw", "27"], ["walk_to", "12"], ["throw", "27"],
		["walk_to", "13"], ["throw", "27"], ["walk_to", "14"], ["throw", "27"]]
	var err := ""
	for step: Array in steps:
		err = await _do(step)
		if err != "":
			break
	var b: Node2D = player._blocks.back() if is_instance_valid(player) and not player._blocks.is_empty() else null
	if err != "" or b == null:
		_fail += 1
		printerr("  FAIL  floating block: could not set up the stance (%s)" % err)
	elif not _touches_something(b):
		_fail += 1
		printerr("  FAIL  floating block: thrown from x=%.1f, the block froze at %s touching nothing"
			% [_thrown_from.x, Level.cell_of(b.global_position)])
	else:
		_pass += 1
		print("  PASS  floating block: thrown from x=%.1f, it froze at %s, against what it hit"
			% [_thrown_from.x, Level.cell_of(b.global_position)])
	await _close()


## Tier 8's plate and gate: the player's own weight opens the gate, and a gate
## whose plate is released does not close on a body standing in the doorway
## (it would trap them inside a solid). Uses level 36 with its cannon stopped.
func _regression_gate() -> void:
	var index := GameFlow.LEVEL_IDS.find("36_press_here")
	if index < 0:
		return
	await _open(index)
	level.get_node("Cannon1").process_mode = Node.PROCESS_MODE_DISABLED
	var gate: Gate = level.get_node("Gate1")
	var plate: PressurePlate = level.get_node("Plate1")
	var problems: PackedStringArray = []
	player.global_position = PuzzleLevel.feet(Vector2i(21, 12))
	await _frames(20)
	if not gate.is_open():
		problems.append("standing on the plate (weight %.0f) did not open the gate" % plate.weight())
	player.global_position = PuzzleLevel.feet(Vector2i(26, 12))
	await _frames(20)
	if plate.is_active():
		problems.append("the plate stayed pressed with nobody on it")
	if not gate.is_open():
		problems.append("the gate closed on the player standing in it")
	player.global_position = PuzzleLevel.feet(Vector2i(24, 12))
	await _frames(20)
	if gate.is_open():
		problems.append("the gate did not close once the doorway was clear")
	if problems.is_empty():
		_pass += 1
		print("  PASS  gate: opens under the player's weight, waits for a clear doorway, then shuts")
	else:
		_fail += 1
		printerr("  FAIL  gate: " + "; ".join(problems))
	await _close()


## Tier 9's two switches, driven directly. A held beam flips a crystal once (not
## every frame); after a pause it flips back; a `once` crystal never flips back.
## A cut rope lets its crate fall onto the plate below it.
func _regression_crystal_rope() -> void:
	var problems: PackedStringArray = []
	var index := GameFlow.LEVEL_IDS.find("42_spark")
	if index >= 0:
		await _open(index)
		var plain: Crystal = level.get_node("Crystal2")
		var sticky: Crystal = level.get_node("Crystal1")
		for c: Crystal in [plain, sticky]:
			for i in 60:   # a beam held on it for a second
				c.disintegrate(70.0 / 60.0)
				await _frame()
		if not plain.lit:
			problems.append("a held beam did not light the crystal, or flipped it twice")
		await _frames(30)
		for c: Crystal in [plain, sticky]:
			for i in 60:
				c.disintegrate(70.0 / 60.0)
				await _frame()
		if plain.lit:
			problems.append("a second beam after a pause did not put the crystal out")
		if not sticky.lit:
			problems.append("a `once` crystal flipped back")
		await _close()
	index = GameFlow.LEVEL_IDS.find("41_cut_the_rope")
	if index >= 0:
		await _open(index)
		var rope: Rope = level.get_node("Rope_21_1")
		var plate: PressurePlate = level.get_node("Plate1")
		await _frames(10)
		if plate.is_pressed():
			problems.append("a crate still on its rope pressed the plate")
		rope.segment_hit(2, Rope.SEGMENT_HP)
		await _frames(90)
		if not rope.is_cut() or not plate.is_pressed():
			problems.append("cutting the rope did not drop the crate onto the plate")
		await _close()
	if problems.is_empty():
		_pass += 1
		print("  PASS  crystal and rope: a held beam flips once, `once` sticks, a cut rope drops its crate")
	else:
		_fail += 1
		printerr("  FAIL  crystal and rope: " + "; ".join(problems))


## Run steps through `_do()`; "" or the first error.
func _run_steps(steps: Array) -> String:
	for step: Array in steps:
		var err: String = await _do(step)
		if err != "":
			return "`%s`: %s" % [" ".join(step), err]
	return ""


## A crate resting in a scale pan must stay in it (tester MAJ-1).
##
## Level 44's route, up to its one throw into the far pan, then the throw the
## tester found: aim frame 4 from the near pan. The block in flight was weighed
## as load on the near pan as it left the hand, the arm jerked, and the block
## then froze against the crate - terrain inside the crate, which physics
## resolved by pushing the crate down through the 4px pan floor.
func _regression_scale_crate() -> void:
	var index := GameFlow.LEVEL_IDS.find("44_special_delivery")
	if index < 0:
		return
	var problems: PackedStringArray = []
	for f in [4, 3, 2]:
		await _open(index)
		var err := await _run_steps([["walk_to", "4"], ["throw", "27"], ["walk_to", "5"],
			["hop_to", "10"], ["walk_to", "11"], ["beam_until", "0", "Wall_13_12"],
			["beam_until", "1", "Wall_13_11"], ["walk_to", "15"], ["hop_to", "17"],
			["wait", "1.0"], ["beam", "5", "0.5"], ["wait", "1.5"]])
		var crate: Node2D = level.get_node_or_null("Crate1") as Node2D
		if crate == null:
			for c in level.get_children():
				if c is Crate:
					crate = c
		if err != "" or crate == null:
			problems.append("frame %d: could not set up (%s)" % [f, err if err != "" else "no crate"])
			continue
		var scale: BalanceScale = null
		for c in level.get_children():
			if c is BalanceScale:
				scale = c
		var lowest := -INF
		_aim_frame = f
		await _frames(3)
		await _tap("create")
		for i in 150:
			await _frame()
			if not is_instance_valid(crate):
				break
			lowest = maxf(lowest, crate.global_position.y - scale.pan_right.global_position.y)
		print("        frame %d: crate's lowest offset from the pan %.1f" % [f, lowest])
		if not is_instance_valid(crate):
			problems.append("frame %d: the crate fell out of the pan and was freed" % f)
		elif lowest > -2.0:
			# At rest the crate's centre sits 4.7px above the pan's origin.
			problems.append("frame %d: the crate sank %.0fpx into the pan floor" % [f, lowest + 4.7])
		await _close()
	if problems.is_empty():
		_pass += 1
		print("  PASS  scale crate: a block thrown at a loaded pan never pushes its crate through")
	else:
		_fail += 1
		printerr("  FAIL  scale crate: " + "; ".join(problems))


## A block thrown steeply down off a ledge lip must not freeze in mid-air, and
## must not land in the player's cell (tester MAJ-2). Level 24, standing on the
## right end of the big block, aim frames 26-28.
func _regression_ledge_lip_throw() -> void:
	var index := GameFlow.LEVEL_IDS.find("24_heavier_than_you")
	if index < 0:
		return
	var problems: PackedStringArray = []
	# 26-28 are the tester's MAJ-2 frames; 20-23 and 25-31 the recheck's, where
	# a down-right throw used to settle behind the player (left of them).
	for f in [20, 21, 22, 23, 25, 26, 27, 28, 29, 30]:
		await _open(index)
		var err := await _run_steps([["push_to", "10"], ["hop", "R"], ["hop", "R"],
			["walk_to", "20"]])
		if err != "":
			problems.append("frame %d: could not set up (%s)" % [f, err])
			await _close()
			continue
		var feet := player.global_position
		err = await _throw(f)
		var b: Node2D = player._blocks.back() if not player._blocks.is_empty() else null
		if err != "" or b == null or not is_instance_valid(b):
			problems.append("frame %d: no block (%s)" % [f, err])
		elif b.freeze and not _touches_something(b):
			problems.append("frame %d: froze at %s touching nothing" % [f, Level.cell_of(b.global_position)])
		else:
			await _frames(60)
			if is_instance_valid(b):
				var aim_x := cos(-float(f) * TAU / 32.0)
				if absf(aim_x) > 0.2 and (b.global_position.x - feet.x) * signf(aim_x) < 0.0:
					problems.append("frame %d: aimed %s, settled at %s on the other side" % [f,
						"right" if aim_x > 0.0 else "left", Level.cell_of(b.global_position)])
		await _frames(10)
		if player.global_position.distance_to(feet) > 2.0:
			problems.append("frame %d: the player was shoved from %s to %s" % [f,
				feet.round(), player.global_position.round()])
		await _close()
	if problems.is_empty():
		_pass += 1
		print("  PASS  ledge-lip throw: a steep throw down beside a ledge lands against it")
	else:
		_fail += 1
		printerr("  FAIL  ledge-lip throw: " + "; ".join(problems))


## A level that can no longer be finished says so (tester MIN-1): level 42's
## sticky crystal lit, level 41's rope crate gone, level 47's gun gone with the
## rope still holding. And a level in its starting state is not lost.
func _regression_lost_cue() -> void:
	var problems: PackedStringArray = []
	var cases := [
		["42_spark", func() -> void:
			var c: Crystal = level.get_node("Crystal1")
			for i in 60:
				c.disintegrate(70.0 / 60.0)
				await _frame()],
		["41_cut_the_rope", func() -> void:
			for c in level.get_children():
				if c is Crate:
					c.disintegrate(999.0)],
		["47_no_beam", func() -> void:
			level.get_node("Cannon1").queue_free()],
	]
	for c: Array in cases:
		var index := GameFlow.LEVEL_IDS.find(c[0])
		if index < 0:
			continue
		await _open(index)
		if level.lost_reason() != "":
			problems.append("%s is lost at the start (%s)" % [c[0], level.lost_reason()])
		await c[1].call()
		await _frames(30)
		var banner: Node = level.find_child("Lost", true, false)
		if banner == null:
			problems.append("%s shows no lost banner" % c[0])
		else:
			print("        %s: \"%s\"" % [c[0], banner.text.replace("
", " / ")])
		await _close()
	if problems.is_empty():
		_pass += 1
		print("  PASS  lost cue: a level that can no longer be finished says so")
	else:
		_fail += 1
		printerr("  FAIL  lost cue: " + "; ".join(problems))


## Walking on into a crate just pushed onto its plate does not shove it off
## (tester MIN-1, levels 36 and 41); a held push still moves it. Level 36 with
## its cannon stopped.
func _regression_seated_crate() -> void:
	var index := GameFlow.LEVEL_IDS.find("36_press_here")
	if index < 0:
		return
	await _open(index)
	level.get_node("Cannon1").process_mode = Node.PROCESS_MODE_DISABLED
	var plate: PressurePlate = level.get_node("Plate1")
	var problems: PackedStringArray = []
	var err := await _run_steps([["push_to", "6"], ["hop", "R"], ["hop", "R"],
		["walk_to", "12"], ["push_to", "20"]])
	if err != "":
		problems.append("could not set up (%s)" % err)
	else:
		await _frames(20)
		if not plate.is_pressed():
			problems.append("the crate did not end on the plate")
		# Walk up to the crate, then keep walking into it for a quarter second.
		_press("move_right")
		for i in 60:
			await _frame()
			var touching := false
			for k in player.get_slide_collision_count():
				if player.get_slide_collision(k).get_collider() is Crate:
					touching = true
			if touching:
				break
		var crate_x := _crate_x()
		await _frames(21)
		_release("move_right")
		await _frames(20)
		print("        walked into the seated crate for 0.35s: crate x %.1f -> %.1f" % [crate_x, _crate_x()])
		if not plate.is_pressed():
			problems.append("a third of a second of walking into it shoved the crate off its plate")
		_press("move_right")
		await _frames(120)
		_release("move_right")
		await _frames(30)
		if plate.is_pressed():
			problems.append("a held push did not move the crate off the plate")
	await _close()
	if problems.is_empty():
		_pass += 1
		print("  PASS  seated crate: walking into it leaves it on the plate, a held push moves it")
	else:
		_fail += 1
		printerr("  FAIL  seated crate: " + "; ".join(problems))


## A floor crack in the next tile breaks when beamed from beside it at a
## shallow angle (tester MIN-2, level 12): from column 5, aimed at the middle
## of the crack at (6, 4).
func _regression_side_beam() -> void:
	var index := GameFlow.LEVEL_IDS.find("12_dig")
	if index < 0:
		return
	await _open(index)
	var err := await _run_steps([["walk_to", "5"]])
	var shoulder: Vector2 = player.to_global(player.arm.position)
	var f: int = player.aim_frame(Vector2(104, 72) - shoulder)
	if err == "":
		err = await _beam(f, 3.0, "Wall_6_4")
	if err == "":
		_pass += 1
		print("  PASS  side beam: a floor crack beside the player breaks (aim frame %d)" % f)
	else:
		_fail += 1
		printerr("  FAIL  side beam: aim frame %d: %s" % [f, err])
	await _close()


## A pushed crate slides over the seam between two floor pieces (tester
## MIN-4, level 19): the shelf's stone at (19, 8) meets the cracked cell at
## (20, 8), and the crate used to stop dead at x=312. Pushed before the
## cracks are beamed, so the seam is still there.
func _regression_seam_snag() -> void:
	var index := GameFlow.LEVEL_IDS.find("19_drop_zone")
	if index < 0:
		return
	await _open(index)
	var err := await _run_steps([["walk_to", "6"], ["throw", "31"], ["hop_to", "8"],
		["hop_to", "10"], ["push_to", "20"]])
	var x := NAN
	for c in level.get_children():
		if c is Crate:
			x = c.global_position.x
	if err == "" and x > 330.0:
		_pass += 1
		print("  PASS  seam: the pushed crate slid over the seam to x=%.1f" % x)
	else:
		_fail += 1
		printerr("  FAIL  seam: crate at x=%.1f (%s)" % [x, err])
	await _close()


## Level 5's shots reach the floor under the parry hint at column 14 and on to
## the ledge wall at column 5 (tester MIN-8: they used to expire around x=166).
func _regression_shot_reach() -> void:
	var index := GameFlow.LEVEL_IDS.find("05_under_fire")
	if index < 0:
		return
	await _open(index)
	var min_x := INF
	for i in 600:
		await _frame()
		for s in _projectiles():
			min_x = minf(min_x, s.global_position.x)
	if min_x < 100.0:
		_pass += 1
		print("  PASS  shot reach: level 5's shots fly to x=%.0f, past the parry hint" % min_x)
	else:
		_fail += 1
		printerr("  FAIL  shot reach: level 5's shots stop at x=%.0f" % min_x)
	await _close()


## The skips the tester found, each played as a route that must now fail:
## it must not get the player past `past_x` standing (tester section 1,
## "Cheese and skips"). Each route is tried as written and with its last
## jumps nudged, so a closed skip is not just one stance that happens to miss.
const SHORTCUTS := [
	# L19: beam the shelf's cracks, then run along the shelf and through the
	# hole without the crate, hoping to land past the slot.
	["19_drop_zone", 368.0, [["walk_to", "18"], ["beam_until", "2", "Wall_20_8"],
		["beam_until", "2", "Wall_21_8"], ["walk_to", "6"], ["throw", "31"],
		["hop_to", "8"], ["hop_to", "10"], ["hop_to", "12"], ["walk_to", "27"],
		["wait", "1.0"]]],
	["19_drop_zone", 368.0, [["walk_to", "18"], ["beam_until", "2", "Wall_21_8"],
		["walk_to", "6"], ["throw", "31"], ["hop_to", "8"], ["hop_to", "10"],
		["hop_to", "12"], ["walk_to", "27"], ["wait", "1.0"]]],
	# L21: two blocks instead of three - the third throw left out.
	["21_counterweight", 470.0, [["push_to", "6"], ["hop", "R"], ["hop", "R"],
		["walk_to", "19"], ["hop_to", "21"], ["hop_to", "22"], ["throw", "16"],
		["wait", "1.0"], ["hop_to", "25"], ["wait", "1.0"], ["throw", "13"],
		["wait", "1.5"], ["walk_to", "26"], ["hop_to", "28"], ["walk_to", "31"]]],
	["21_counterweight", 470.0, [["push_to", "6"], ["hop", "R"], ["hop", "R"],
		["walk_to", "19"], ["hop_to", "21"], ["hop_to", "22"], ["throw", "16"],
		["wait", "1.0"], ["hop_to", "25"], ["wait", "1.0"], ["throw", "13"],
		["wait", "1.5"], ["hop", "R"], ["hop", "R"], ["walk_to", "31"]]],
	# L24: one block in the near pan instead of two, then over the post and
	# the wall onto the far pan, which settles level, and up from its rim.
	["24_heavier_than_you", 520.0, [["push_to", "10"], ["hop", "R"], ["hop", "R"], ["walk_to", "20"], ["throw", "30"], ["wait", "1.5"], ["walk_to", "24"], ["walk_to", "25"], ["hop_to", "26"], ["hop_to", "28"], ["hop_to", "30"], ["wait", "1.0"], ["hop_to", "33"], ["walk_to", "36"]]],
	["24_heavier_than_you", 520.0, [["push_to", "10"], ["hop", "R"], ["hop", "R"], ["walk_to", "20"], ["throw", "30"], ["wait", "1.5"], ["walk_to", "24"], ["walk_to", "25"], ["hop_to", "26"], ["hop_to", "28"], ["hop_to", "30"], ["wait", "1.0"], ["walk_to", "31"], ["hop", "R"], ["hop", "R"], ["walk_to", "36"]]],
	["24_heavier_than_you", 520.0, [["push_to", "10"], ["hop", "R"], ["hop", "R"], ["walk_to", "20"], ["throw", "30"], ["wait", "1.5"], ["walk_to", "24"], ["walk_to", "25"], ["hop_to", "26"], ["hop_to", "28"], ["hop_to", "30"], ["wait", "1.0"], ["hop_to", "32"], ["walk_to", "36"]]],
	["24_heavier_than_you", 520.0, [["push_to", "10"], ["hop", "R"], ["hop", "R"], ["walk_to", "20"], ["throw", "30"], ["wait", "1.5"], ["walk_to", "24"], ["walk_to", "25"], ["hop_to", "26"], ["hop_to", "28"], ["hop_to", "30"], ["wait", "1.0"], ["walk_to", "31"], ["hop_to", "31"], ["hop_to", "33"], ["walk_to", "36"]]],
	# L25: leave scale 1 and its crates alone and load scale 2 straight from
	# the floor between the scales (or from scale 1's unloaded pan).
	["25_two_scales", 530.0, [["walk_to", "20"], ["throw", "6"], ["wait", "1.0"], ["throw", "6"], ["wait", "1.5"], ["hop_to", "23"], ["hop_to", "27"], ["hop_to", "28"], ["hop_to", "30"], ["wait", "0.5"], ["hop_to", "33"], ["walk_to", "40"]]],
	["25_two_scales", 530.0, [["walk_to", "21"], ["throw", "7"], ["wait", "1.0"], ["throw", "7"], ["wait", "1.5"], ["hop_to", "23"], ["hop_to", "27"], ["hop_to", "28"], ["hop_to", "30"], ["wait", "0.5"], ["hop_to", "33"], ["walk_to", "40"]]],
	["25_two_scales", 530.0, [["walk_to", "20"], ["throw", "5"], ["wait", "1.0"], ["throw", "5"], ["wait", "1.5"], ["hop_to", "23"], ["hop_to", "27"], ["hop_to", "28"], ["hop_to", "30"], ["wait", "0.5"], ["hop_to", "33"], ["walk_to", "40"]]],
	["25_two_scales", 530.0, [["walk_to", "13"], ["hop_to", "15"], ["hop_to", "16"], ["hop_to", "19"], ["wait", "1.0"], ["walk_to", "19.5"], ["throw", "6"], ["wait", "1.0"], ["throw", "6"], ["wait", "1.5"], ["hop_to", "23"], ["hop_to", "27"], ["hop_to", "28"], ["hop_to", "30"], ["wait", "0.5"], ["hop_to", "33"], ["walk_to", "40"]]],
	# L33: parry the gauntlet's shots back into the cannon instead of
	# holding the guard through it.
	["33_shield_up", 590.0, [["push_to", "6"], ["hop", "R"], ["hop", "R"], ["walk_to", "12"], ["walk_to", "12"], ["throw", "27"], ["walk_to", "13"], ["hop_to", "18"], ["walk_to", "18"], ["hop_to", "20"], ["walk_to", "24"], ["parry_until", "0", "Cannon1"], ["walk_to", "38"]]],
	["33_shield_up", 590.0, [["push_to", "6"], ["hop", "R"], ["hop", "R"], ["walk_to", "12"], ["walk_to", "12"], ["throw", "27"], ["walk_to", "13"], ["hop_to", "18"], ["walk_to", "18"], ["hop_to", "20"], ["parry_until", "0", "Cannon1"], ["walk_to", "38"]]],
]


func _regression_shortcuts() -> void:
	var problems: PackedStringArray = []
	var tried := 0
	for s: Array in SHORTCUTS:
		var index := GameFlow.LEVEL_IDS.find(s[0])
		if index < 0:
			continue
		tried += 1
		await _open(index)
		for step: Array in s[2]:
			if not _alive():
				break
			var err: String = await _do(step)
			if _verbose:
				print("          %-24s -> %s floor=%s rim=%s %s" % [" ".join(step),
					player.global_position.round() if _alive() else "-",
					player.is_on_floor() if _alive() else false,
					player._on_rim if _alive() else false, err])
		var got: bool = _alive() and player.is_on_floor() and player.global_position.x > s[1]
		print("        shortcut %s: player at %s%s" % [s[0], player.global_position.round()
			if is_instance_valid(player) else "-", "  << STILL WORKS" if got else ""])
		if got:
			problems.append("%s: the skip still gets past x=%.0f" % [s[0], s[1]])
		await _close()
	if problems.is_empty():
		_pass += 1
		print("  PASS  shortcuts: %d skip routes tried, none gets through" % tried)
	else:
		_fail += 1
		printerr("  FAIL  shortcuts: " + "; ".join(problems))


## Pan rims can't be stood on (tester recheck, rc_rim.gd): from the far pan,
## hold right and make a full jump at the corridor wall; you used to land on
## the pan's right rim and stand there, and the next full jump reached the
## corridor - one block under par in L21, L24 and L25. Direction is held the
## whole time, as the tester played it. Each level is set up one block short.
const RIM_CASES := [
	["25_two_scales", 132.0, [["walk_to", "13"], ["hop_to", "15"], ["hop_to", "16"],
		["hop_to", "19"], ["wait", "1.0"], ["beam_until", "12", "Wall_13_6"], ["wait", "1.5"],
		["walk_to", "19.5"], ["throw", "6"], ["wait", "1.5"], ["hop_to", "23"],
		["hop_to", "27"], ["hop_to", "28"], ["hop_to", "30"], ["wait", "1.0"]]],
	["24_heavier_than_you", 132.0, [["push_to", "10"], ["hop", "R"], ["hop", "R"],
		["walk_to", "20"], ["throw", "30"], ["wait", "1.5"], ["walk_to", "24"],
		["walk_to", "25"], ["hop_to", "26"], ["hop_to", "28"], ["hop_to", "30"], ["wait", "1.0"]]],
	["21_counterweight", 113.0, [["push_to", "6"], ["hop", "R"], ["hop", "R"],
		["walk_to", "19"], ["hop_to", "21"], ["hop_to", "22"], ["throw", "16"], ["wait", "1.0"],
		["hop_to", "25"], ["wait", "1.0"], ["throw", "14"], ["wait", "1.5"], ["walk_to", "26"],
		["wait", "1.0"]]],
]


func _regression_rim_stand() -> void:
	var problems: PackedStringArray = []
	for c: Array in RIM_CASES:
		var index := GameFlow.LEVEL_IDS.find(c[0])
		if index < 0:
			continue
		await _open(index)
		var err := await _run_steps(c[2])
		var top := INF
		var stood := 0
		_press("move_right")
		for jump in 4:
			await _frames(2)
			_press("jump")
			await _frames(12)
			_release("jump")
			for i in 70:
				await _frame()
				if not _alive():
					break
				top = minf(top, player.global_position.y)
				if player.is_on_floor() and player.global_position.y < 175.0 and c[0] != "21_counterweight":
					stood += 1
			await _frames(10)
		_release("move_right")
		var reached: bool = _alive() and top < c[1]
		print("        rim %s: highest y=%.0f%s%s" % [c[0], top, "  << REACHED THE CORRIDOR" if reached else "",
			"" if err == "" else " (setup: %s)" % err])
		if reached:
			problems.append("%s: jumped from the rim to y=%.0f" % [c[0], top])
		await _close()
	# The late jump (tester rc_rim2.gd late<k>): a jump held k frames after
	# first touching the rim, walking right all along. k=2 met a frame where
	# the rim sat just outside the feet check and the jump went (round 2).
	var l25: Array = RIM_CASES[0]
	for k in [0, 1, 2, 3, 4, 5, 8]:
		await _open(GameFlow.LEVEL_IDS.find(l25[0]))
		await _run_steps(l25[2])
		var top := INF
		var touched := -1
		_press("move_right")
		for i in 240:
			if _alive() and player.is_on_floor() and player.global_position.y < 172.0 and touched < 0:
				touched = i
			var want: bool = i < 12 or (touched >= 0 and i >= touched + k and i < touched + k + 12)
			if want:
				_press("jump")
			else:
				_release("jump")
			await _frame()
			if not _alive():
				break
			top = minf(top, player.global_position.y)
		_release("jump")
		_release("move_right")
		if top < 128.5:
			problems.append("25 late%d: reached y=%.0f" % [k, top])
			print("        rim late%d: highest y=%.0f  << REACHED THE CORRIDOR" % [k, top])
		await _close()
	if problems.is_empty():
		_pass += 1
		print("  PASS  rim: %d one-short pan setups and 7 late-jump timings, no jump off a rim reaches the corridor" % RIM_CASES.size())
	else:
		_fail += 1
		printerr("  FAIL  rim: " + "; ".join(problems))


## The pan bounce (tester recheck round 2, rc_bounce.gd / rc_rim2.gd post<k>):
## one block short of par, jump into the raised far pan and jump again k frames
## after landing. The pan sinks 1 px a frame under the player, so an early
## second jump left from nearly the raised height and reached the corridor
## (feet at y=128) in L24 and L25.
const BOUNCE_CASES := [
	["24_heavier_than_you", [["push_to", "10"], ["hop", "R"], ["hop", "R"],
		["walk_to", "20"], ["throw", "30"], ["wait", "1.5"], ["walk_to", "24"],
		["walk_to", "25"], ["hop_to", "26"], ["hop_to", "28"], ["wait", "0.2"]]],
	["25_two_scales", [["walk_to", "13"], ["hop_to", "15"], ["hop_to", "16"],
		["hop_to", "19"], ["wait", "1.0"], ["beam_until", "12", "Wall_13_6"], ["wait", "1.5"],
		["walk_to", "19.5"], ["throw", "6"], ["wait", "1.5"], ["hop_to", "23"],
		["hop_to", "27"], ["hop_to", "28"], ["wait", "0.2"]]],
]


func _regression_pan_bounce() -> void:
	var problems: PackedStringArray = []
	var tried := 0
	for c: Array in BOUNCE_CASES:
		var index := GameFlow.LEVEL_IDS.find(c[0])
		if index < 0:
			continue
		for k in [0, 1, 2, 4, 8, 12]:
			await _open(index)
			var err := await _run_steps(c[1])
			tried += 1
			var land := -1
			var top := INF
			_press("move_right")
			_press("jump")
			for i in 150:
				await _frame()
				if not _alive():
					break
				if i == 12:
					_release("jump")
				if land < 0 and i > 4 and player.is_on_floor():
					land = i
				if land >= 0 and i == land + k:
					_press("jump")
				if land >= 0 and i == land + k + 12:
					_release("jump")
				if land >= 0:
					top = minf(top, player.global_position.y)
			_release("jump")
			_release("move_right")
			if _verbose or top < 128.5:
				print("        bounce %s k=%d: landed f%d, highest y=%.1f%s" % [c[0], k, land, top,
					"" if err == "" else " (setup: %s)" % err])
			if top < 128.5:
				problems.append("%s k=%d reached y=%.0f" % [c[0], k, top])
			await _close()
	if problems.is_empty():
		_pass += 1
		print("  PASS  pan bounce: %d bounces one block short, none reaches a corridor" % tried)
	else:
		_fail += 1
		printerr("  FAIL  pan bounce: " + "; ".join(problems))


## Par-route margins (tester recheck round 2, rc_aim24.gd / rc_l21d.gd): the
## intended throws went in at one aim step on L24 and at a scatter of steps on
## L21. Every aim in each window below must put the block in the tray, so a
## player a step or two off still makes par.
const MARGIN_CASES := [
	["24_heavier_than_you", [["push_to", "10"], ["hop", "R"], ["hop", "R"],
		["walk_to", "20"], ["throw", "30"], ["wait", "1.2"]], [25, 26, 27, 28], [], 2],
	["21_counterweight", [["push_to", "6"], ["hop", "R"], ["hop", "R"], ["walk_to", "19"],
		["hop_to", "21"], ["hop_to", "22"], ["throw", "16"], ["wait", "1.0"], ["hop_to", "25"],
		["wait", "1.0"]], [11, 12, 13], [["wait", "1.0"], ["walk_to", "25.5"], ["wait", "0.3"],
		["throw", "13"]], 3],
	["21_counterweight", [["push_to", "6"], ["hop", "R"], ["hop", "R"], ["walk_to", "19"],
		["hop_to", "21"], ["hop_to", "22"], ["throw", "16"], ["wait", "1.0"], ["hop_to", "25"],
		["wait", "1.0"], ["throw", "13"], ["wait", "1.0"], ["walk_to", "25.5"], ["wait", "0.3"]],
		[11, 12, 13, 14, 15], [], 3],
]


func _regression_par_margins() -> void:
	var problems: PackedStringArray = []
	var tried := 0
	for c: Array in MARGIN_CASES:
		var index := GameFlow.LEVEL_IDS.find(c[0])
		if index < 0:
			continue
		for aim: int in c[2]:
			await _open(index)
			var steps: Array = c[1].duplicate()
			steps.append(["throw", str(aim)])
			steps.append_array(c[3])
			steps.append(["wait", "1.5"])
			var err := await _run_steps(steps)
			tried += 1
			var in_pan := 0
			for b in get_tree().get_nodes_in_group("block_in_pan"):
				if level.is_ancestor_of(b):
					in_pan += 1
			if _verbose or err != "" or in_pan != c[4]:
				print("        margin %s aim %d: %d in the tray%s" % [c[0], aim, in_pan,
					"" if err == "" else " (%s)" % err])
			if err != "" or in_pan != c[4]:
				problems.append("%s aim %d: %d of %d in the tray" % [c[0], aim, in_pan, c[4]])
			await _close()
	if problems.is_empty():
		_pass += 1
		print("  PASS  par margins: %d throws across the aim windows, every one in the tray" % tried)
	else:
		_fail += 1
		printerr("  FAIL  par margins: " + "; ".join(problems))


## The x of the crate nearest the level's first plate.
func _crate_x() -> float:
	var plate: Node2D = level.get_node_or_null("Plate1")
	var best := NAN
	for c in level.get_children():
		if c is Crate and plate and (is_nan(best) or absf(c.global_position.x - plate.global_position.x)
				< absf(best - plate.global_position.x)):
			best = c.global_position.x
	return best


## Whether a frozen block is resting against anything: terrain, another block,
## a crate. A shape a little bigger than the block finds its neighbours.
func _touches_something(b: Node2D) -> bool:
	var probe := RectangleShape2D.new()
	probe.size = Vector2(18, 18)
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = probe
	q.transform = Transform2D(0.0, b.global_position)
	q.collision_mask = 1 | 8
	q.exclude = [b.get_rid()]
	return not b.get_world_2d().direct_space_state.intersect_shape(q, 1).is_empty()


func _open(index: int) -> void:
	await _close()
	_door_used = false
	_shots_seen.clear()
	GameFlow.current = index
	GameFlow.shard_taken = false
	level = PuzzleLevel.make(GameFlow.LEVELS[index])
	add_child(level)
	for i in 10:
		await get_tree().physics_frame
	player = level.get_node("Player")
	player.parried.connect(func(): _parried = true)
	var door: Door = level.get_node("Door")
	door.entered.connect(func(): _door_used = true)


func _close() -> void:
	_release_all()
	if level and is_instance_valid(level):
		level.free()
	level = null
	player = null
	await get_tree().process_frame
	var landed: Node = get_tree().current_scene
	if landed:
		landed.free()
	get_tree().current_scene = null
	await get_tree().process_frame


# ----------------------------------------------------------------- input ---

func _release_all() -> void:
	for a in ["move_left", "move_right", "jump", "create", "disintegrate", "block"]:
		_release(a)
	_aim_frame = -1


func _frame() -> void:
	await get_tree().physics_frame
	_push_mouse()


func _frames(n: int) -> void:
	for i in n:
		await _frame()


func _alive() -> bool:
	return is_instance_valid(player) and not player.is_dead() and not _door_used


## Keep the cursor where the aim frame says, relative to the shoulder, every
## physics frame - the player re-reads the mouse each frame, and moving changes
## where "up-right of me" is on screen.
func _push_mouse() -> void:
	if _touch_mode or _aim_frame < 0 or not is_instance_valid(player) or not player.is_inside_tree():
		return
	var shoulder: Vector2 = player.to_global(player.arm.position)
	var w: Vector2 = shoulder + Player_frame_dir(_aim_frame) * 100.0
	var vp := player.get_viewport()
	var sp: Vector2 = vp.get_canvas_transform() * w
	var ip: Vector2 = get_tree().root.get_final_transform() * sp
	var m := InputEventMouseMotion.new()
	m.position = ip
	m.global_position = ip
	Input.parse_input_event(m)
	Input.flush_buffered_events()


static func Player_frame_dir(frame: int) -> Vector2:
	return Vector2.RIGHT.rotated(-float(frame) * TAU / 32.0)


func _set_aim(f: int) -> void:
	_aim_frame = f
	if _touch_mode:
		# A thumb on the aim pad in the frame's direction, then lifted: the
		# player keeps the last aimed direction, as with the right stick.
		var tc := _tc()
		if tc:
			var at: Vector2 = tc.aim_centre() + Player_frame_dir(f) * TouchControls.AIM_R * 0.9
			_screen(3, at, true)
			await _frames(2)
			_screen(3, at, false)
	for i in 3:
		await _frame()


# ------------------------------------------------------------ touch mode ---
## `-- touch`: every press goes through the on-screen controls (Android D1) as
## real touch events instead of `Input.action_press`, and aim through the aim
## pad instead of the mouse. Same solutions, same pars: this is the proof that
## every level can be finished by touch. Regressions are not run in this mode.

var _touch_mode := false
var _held := {}
const FINGER := {"move_left": 1, "move_right": 1, "jump": 2, "create": 4,
	"disintegrate": 5, "block": 6}
const BUTTON := {"jump": "jump", "create": "create", "disintegrate": "beam", "block": "guard"}


func _tc() -> TouchControls:
	if not is_instance_valid(player) or not player.is_inside_tree():
		return null
	return player.get_node("HUD").touch


## A touch at a point on the canvas, sent the way a screen sends it.
func _screen(index: int, at: Vector2, pressed: bool, drag := false) -> void:
	var e: InputEvent
	if drag:
		e = InputEventScreenDrag.new()
	else:
		e = InputEventScreenTouch.new()
		e.pressed = pressed
	e.index = index
	e.position = get_tree().root.get_final_transform() * at
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _press(a: String) -> void:
	if not _touch_mode:
		Input.action_press(a)
		return
	if _held.has(a):
		return
	var tc := _tc()
	if tc == null:
		return
	if a == "move_left" or a == "move_right":
		_release("move_right" if a == "move_left" else "move_left")
		var home: Vector2 = tc._stick_home
		_screen(1, home, true)
		_screen(1, home + Vector2(TouchControls.STICK_R * (1.0 if a == "move_right" else -1.0), 0), true, true)
	else:
		_screen(FINGER[a], tc.buttons[BUTTON[a]].centre, true)
	_held[a] = true


func _release(a: String) -> void:
	if not _touch_mode:
		Input.action_release(a)
		return
	if not _held.has(a):
		return
	_held.erase(a)
	var tc := _tc()
	if tc == null:
		Input.action_release(a)
		return
	if a == "move_left" or a == "move_right":
		_screen(1, tc._stick_home, false)
	else:
		_screen(FINGER[a], tc.buttons[BUTTON[a]].centre, false)


func _tap(action: String) -> void:
	_press(action)
	await _frame()
	_release(action)
	await _frame()


func _target_x(col: String) -> float:
	return float(col) * 16.0 + 8.0


# ----------------------------------------------------------------- verbs ---

## Returns "" on success, or what went wrong.
func _do(step: Array) -> String:
	if not _alive():
		return "" if _door_used else "the player is not alive"
	var verb: String = step[0]
	var a: Array = step.slice(1)
	match verb:
		"walk_to", "push_to":
			return await _walk_to(_target_x(a[0]), float(a[1]) if a.size() > 1 else 1.5)
		"guard_to":
			# Walk with the guard held the whole way (slower, a third of the damage).
			_press("block")
			var err: String = await _walk_to(_target_x(a[0]), 1.5)
			_release("block")
			return err
		"hop":
			return await _hop(1 if a[0] == "R" else -1, INF)
		"leap":
			# A full-height jump: jump held 12 frames, the direction held until
			# landed (the tester's `leap`). `hop` only taps jump.
			return await _hop(1 if a[0] == "R" else -1, INF, 12)
		"hop_to":
			var tx := _target_x(a[0])
			return await _hop(1 if tx > player.global_position.x else -1, tx)
		"jump":
			return await _hop(0, INF)
		"aim":
			await _set_aim(int(a[0]))
			return ""
		"throw":
			return await _throw(int(a[0]))
		"beam":
			return await _beam(int(a[0]), float(a[1]), "")
		"beam_until":
			return await _beam(int(a[0]), 8.0, a[1])
		"wait":
			await _frames(int(float(a[0]) * 60.0))
			return ""
		"wait_energy":
			for i in 1200:
				if not _alive() or player.energy >= float(a[0]):
					return ""
				await _frame()
			return "energy never reached %s" % a[0]
		"wait_shot_pass":
			return await _wait_shot_pass()
		"wait_fired":
			return await _wait_fired(a[0], float(a[1]) if a.size() > 1 else 0.0)
		"parry":
			return await _parry(int(a[0]))
		"parry_until":
			# Parry every shot that comes, aimed at frame F, until NODE is gone
			# and no shot is left in flight towards the player.
			var target: Node = level.find_child(a[1], true, false)
			if target == null:
				return "no node named %s" % a[1]
			var now: bool = a.size() > 2 and a[2] == "now"
			for n in 12:
				if not is_instance_valid(target) and (now or _incoming().is_empty()):
					return ""
				var err: String = await _parry(int(a[0]))
				if err != "":
					return err if is_instance_valid(target) else ""
			return "%s still stands after 12 parries" % a[1]
		"expect_shard":
			return "" if GameFlow.shard_taken else "the shard was not picked up"
		"expect_door":
			var limit := int((float(a[0]) if a.size() > 0 else 3.0) * 60.0)
			for i in limit:
				if _door_used:
					return ""
				await _frame()
			return "the exit was not entered"
	return "unknown verb `%s`" % verb


func _walk_to(x: float, tol: float) -> String:
	var stall := 0
	var last := player.global_position.x
	for i in 1800:
		if not _alive():
			break
		var dx := x - player.global_position.x
		if absf(dx) <= tol:
			break
		_release("move_left")
		_release("move_right")
		_press("move_right" if dx > 0.0 else "move_left")
		await _frame()
		if not _alive():
			break
		if absf(player.global_position.x - last) < 0.05:
			stall += 1
			if stall > 45:
				_release("move_left")
				_release("move_right")
				return "walking stalled at x=%.1f (wanted %.1f)" % [player.global_position.x, x]
		else:
			stall = 0
		last = player.global_position.x
	_release("move_left")
	_release("move_right")
	await _settle_on_floor()
	return ""


func _settle_on_floor() -> void:
	for i in 240:
		if not _alive() or player.is_on_floor():
			break
		await _frame()
	await _frames(2)


func _hop(dir: int, stop_x: float, hold := 1) -> String:
	var act := "move_right" if dir > 0 else "move_left"
	if dir != 0:
		_press(act)
		await _frame()
	_press("jump")
	await _frame()
	if hold <= 1:
		_release("jump")
	var left_floor := false
	for i in 240:
		if i == hold - 1:
			_release("jump")
		if not _alive():
			break
		if dir != 0 and stop_x != INF and Input.is_action_pressed(act):
			if (player.global_position.x - stop_x) * dir >= -0.5:
				_release(act)
		if not player.is_on_floor():
			left_floor = true
		elif left_floor:
			break
		await _frame()
	if dir != 0:
		_release(act)
	await _settle_on_floor()
	return "" if left_floor or not _alive() else "the jump never left the floor"


func _throw(f: int) -> String:
	await _set_aim(f)
	var before: int = player.creates_used
	_thrown_from = player.global_position
	_thrown_frame = player.aim_frame(player.aim_dir)
	await _tap("create")
	if player.creates_used == before:
		return "Create was refused (energy %.0f, budget left %d)" % [player.energy, player.budget_left()]
	var b: Node = player._blocks.back() if not player._blocks.is_empty() else null
	for i in 240:
		if b == null or not is_instance_valid(b) or b.freeze or b.is_in_group(CreatedBlock_IN_PAN()):
			break
		await _frame()
	await _frames(4)
	if b != null and is_instance_valid(b):
		print("        throw %d -> %s%s  (from x=%.1f, aimed frame %d)" % [f, Level.cell_of(b.global_position),
			"" if b.freeze else " (loose)", _thrown_from.x, _thrown_frame])
	else:
		print("        throw %d -> lost" % f)
	return ""


static func CreatedBlock_IN_PAN() -> String:
	return "block_in_pan"


func _beam(f: int, secs: float, node_name: String) -> String:
	await _set_aim(f)
	var target: Node = null
	if node_name != "":
		target = level.find_child(node_name, true, false)
		if _verbose and target: print("        target ", target.get_path(), " ", target.get_instance_id())
		if target == null:
			return "no node named %s" % node_name
	_press("disintegrate")
	var limit := int(secs * 60.0)
	var gone := false
	for i in limit:
		await _frame()
		if not _alive():
			break
		# Not `target != null`: a freed object compares equal to null, so that
		# test would never see the target go.
		if node_name != "" and not is_instance_valid(target):
			gone = true
			break
	if _verbose and is_instance_valid(player):
		var cs: PackedStringArray = []
		for k in player.beam_cast.get_collision_count():
			cs.append(str(player.beam_cast.get_collider(k)))
		print("          pressed=%s enabled=%s dead=%s beam visible=%s firing=%s blocking=%s cast hits=%s" % [Input.is_action_pressed("disintegrate"), player.beam_enabled, player.is_dead(), player.beam.visible,
			player.beam_firing(), player.is_blocking(), cs])
	var hit_at: Vector2 = player.to_global(player.impact.position) if is_instance_valid(player) else Vector2.ZERO
	var hitting: bool = is_instance_valid(player) and player.impact.visible
	_release("disintegrate")
	await _frames(3)
	if not _alive():
		return ""  # the caller reports a death; "still stands" would hide it
	if node_name != "" and not gone:
		var where := ("ends at %s, cell %s" % [hit_at, Level.cell_of(hit_at)]) if hitting else "hits nothing"
		return "%s still stands after %.1fs of beam (beam %s; aim %s from %s)" % [
			node_name, secs, where, player.aim_dir, player.global_position]
	return ""


## " crates [(x, y) ...]" by cell, for verbose output; empty when there are none.
func _crates() -> String:
	var cells: PackedStringArray = []
	for c in level.get_children():
		if c is Crate:
			cells.append(str(Level.cell_of(c.global_position)))
	var out := "" if cells.is_empty() else " crates " + " ".join(cells)
	for c in level.get_children():
		if c is Cannon:
			out += " %s(%.0fhp)" % [c.name, c.get("_health")]
	for c in level.get_children():
		if c is BalanceScale:
			out += " %s L%.0f/R%.0f" % [c.name, c.load_on(c.pan_left), c.load_on(c.pan_right)]
	for c in level.get_children():
		if c is PressurePlate:
			out += " %s(%.0f%s)" % [c.name, c.weight(), "*" if c.is_active() else ""]
		elif c is Gate:
			out += " %s(%s)" % [c.name, "open" if c.is_open() else "shut"]
		elif c is Crystal:
			out += " %s(%s)" % [c.name, "lit" if c.lit else "dark"]
		elif c is Rope:
			out += " %s(%s)" % [c.name, "cut" if c.is_cut() else "held"]
	return out


func _projectiles() -> Array:
	var out: Array = []
	for c in level.get_children():
		if c is Area2D and c.has_method("configure"):
			out.append(c)
	return out


## Shots still heading for the player.
func _incoming() -> Array:
	var out: Array = []
	for s in _projectiles():
		if s.get("parried"):
			continue
		var v: Vector2 = s.get("_velocity")
		if v.dot(player.global_position - s.global_position) > 0.0:
			out.append(s)
	return out


func _wait_shot_pass() -> String:
	var px := player.global_position.x
	var sides := {}
	for s in _projectiles():
		sides[s] = signf(s.global_position.x - px)
	for i in 900:
		await _frame()
		if not _alive():
			return ""
		for s in _projectiles():
			var side := signf(s.global_position.x - player.global_position.x)
			if sides.has(s) and side != sides[s] and side != 0.0:
				await _frames(2)
				return ""
			sides[s] = side
	return "no shot passed in 15s"


## Wait for cannon NODE's next shot, then SECS more. Cannons fire on a clock,
## so "just after it fires" is the one moment a timing solution can name.
func _wait_fired(node_name: String, after: float) -> String:
	var c: Node = level.find_child(node_name, true, false)
	if c == null:
		return "no node named %s" % node_name
	var last: float = c.get("_t")
	for i in 900:
		await _frame()
		if not _alive():
			return ""
		if not is_instance_valid(c):
			return "%s is gone" % node_name
		var t: float = c.get("_t")
		if t < last:
			await _frames(int(after * 60.0))
			return ""
		last = t
	return "%s never fired" % node_name


func _parry(f: int) -> String:
	await _set_aim(f)
	_parried = false
	for i in 900:
		await _frame()
		if not _alive():
			return ""
		for s in _projectiles():
			if s.get("_reflected"):
				continue
			var d: Vector2 = player.global_position + Vector2(0, -10) - s.global_position
			var v: Vector2 = s.get("_velocity") if s.get("_velocity") != null else Vector2.ZERO
			# Arriving within the next ~5 frames: raise the guard now.
			if v.dot(d) > 0.0 and d.length() < maxf(14.0, v.length() * 5.0 / 60.0 + 8.0):
				_press("block")
				for k in 20:
					await _frame()
					if _parried:
						break
				_release("block")
				await _frames(4)
				if _verbose and _parried:
					for s2 in _projectiles():
						if s2.get("parried"):
							print("          parried shot at %s vel %s mask %d" % [s2.global_position.round(), s2.get("_velocity"), s2.collision_mask])
				return "" if _parried else "the guard went up but the shot was not parried"
	return "no shot arrived to parry"
