extends Node
## Adversarial pass over the sandbox level specifically.
##
##   godot --headless --path . devtools/qa_sandbox.tscn
##
## Deliberately not written to pass. `test_gameplay.tscn` asserts that the
## sandbox *contains* each mechanic; this asks whether each one can actually be
## used from where the player is standing, which is a different question and the
## one a level gets wrong. It drives real input and real physics rather than
## calling methods directly, because "the method works" and "the player can do
## it" have already diverged once in this project.
##
## Reports three verdicts: PASS, FAIL (a broken claim), and BLOCKED (a zone the
## player cannot get through at all, which is worse than a failed assertion
## because everything downstream of it is unreachable).

const SANDBOX := "res://scenes/test_level.tscn"

var _pass := 0
var _fail := 0
var _blocked := 0

var level: Node2D = null
var player: Node2D = null


func _ready() -> void:
	await _boot()
	await _measure_mobility()
	await _probe_the_gap()
	await _probe_breakable_wall()
	await _probe_cannons()
	await _probe_parry_a_cannon()
	await _probe_potions()
	await _probe_hazards()
	await _probe_reset()
	print("\nSANDBOX RESULT pass=%d fail=%d blocked=%d" % [_pass, _fail, _blocked])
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


func _boot() -> void:
	level = load(SANDBOX).instantiate() as Node2D
	add_child(level)
	for i in 6:
		await get_tree().physics_frame
	player = get_tree().get_first_node_in_group("player") as Node2D


func _settle(frames := 4) -> void:
	for i in frames:
		await get_tree().physics_frame


## Put the player somewhere and let them land, without the fall plane killing
## them on the way.
func _place(x: float, y: float) -> void:
	player.global_position = Vector2(x, y)
	player.velocity = Vector2.ZERO
	await _settle(6)


## Hold a direction for N frames and report how far they actually travelled.
func _run(dir: String, frames: int) -> float:
	var from := player.global_position.x
	Input.action_press(dir)
	for i in frames:
		await get_tree().physics_frame
	Input.action_release(dir)
	return player.global_position.x - from


# ------------------------------------------------------------------ probes ---

func _measure_mobility() -> void:
	print("\n== what the player can actually do")
	# Derived, then used as the yardstick for every gap in the level. A jump is
	# symmetric, so airtime is 2 * v / g and reach is speed * airtime.
	var airtime: float = 2.0 * absf(player.jump_velocity) / player.gravity
	var reach: float = player.speed * airtime
	_info("jump airtime %.2fs, running jump clears ~%.0fpx (%.1f tiles)"
		% [airtime, reach, reach / 16.0])
	var burst: int = int(player.max_energy / player.create_cost)
	_info("create burst %d blocks, then one per %.2fs at %.0f/s regen"
		% [burst, player.create_cost / player.energy_regen, player.energy_regen])
	_info("throw speed %.0f px/s" % player.throw_speed)
	_ok(reach > 16.0, "the player can jump at least one tile")


func _probe_the_gap() -> void:
	print("\n== zone 1->2: the gap that must be bridged")
	# Floor runs 0..21 then resumes at 30: an 8-tile hole with no bottom.
	var near_edge := 22.0 * 16.0
	var far_edge := 30.0 * 16.0
	var width := far_edge - near_edge
	var airtime: float = 2.0 * absf(player.jump_velocity) / player.gravity
	var reach: float = player.speed * airtime
	_info("gap is %.0fpx (%.1f tiles); a running jump clears %.0fpx"
		% [width, width / 16.0, reach])

	# 1. Can it be jumped?
	await _place(near_edge - 80.0, 460.0)
	var start_x := player.global_position.x
	Input.action_press("move_right")
	await _settle(14)
	Input.action_press("jump")
	await _settle(40)
	Input.action_release("jump")
	Input.action_release("move_right")
	await _settle(10)
	var crossed_by_jump: bool = player.global_position.x > far_edge \
		and not player.is_dead()
	_info("after a running jump from %.0f the player is at %.0f (dead=%s)"
		% [start_x, player.global_position.x, str(player.is_dead())])

	# 2. Can it be bridged? This is the real question, and it is about where a
	#    thrown block can possibly come to rest: a created block freezes on
	#    *first solid impact*, so over a hole with no bottom there is nothing
	#    for it to freeze against.
	if player.is_dead():
		_blocked_by("the player died trying to cross the gap, so the bridge "
			+ "test cannot run from here")
		return

	# Blocks are launched directly rather than through Create. `_update_aim()`
	# rewrites `aim_dir` from the mouse every physics frame, and headless has no
	# cursor, so forcing the player's aim does not survive to the next frame -
	# an earlier version of this probe threw four blocks up-left and counted
	# them landing safely behind the player as a successful bridge.
	await _place(near_edge - 24.0, 460.0)
	var landed := 0
	for i in 4:
		var b2: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
		b2.thrower = player
		level.add_child(b2)
		b2.global_position = Vector2(near_edge - 8.0, 460.0)
		b2.linear_velocity = Vector2.RIGHT * player.throw_speed
		await _settle(45)
		if is_instance_valid(b2) and b2.landed:
			landed += 1
			_info("   block %d came to rest at x=%.0f (gap is %.0f..%.0f)"
				% [i + 1, b2.global_position.x, near_edge, far_edge])
		else:
			_info("   block %d never landed - it fell through the gap" % (i + 1))
	_info("4 blocks thrown flat across the gap; %d came to rest" % landed)

	if landed == 0:
		_blocked_by("the %.1f-tile gap cannot be jumped (%.1f-tile reach) and "
			% [width / 16.0, reach / 16.0]
			+ "cannot be bridged either - a block thrown over a bottomless hole "
			+ "never hits anything, so it falls to the kill plane and is freed. "
			+ "Zone 2 onward is unreachable by normal play.")
	else:
		_ok(landed > 0, "blocks can be landed in the gap to bridge it")
	_ok(crossed_by_jump or landed > 0,
		"the gap is crossable by some means (jump or bridge)")


func _probe_breakable_wall() -> void:
	print("\n== zone 3: the breakable wall")
	var walls: Array = []
	for n in level.get_children():
		if n is BreakableWall:
			walls.append(n)
	_ok(walls.size() > 0, "breakable walls exist (%d)" % walls.size())
	if walls.is_empty():
		return

	# The corridor wall is the 2x4 patch at x=38..39, y=26..29.
	var corridor: Array = []
	for w in walls:
		var tx: int = int(w.position.x / 16.0)
		if tx == 38 or tx == 39:
			corridor.append(w)
	_ok(corridor.size() == 8,
		"the corridor wall is 2x4 cells (%d found)" % corridor.size())

	# Does it actually stop you? Stand to its left and run right.
	await _place(36.0 * 16.0, 460.0)
	if player.is_dead():
		_blocked_by("cannot reach the breakable wall to test it")
		return
	var moved := await _run("move_right", 50)
	_info("running right into the wall moved the player %.0fpx" % moved)
	_ok(moved < 48.0, "the intact wall blocks passage")

	# Break the lower half and try again. Only the cells the player's body
	# occupies need to go - 24px of player against 16px cells.
	for w in corridor:
		var ty: int = int(w.position.y / 16.0)
		if ty >= 28:
			w.disintegrate(9999.0)
	await _settle(6)
	var moved2 := await _run("move_right", 60)
	_info("after breaking the bottom two rows the player moved %.0fpx" % moved2)
	_ok(moved2 > 48.0, "breaking the wall opens the corridor")


func _probe_cannons() -> void:
	print("\n== zone 4: cannons")
	var cannons: Array = []
	for n in level.get_children():
		if n is Cannon:
			cannons.append(n)
	_ok(cannons.size() >= 2, "the gallery has cannons (%d)" % cannons.size())
	if cannons.is_empty():
		return

	for p in get_tree().get_nodes_in_group("projectile"):
		p.queue_free()
	await _settle(2)

	# Park the player far away: a cannon must fire regardless.
	await _place(70.0 * 16.0, 300.0)
	var c: Cannon = cannons[0]
	var budget: int = int(c.fire_interval * 1.6 / get_physics_process_delta_time())
	while budget > 0 and get_tree().get_nodes_in_group("projectile").is_empty():
		await get_tree().physics_frame
		budget -= 1
	var shots: int = get_tree().get_nodes_in_group("projectile").size()
	_ok(shots > 0, "a cannon fires with nobody in front of it (%d shots)" % shots)

	# How far does a shot actually get? "A projectile existed for one frame" is
	# not the same claim as "the cannon threatens anything", and the two had
	# already been conflated once.
	var tracked: Node2D = null
	for p in get_tree().get_nodes_in_group("projectile"):
		if is_instance_valid(p) 				and p.global_position.distance_to(c.global_position) < 48.0:
			tracked = p
			break
	if tracked:
		var origin: Vector2 = tracked.global_position
		var reached := 0.0
		for i in 180:
			if not is_instance_valid(tracked):
				break
			reached = maxf(reached, tracked.global_position.distance_to(origin))
			await get_tree().physics_frame
		_info("a shot travelled %.0fpx from its muzzle before dying" % reached)
		_ok(reached > 48.0,
			"a cannon shot clears its own barrel and travels (%.0fpx)" % reached)

	# Does a cannon shot damage an enemy? It should not - projectile.tscn masks
	# the enemy layer out - and a tester should confirm the documented hole
	# rather than assume it.
	var enemies := get_tree().get_nodes_in_group("enemy")
	if not enemies.is_empty():
		var e = enemies[0]
		# Enemy health is private; the HUD-facing ratio is the public read.
		var hp_before: float = e._health
		var live := get_tree().get_nodes_in_group("projectile")
		if not live.is_empty():
			var shot = live[0]
			if is_instance_valid(shot):
				shot.global_position = e.global_position
				await _settle(4)
			_info("a shot moved onto an enemy: health %.0f -> %.0f"
				% [hp_before, e._health])
			_ok(is_equal_approx(e._health, hp_before),
				"an unparried shot passes through enemies (documented hole, not a regression)")

	# Does a cannon shot damage a breakable wall? Also expected no: a shot dies
	# on any solid contact without dealing damage to terrain.
	var wall: BreakableWall = null
	for n in level.get_children():
		if n is BreakableWall:
			wall = n
			break
	if wall:
		var ratio_before: float = wall.health_ratio()
		for p in get_tree().get_nodes_in_group("projectile"):
			if is_instance_valid(p):
				p.global_position = wall.global_position
		await _settle(4)
		_ok(is_equal_approx(wall.health_ratio(), ratio_before),
			"enemy fire does not break walls (open design question, not a bug)")


func _probe_parry_a_cannon() -> void:
	print("\n== the guard against real cannon fire")
	# Stand in front of the right-facing cannon and parry what it sends.
	var c: Cannon = null
	for n in level.get_children():
		if n is Cannon and is_equal_approx(n.aim_degrees, 0.0):
			c = n
			break
	if c == null:
		_blocked_by("no right-facing cannon to parry")
		return

	await _place(c.global_position.x + 70.0, 460.0)
	if player.is_dead():
		_blocked_by("cannot stand in front of the cannon")
		return
	player.health = player.max_health
	player.energy = 0.0

	# Wait for a shot *from this cannon*. `shots[0]` was whichever projectile
	# happened to be first in the group, which was usually another cannon's and
	# often already expiring - so the tracked shot never arrived, the guard never
	# went up, and the health and energy assertions passed on a parry that had
	# not happened. Energy "refunded" was ordinary regen.
	for p in get_tree().get_nodes_in_group("projectile"):
		p.queue_free()
	await _settle(2)
	var shot: Node2D = null
	var budget: int = int(c.fire_interval * 2.5 / get_physics_process_delta_time())
	while budget > 0 and shot == null:
		for p in get_tree().get_nodes_in_group("projectile"):
			if is_instance_valid(p) 					and p.global_position.distance_to(c.global_position) < 48.0:
				shot = p
				break
		if shot == null:
			await get_tree().physics_frame
			budget -= 1
	if shot == null:
		_blocked_by("no shot appeared at the right-facing cannon's muzzle")
		return

	# Timing matters and the first two attempts got it wrong in both directions.
	# The guard has to go up close enough that the 0.18s window is still open on
	# contact: at 150 px/s, 34px away is 0.23s of travel, so the window had
	# already shut and this was testing a plain block. 18px is ~0.12s.
	#
	# The reflected mask is also polled rather than sampled on a fixed frame,
	# because the swap is deferred - reading it one frame after the guard rose
	# reads the shot as un-reflected simply because it has not been hit yet.
	var raised := false
	var saw_reflected := false
	var guard_frames := 0
	var hp_at_contact: float = player.health
	for i in 300:
		if not is_instance_valid(shot):
			break
		if not raised and shot.global_position.distance_to(player.global_position) < 18.0:
			Input.action_press("block")
			raised = true
			hp_at_contact = player.health
		if raised:
			guard_frames += 1
			if is_instance_valid(shot) 					and shot.collision_mask == Projectile.REFLECTED_MASK:
				saw_reflected = true
				break
			if guard_frames > 24:
				break
		await get_tree().physics_frame
	Input.action_release("block")
	_info("guard raised=%s after %d frames; reflected seen=%s; hp %.0f -> %.0f"
		% [str(raised), guard_frames, str(saw_reflected),
			hp_at_contact, player.health])

	_ok(raised, "a shot from this cannon reached the player")
	if not raised:
		_blocked_by("no contact, so the parry assertions were not evaluated")
		await _settle(2)
		return
	_ok(is_equal_approx(player.health, player.max_health),
		"a parried cannon shot costs no health (hp %.0f)" % player.health)
	_ok(saw_reflected, "the parried shot changed sides")
	await _settle(2)


func _probe_potions() -> void:
	print("\n== potions: reachable, and honest about full health")
	var potions: Array = []
	for n in level.get_children():
		if n is Potion:
			potions.append(n)
	_ok(potions.size() > 0, "potions exist (%d)" % potions.size())

	for p in potions:
		# Read the name first: a successful pickup frees the node, and asking a
		# freed object for its name is an error rather than a failed assertion.
		var who: String = p.name
		var where: Vector2 = p.global_position
		player.health = player.max_health * 0.3
		await _place(where.x, where.y - 4.0)
		await _settle(6)
		var taken := not is_instance_valid(p)
		_ok(taken, "%s is reachable and picked up" % who)
		if taken:
			_info("   health after pickup: %.0f" % player.health)
		else:
			_info("   potion at %s; player ended at %s (dead=%s, hp=%.0f)"
				% [str(where), str(player.global_position),
					str(player.is_dead()), player.health])
			# Walking into it is the real interaction. An Area2D only fires
			# body_entered on a crossing, so a player who is teleported in
			# already overlapping never triggers it - the same shape as the
			# door defect that is already recorded under Done.
			await _place(where.x - 40.0, where.y - 4.0)
			var walked := await _run("move_right", 60)
			_info("   walked %.0fpx into it; taken now=%s"
				% [walked, str(not is_instance_valid(p))])


func _probe_hazards() -> void:
	print("
== hazards and bounds")
	_info("kill_y=%.0f, bounds=%s" % [level.kill_y, str(level.bounds)])

	# The 8-tile ditch is survivable on purpose: it has a floor at y=33, so a
	# block thrown into it lands and crossing is a build problem rather than an
	# instant death. It used to be bottomless, which made it impassable.
	await _place(26.0 * 16.0, 420.0)
	await _settle(60)
	_ok(not player.is_dead(),
		"the ditch is survivable - a build problem, not a death trap")
	_info("   landed in the ditch at y=%.0f" % player.global_position.y)
	var out := await _run("move_right", 70)
	_ok(absf(out) < 112.0,
		"the ditch cannot simply be walked out of (moved %.0fpx)" % out)

	# The lethal hole is the 2-tile disposal slot at x=76..77, narrow enough to
	# jump over, there so blocks can be thrown away. Tested with a block rather
	# than the player: a player death calls GameFlow.player_died(), which
	# changes scene, frees this level underneath the probe and takes every
	# assertion after it down with it.
	var b3: RigidBody2D = load("res://scenes/created_block.tscn").instantiate()
	level.add_child(b3)
	b3.global_position = Vector2(76.5 * 16.0, 440.0)
	await _settle(90)
	_ok(not is_instance_valid(b3),
		"a block dropped into the disposal slot is freed by the kill plane")


func _probe_reset() -> void:
	print("\n== reset")
	var controls := level.get_node_or_null("Controls")
	_ok(controls != null, "the controls overlay is present")
	if controls == null:
		return
	_ok(controls.get_node_or_null("Reset") != null, "reset is an on-screen button")
	var btn := controls.get_node_or_null("Reset") as Button
	if btn:
		_ok(btn.focus_mode == Control.FOCUS_NONE,
			"the button refuses focus, so it cannot swallow jump")
	_ok(controls.has_method("reset"), "reset() is callable")
