extends CharacterBody2D
## Alchemist player controller: mouse aim snapped to 32 directions,
## left hand Create, right hand Disintegrate, and a guard on `block`.
##
## The guard is the third verb and it is a timing mechanic: holding it softens a
## hit, but the perfect-block window is measured from the *press*, so a held
## guard stops parrying. A parry costs no health, pays energy back, and turns an
## incoming shot around (`Projectile._reflect`).
##
## Art contract (see assets/ASSETS.md):
##   body sheets are 32x32 strips, drawn facing right, origin at the feet
##   (bottom-centre of the frame, so the Body offset is (-16, -32))
##   aim-arm sheets are DIR_COUNT frames of 24x24, counter-clockwise from east,
##   pivot at the cell centre (12, 12)
##   the shoulder anchor is pixel (18, 17) of the frame: SHOULDER from the feet
##   origin facing right, SHOULDER_LEFT_X when the body is flipped
##   idle/run/jump have a two-armed sheet (rest) and a one-armed *_aim sheet
##   (AimArm shown); cast is one-armed only; hurt/block are two-armed only
##   the art grew from 24px to 32px; the 10x20 hitbox did not

## Aim directions, and therefore frames in an aim-arm sheet. Changing this means
## regenerating the arm strips (`AIM_DIRS` in `assets/tools/pixelforge.py`) and
## the `hframes` on `$AimArm` in player.tscn - all three have to agree or the arm
## points somewhere the beam does not.
##
## 32 gives 11.25-degree steps. That matters most to Disintegrate: at the 190px
## beam range an 8-way step skipped ~145px of arc between adjacent angles, so
## targets simply sat in the gaps. It buys Create less than it looks, because a
## landed block snaps to the 16px grid either way - what the finer aim changes
## there is the trajectory, not the resting place.
const DIR_COUNT := 32

## Arm geometry - the two numbers to change when the arm art is redrawn.
## SHOULDER: where the arm pivot sits, from the feet origin, facing right.
## Frame-space pixel = SHOULDER + (16, 32), i.e. (18, 17) today; keep
## PLAYER_SHOULDER in pixelforge.py and ASSET_SPEC 2.1 in step.
## HAND_REACH: pivot-to-palm distance in the aim-arm art (PLAYER_AIM reach in
## pixelforge). Beam and Create throws start at the palm.
const SHOULDER := Vector2(2, -15)
const HAND_REACH := 7.0
## Facing left the body is flipped inside the same 32px rect, so frame pixel x
## lands on pixel 31 - x: the anchor is (31 - 18) - 16 = -3, not -SHOULDER.x.
## (Plain negation would put the arm 1px too far forward.)
const SHOULDER_LEFT_X := -SHOULDER.x - 1.0
## How far back along the aim the beam's cast starts, so a body standing inside
## the player is still swept. Covers the 13px to the hand plus the player's own
## half-width; the cast is lengthened to match, so forward reach is unchanged.
const CONTACT_REACH := 18.0

## "tex" draws both arms; "aim_tex" is the same animation with the front arm
## left out, used while the AimArm overlay is shown. Cast only ever plays while
## aiming, so its single sheet is one-armed. Hurt and block are always two-armed.
const BODY_ANIMS := {
	"idle": {"tex": preload("res://assets/sprites/player/player_idle.png"),
			"aim_tex": preload("res://assets/sprites/player/player_idle_aim.png"), "frames": 4, "fps": 6.0},
	"run":  {"tex": preload("res://assets/sprites/player/player_run.png"),
			"aim_tex": preload("res://assets/sprites/player/player_run_aim.png"), "frames": 4, "fps": 10.0},
	"jump": {"tex": preload("res://assets/sprites/player/player_jump.png"),
			"aim_tex": preload("res://assets/sprites/player/player_jump_aim.png"), "frames": 1, "fps": 1.0},
	"hurt": {"tex": preload("res://assets/sprites/player/player_hurt.png"), "frames": 1, "fps": 1.0},
	"cast": {"tex": preload("res://assets/sprites/player/player_cast.png"), "frames": 3, "fps": 12.0},
	"block": {"tex": preload("res://assets/sprites/player/player_block.png"), "frames": 2, "fps": 4.0},
}

const ARM_CREATE := preload("res://assets/sprites/player/player_arm_create.png")
const ARM_DISINTEGRATE := preload("res://assets/sprites/player/player_arm_disintegrate.png")
const CreatedBlockScene := preload("res://scenes/created_block.tscn")
const ParryScene := preload("res://scenes/fx_burst.tscn")

@export_group("Movement")
@export var speed := 110.0
@export var jump_velocity := -265.0
@export var gravity := 900.0
## How fast a pushed crate moves, as a fraction of walking speed. Pushing is
## meant to feel like effort, and a crate that matched the player's pace would
## read as carried rather than shoved.
@export var push_speed_mult := 0.6
## Terminal velocity (BUG-06). Without it a player held off the floor - wedged,
## or standing on something the physics cannot resolve - gained speed every
## frame without limit and could tunnel through thin geometry when freed. 480 is
## 8px a frame at 60Hz, half a tile, and far above anything a jump reaches.
@export var max_fall_speed := 480.0

@export_group("Create (left hand)")
@export var throw_speed := 285.0
## Transmute energy is the Create limiter (the design doc left this open between
## cooldown, resource cost and object cap; the resource is the one that was
## chosen). Blocks stay permanent and uncapped by design - what is limited is how
## fast you can make them. The pool affords a burst of four, then paces you.
@export var max_energy := 100.0
## Per second. Dropped from 22 so the pace after the opening burst is a real
## constraint rather than a formality: at 22 a block cost 1.1s of waiting, which
## is short enough to ignore, and a puzzle built around a build budget needs the
## budget to bite. At 14 it is ~1.8s a block, and a parry (`parry_energy_reward`)
## is now worth more than a second of standing still.
@export var energy_regen := 14.0
@export var create_cost := 25.0
## Not a design limit: a ceiling so a very long session can't accumulate
## unbounded rigid bodies. Set far above what the energy curve allows in practice.
## Oldest block disintegrates if it is ever reached.
@export var max_created_blocks := 24

@export_group("Level rules")
## How many Creates this level allows, or -1 for no limit (D3). Set by the
## level from its header; the HUD shows what is left as pips.
@export var create_budget := -1
## Energy at spawn, or negative for a full pool.
@export var start_energy := -1.0
## Ability switches, for levels built around losing a hand.
@export var create_enabled := true
@export var beam_enabled := true

@export_group("Survival")
@export var max_health := 100.0
## Brief mercy window after taking a hit, so a chasing enemy can't drain you in
## a single overlap.
@export var hurt_invuln := 0.6
## Falling past this Y kills the player. The level sets it from its own bounds.
@export var fall_kill_y := 400.0

## Verdicts from `guard_against()`, for anything that wants to know how a hit
## landed. Plain ints rather than an enum so a caller does not need the type.
const GUARD_NONE := 0
const GUARD_BLOCK := 1
const GUARD_PARRY := 2

@export_group("Block (guard)")
## Damage multiplier while the guard is up but the timing was missed. Not zero:
## holding block must be worse than timing it, or the perfect window is décor.
@export var block_damage_mult := 0.3
## How long after the guard goes up a hit counts as a perfect block. Measured
## from the press, so it rewards reading the attack rather than holding through
## it - hold the button and the window has already passed when the hit lands.
@export var perfect_block_window := 0.22
## Movement is slowed, not stopped, while guarding. Stopping it makes blocking a
## commitment the player cannot back out of, which reads as a bug the first time
## a melee enemy walks into them.
@export var block_move_mult := 0.4
## A parry pays energy back. This is the counterweight to the slow regen: the
## pool paces your building, and reading an attack is how you buy time back.
@export var parry_energy_reward := 15.0
## A parried shot is handed to the other side with these applied.
@export var parry_damage_mult := 1.5
@export var parry_speed_mult := 1.35

@export_group("Disintegrate (right hand)")
@export var beam_range := 190.0
@export var beam_dps := 70.0

@onready var body: Sprite2D = $Body
@onready var arm: Sprite2D = $AimArm
@onready var beam: Line2D = $Beam
@onready var beam_cast: ShapeCast2D = $BeamCast
@onready var collision: CollisionShape2D = $Collision
@onready var muzzle: Sprite2D = $BeamMuzzle
@onready var impact: Sprite2D = $BeamImpact
@onready var circle: Sprite2D = $TransmuteCircle

var facing := 1
var aim_dir := Vector2.RIGHT
var _anim := ""
var _anim_time := 0.0
var _cast_hold := 0.0
var _circle_time := -1.0
var _blocks: Array[Node2D] = []
var _dead := false
var health := 0.0
var energy := 0.0
## Counts down after a Create that couldn't be paid for, so the HUD can say no.
var _deny_flash := 0.0
var _invuln := 0.0
var _hurt_hold := 0.0
## A hand is in use: AimArm shown, body on its one-armed sheet. Set in _update_aim.
var _aiming := false
## Seconds since the guard went up, or -1 when it is down. The elapsed time is
## what decides a parry, so it has to be a clock rather than a flag.
var _guard_elapsed := -1.0
var _parry_flash := 0.0
## Creates made this attempt. Par is measured against this.
var creates_used := 0


signal died
signal health_changed(current: float, maximum: float)
signal energy_changed(current: float, maximum: float)
## Emitted on a perfect block, so the HUD and anything else can react without
## reaching into the guard clock.
signal parried
## Emitted whenever a Create is spent, for the HUD's budget pips.
signal creates_changed(used: int, budget: int)


func _ready() -> void:
	add_to_group("player")
	# Health belongs to the run, not to the level: whatever survived the last
	# exit carries in. A negative value means a fresh start - a new run, a retry
	# after dying, the sandbox, or a level picked from the menu - and that starts
	# full. Energy is not carried: it refills on its own in seconds, so holding
	# it over would only mean standing still at the start of a level.
	health = max_health
	var carried := GameFlow.take_carried_health()
	if carried > 0.0:
		health = minf(carried, max_health)
	energy = max_energy if start_energy < 0.0 else minf(start_energy, max_energy)
	health_changed.emit(health, max_health)
	energy_changed.emit(energy, max_energy)
	_set_anim("idle")
	beam.visible = false
	muzzle.visible = false
	impact.visible = false
	circle.visible = false


func _physics_process(delta: float) -> void:
	_cast_hold = maxf(0.0, _cast_hold - delta)
	_invuln = maxf(0.0, _invuln - delta)
	_hurt_hold = maxf(0.0, _hurt_hold - delta)
	_deny_flash = maxf(0.0, _deny_flash - delta)
	_parry_flash = maxf(0.0, _parry_flash - delta)
	_update_guard(delta)
	_regen_energy(delta)

	_move(delta)
	if global_position.y > fall_kill_y:
		die("fall")
		return
	_update_aim()

	# Both hands are busy holding the guard. That is the cost of blocking, and it
	# is what stops "hold block and beam" being strictly better than either.
	if is_blocking():
		_do_disintegrate(-1.0)
	else:
		if Input.is_action_just_pressed("create"):
			if can_create():
				_do_create()
			else:
				_refuse_create(_create_refusal())
		_do_disintegrate(delta if beam_firing() else -1.0)

	_update_anim(delta)


# --------------------------------------------------------------- movement ---

func _move(delta: float) -> void:
	var dir := Input.get_axis("move_left", "move_right")
	velocity.x = dir * speed * (block_move_mult if is_blocking() else 1.0)
	if not is_on_floor():
		velocity.y = minf(velocity.y + gravity * delta, max_fall_speed)
	# The feet are looked at now, not last frame: a re-landing on a rim used to
	# leave `_on_rim` a frame stale (tester recheck round 2, rim2_late2).
	elif Input.is_action_just_pressed("jump") and not _on_rim and is_nan(_scan_feet()):
		velocity.y = _launch_velocity()
	move_and_slide()
	_slide_off_rim()
	_push_crates(dir, delta)


## Standing on nothing but the 2px rim of a balance pan: slid off it, and no
## jump from it. A rim is a wall that keeps blocks in a tray, not a step, but
## it stood 10px proud of the tray floor, and with the last pixel or two a body
## rides up a corner it was the free height that let one block fewer than par
## reach a ledge (tester: levels 21 and 24). Hopping onto a rim to jump from
## it was also the fatal way to try level 50's pan-to-pan jump.
var _on_rim := false
## Set by `_scan_feet()`: the pans under the feet this frame.
var _pans_under: Array[Node] = []


## The take-off speed of a jump. From a pan that is still sinking under the
## player it is the jump they would make from where the pan comes to rest:
## jumping into the raised far pan and straight out again left from nearly the
## raised height and reached a corridor one block under par (tester recheck
## round 2, the pan bounce in L24 and L25). The jump still happens - leaving a
## pan that sinks under you is a normal move - it just gains nothing from the
## height the pan is about to give up.
func _launch_velocity() -> float:
	var drop := 0.0
	for pan in _pans_under:
		if is_instance_valid(pan) and pan.get_parent().has_method("sink_remaining"):
			drop = maxf(drop, pan.get_parent().sink_remaining(pan))
	if drop <= 0.0:
		return jump_velocity
	return -sqrt(maxf(0.0, jump_velocity * jump_velocity - 2.0 * gravity * drop))


func _slide_off_rim() -> void:
	_on_rim = false
	if velocity.y < 0.0:
		_pans_under.clear()
		return
	var tray_x := _scan_feet()
	if is_nan(tray_x):
		return
	_on_rim = true
	# Into the tray, and faster than walking can push back (110 px/s is about
	# 1.8 px a frame), so holding a direction against a wall cannot keep you up.
	var side := signf(tray_x - global_position.x)
	global_position.x += (side if side != 0.0 else -float(facing)) * 3.0


## What is under the feet, asked of the physics space directly. Slide
## collisions only report the floor on the frame of landing: a player held
## against a wall on a rim kept only the wall contact from the next frame,
## stood there, and jumped from it (tester recheck, rc_rim.gd). Fills
## `_pans_under`, and returns the x of the tray to slide into when the feet are
## on nothing but pan rims, NAN otherwise.
func _scan_feet() -> float:
	_pans_under.clear()
	# Two looks under the feet. Pans with a band a little wider than the body
	# (10 px): standing on a rim's corner, the rim can sit just outside a
	# narrower one (tester recheck round 2, rim2_late2). Everything else with
	# a narrower band, so a wall the player is pressed against does not count
	# as ground under them.
	var wide := _feet_hits(10.6)
	var tray_x := NAN
	for h in wide:
		var col := h.collider as CollisionObject2D
		if col == null or not col.is_in_group(BalanceScale.PAN_GROUP):
			continue
		if not _pans_under.has(col):
			_pans_under.append(col)
		var shape_node := col.shape_owner_get_owner(col.shape_find_owner(h.shape)) as Node2D
		if shape_node == null or not String(shape_node.name).begins_with("Rim"):
			return NAN  # the tray floor: standing in the pan
		var tray := col.get_node_or_null("Floor") as Node2D
		tray_x = tray.global_position.x if tray else col.global_position.x
	if is_nan(tray_x):
		return NAN
	for h in _feet_hits(9.0):
		var col := h.collider as Node
		if col == null or not col.is_in_group(BalanceScale.PAN_GROUP):
			return NAN  # real ground under the feet as well
	return tray_x


func _feet_hits(width: float) -> Array[Dictionary]:
	var q := PhysicsShapeQueryParameters2D.new()
	var feet := RectangleShape2D.new()
	feet.size = Vector2(width, 3.0)
	q.shape = feet
	q.transform = Transform2D(0.0, global_position + Vector2(0.0, 1.5))
	q.collision_mask = collision_mask
	q.exclude = [get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(q, 16)


## Shove any crate walked into from the side.
##
## A CharacterBody2D does not push rigid bodies - to the physics server the
## player is kinematic, so walking into a crate just stops. The crate is given
## the push speed directly rather than an impulse per frame, so a push is the
## same however long it is held and does not wind up into a launch. Only side
## contacts count: standing on a crate must not drive it along.
##
## A crate sitting square on a pressed plate is seated: it only moves after a
## push held for `SEAT_PUSH_TIME`. Walking on after dropping a crate onto its
## plate used to shove it straight off and shut the gate (tester MIN-1, levels
## 36 and 41); a deliberate push still moves it.
const SEAT_PUSH_TIME := 0.6
var _seat_push := 0.0


func _push_crates(dir: float, delta := 0.0) -> void:
	if is_zero_approx(dir):
		_seat_push = 0.0
		return
	var seated := false
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var crate := hit.get_collider() as RigidBody2D
		if crate == null or not crate.is_in_group("crate"):
			continue
		if absf(hit.get_normal().x) < 0.7 or signf(-hit.get_normal().x) != signf(dir):
			continue
		if _seated_on_plate(crate):
			seated = true
			if _seat_push < SEAT_PUSH_TIME:
				continue
		var want := dir * speed * push_speed_mult
		if absf(crate.linear_velocity.x) < absf(want):
			crate.apply_central_impulse(Vector2((want - crate.linear_velocity.x) * crate.mass, 0))
		if crate.has_method("pushed"):
			crate.pushed(dir)
	if seated:
		_seat_push += delta
	else:
		_seat_push = 0.0


func _seated_on_plate(crate: Node2D) -> bool:
	for plate in get_tree().get_nodes_in_group("plate"):
		if plate.is_pressed() and absf(crate.global_position.x - plate.global_position.x) < 3.0 				and absf(crate.global_position.y - plate.global_position.y) < 12.0:
			return true
	return false


# ------------------------------------------------------------ 32-way aim ---

## Snap an arbitrary vector to one of DIR_COUNT directions, and return the frame
## for it. Negated angle because the sheet runs counter-clockwise while Godot's
## Y is down.
static func aim_frame(v: Vector2) -> int:
	return wrapi(int(round(-v.angle() / (TAU / float(DIR_COUNT)))), 0, DIR_COUNT)


## The unit vector a frame index points along - the inverse of aim_frame(). Built
## by rotation rather than from a table, so DIR_COUNT is the only thing to change.
static func frame_dir(frame: int) -> Vector2:
	return Vector2.RIGHT.rotated(-float(frame) * TAU / float(DIR_COUNT))


func _update_aim() -> void:
	# Aim follows the mouse, snapped to the DIR_COUNT directions the art supports.
	# Measured from the shoulder, not the body origin, so the arm points where the
	# cursor actually is rather than being biased by the sprite's foot pivot.
	var v := _pad_aim_vector() if _aim_from_pad else get_local_mouse_position() - arm.position
	if v == Vector2.ZERO:
		v = Vector2(facing, 0)
	if not is_zero_approx(v.x):
		facing = 1 if v.x > 0.0 else -1

	var frame := aim_frame(v)
	aim_dir = frame_dir(frame)

	body.flip_h = facing < 0
	arm.position = Vector2(SHOULDER.x if facing > 0 else SHOULDER_LEFT_X, SHOULDER.y)

	# At rest the body sheets draw both arms and this overlay is hidden. While a
	# hand is in use the overlay is the front arm and the body switches to its
	# one-armed "aim" sheet (see _update_anim). Hurt and block always use the
	# two-armed body; holding Disintegrate in the guard is still cancelled in
	# _physics_process, so only the arm is affected here.
	_aiming = false
	if _hurt_hold > 0.0 or is_blocking():
		pass
	elif beam_enabled and Input.is_action_pressed("disintegrate"):
		arm.texture = ARM_DISINTEGRATE
		_aiming = true
	elif _cast_hold > 0.0:
		arm.texture = ARM_CREATE
		_aiming = true
	arm.visible = _aiming
	arm.frame = frame


## Aim on a gamepad: the right stick, snapped like the mouse. The last direction
## is kept when the stick is let go, so a throw can be lined up and then fired;
## with the stick idle and the pad's direction pointing back the other way,
## walking mirrors it so the player faces where they go. Moving the mouse hands
## aim back to it (MAJ-3).
var _aim_from_pad := false
var _pad_aim := Vector2.ZERO


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		# A touch screen also sends mouse motion, made up from the finger. That
		# finger is on a touch control, not pointing at where to aim.
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		_aim_from_pad = false
	elif event is InputEventJoypadMotion or event is InputEventJoypadButton:
		if event is InputEventJoypadMotion and absf(event.axis_value) < 0.35:
			return
		if not _aim_from_pad:
			_aim_from_pad = true
			_pad_aim = Vector2(facing, 0)


## The touch aim pad (TouchControls) aims through the same `aim_*` actions as
## the right stick, so it hands aim to the stick path like a pad does.
func use_stick_aim() -> void:
	if not _aim_from_pad:
		_aim_from_pad = true
		_pad_aim = Vector2(facing, 0)


func _pad_aim_vector() -> Vector2:
	var stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	if stick.length() > 0.0:
		_pad_aim = stick
	else:
		var dir := Input.get_axis("move_left", "move_right")
		if not is_zero_approx(dir) and signf(dir) != signf(_pad_aim.x) 				and not is_zero_approx(_pad_aim.x):
			_pad_aim.x = -_pad_aim.x
	return _pad_aim


func hand_position() -> Vector2:
	return arm.position + aim_dir * HAND_REACH


# ------------------------------------------------------- left hand: create ---

func can_create() -> bool:
	return create_enabled and energy >= create_cost and budget_left() != 0


## Creates left in this level's budget, or -1 when there is no budget.
func budget_left() -> int:
	return -1 if create_budget < 0 else maxi(0, create_budget - creates_used)


## Whether the beam is actually out this frame: held, allowed, and not
## cancelled by the guard. The HUD lights its icon off this (BUG-08).
func beam_firing() -> bool:
	return beam_enabled and not _dead and not is_blocking() 		and Input.is_action_pressed("disintegrate")


## Whether the run is already over for this player. The exit asks, so that dying
## on the threshold cannot also advance the level.
func is_dead() -> bool:
	return _dead


## True for a moment after a Create the pool couldn't pay for. The HUD flashes
## the gauge on this, so an ignored click reads as "no energy" rather than as a
## dropped input.
func create_denied() -> bool:
	return _deny_flash > 0.0


## Why Create is refused right now, in the words the player sees.
func _create_refusal() -> String:
	if not create_enabled:
		return "no create here"
	if budget_left() == 0:
		return "no blocks left"
	return "no energy"


## A refused Create says why (tester MIN-3): the HUD flashes, and the reason
## floats up from the hand. Once per press, and not more often than the flash.
func _refuse_create(why: String) -> void:
	var fresh := _deny_flash <= 0.0
	_deny_flash = 0.25
	last_refusal = why
	if fresh:
		DamageNumber.spawn_text(self, global_position + Vector2(0, -30), why)


## The last reason Create was refused, for the dev suites.
var last_refusal := ""


func _regen_energy(delta: float) -> void:
	if _dead or energy >= max_energy:
		return
	energy = minf(max_energy, energy + energy_regen * delta)
	energy_changed.emit(energy, max_energy)


func _do_create() -> void:
	var block := CreatedBlockScene.instantiate() as Node2D
	var at: Variant = _create_point(block)
	if at == null:
		# No room for a block between the player and the wall: refused, and
		# the energy is not spent on nothing.
		block.free()
		_refuse_create("no room")
		return
	energy -= create_cost
	energy_changed.emit(energy, max_energy)
	creates_used += 1
	creates_changed.emit(creates_used, create_budget)
	_cast_hold = 0.25
	_circle_time = 0.0
	circle.visible = true
	circle.frame = 0
	circle.position = hand_position()

	block.thrower = self  # set before add_child so _ready() sees it
	block.global_position = at
	get_parent().add_child(block)
	block.linear_velocity = aim_dir * throw_speed
	block.tree_exited.connect(func(): _blocks.erase(block))

	_blocks.append(block)
	_evict_over_cap()


## Where a new block appears: just in front of the hand, unless something solid
## is between the player and there. `null` when there is no room for one.
##
## The hand is in front of the body and the block is in front of the hand, so a
## player pressed against a wall used to make the block inside it - and the
## physics server pushed it out whichever side was nearer, which for a one-tile
## wall is the far one. Create reached through walls, and through the level's
## outer wall into the void. So the path from the body to the spawn point is
## checked, and if it is blocked the block is made against the face it hit, on
## the player's side: where a throw that hit that wall at once would land.
##
## Point-blank, that spot is the player's own cell, and a block landing there
## shoved the player *into the wall*. So it slides along the face, the way the
## aim was going, until it clears the player's body - aiming up at a wall you
## are touching makes a block above your head. Aimed square into the wall there
## is nowhere to slide, and the cast is refused.
func _create_point(block: RigidBody2D) -> Variant:
	var body_centre := to_global(collision.position)
	var to := global_position + hand_position() + aim_dir * 10.0
	var space := get_world_2d().direct_space_state
	var ray := PhysicsRayQueryParameters2D.create(
		body_centre, to, block.collision_mask, [get_rid()])
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		return to
	var normal: Vector2 = hit.normal
	var at: Vector2 = hit.position + normal * 8.0

	var half_body: Vector2 = (collision.shape as RectangleShape2D).size / 2.0
	var tangent := aim_dir - normal * aim_dir.dot(normal)
	if tangent.length() < 0.1:
		return null if _overlaps_body(at, half_body) else at
	# In whole cells, snapped the way `_land()` will snap it: a block slid just
	# clear of the body still landed on the nearest cell, which was the one
	# overlapping the player's head.
	tangent = tangent.normalized()
	var slid := (at - Vector2(8, 8)).snapped(Vector2(16, 16)) + Vector2(8, 8)
	for i in 3:
		if not _overlaps_body(slid, half_body):
			break
		slid += tangent * 16.0
	if _overlaps_body(slid, half_body):
		return null

	# The slide has to stay in open air: not through the ceiling, not into
	# another block.
	ray = PhysicsRayQueryParameters2D.create(at, slid, block.collision_mask, [get_rid()])
	if not space.intersect_ray(ray).is_empty():
		return null
	var probe := RectangleShape2D.new()
	probe.size = Vector2(14, 14)
	var room := PhysicsShapeQueryParameters2D.new()
	room.shape = probe
	room.transform = Transform2D(0.0, slid)
	room.collision_mask = block.collision_mask
	room.exclude = [get_rid()]
	if not space.intersect_shape(room, 1).is_empty():
		return null
	return slid


## Would a block centred here overlap the player's own body?
func _overlaps_body(at: Vector2, half_body: Vector2) -> bool:
	var d := (at - to_global(collision.position)).abs()
	return d.x < 8.0 + half_body.x - 0.5 and d.y < 8.0 + half_body.y - 0.5


## Drop the oldest blocks once the cap is exceeded - but never the one holding
## the player up. Evicting blindly deleted the floor from under them, and over a
## pit that was simply fatal: the cap is reachable in ordinary play, because the
## energy pool is a rate limit rather than a total and twenty-four blocks is
## about twenty-three seconds of bridge-building. The oldest block the player is
## not standing on goes instead, so the cap stays a ceiling on how many bodies
## exist rather than a trapdoor.
func _evict_over_cap() -> void:
	while _blocks.size() > max_created_blocks:
		var victim := -1
		for i in _blocks.size():
			var b: Node2D = _blocks[i]
			if not is_instance_valid(b):
				victim = i
				break
			if not _is_standing_on(b):
				victim = i
				break
		# Everything left is underfoot, which takes a 24-block tower one tile
		# wide. Leave it: going one over the cap is better than dropping them.
		if victim < 0:
			return
		var oldest: Node2D = _blocks[victim]
		_blocks.remove_at(victim)
		if is_instance_valid(oldest):
			oldest.disintegrate(9999.0)


## Is this block the ground under the player? Generous on purpose - a block
## being half-stood-on still counts, since the cost of guessing wrong is a death.
func _is_standing_on(block: Node2D) -> bool:
	if not is_on_floor():
		return false
	var to_block := block.global_position - global_position
	return absf(to_block.x) <= 14.0 and to_block.y > 0.0 and to_block.y <= 20.0


# ------------------------------------------- right hand: disintegrate beam ---

func _do_disintegrate(delta: float) -> void:
	var firing := delta >= 0.0
	beam.visible = firing
	muzzle.visible = firing
	if not firing:
		impact.visible = false
		return

	var muzzle_point := hand_position()

	# Start the cast behind the hand, not at it. A body in contact with the
	# player - an enemy pressed against them, a block they have been shoved
	# into - can sit level with or *behind* a cast that begins 10px in front of
	# them, and the sweep went straight past it: an enemy that closed to
	# contact became unhittable at exactly the moment it was most dangerous.
	# (Enemies used to walk right through the player; they collide now, but
	# contact still puts them inside the first 10px.) Reaching CONTACT_REACH
	# back covers the player's own body; the forward reach is unchanged, since
	# the cast is made that much longer to compensate.
	var origin := muzzle_point - aim_dir * CONTACT_REACH
	beam_cast.position = origin
	beam_cast.target_position = aim_dir * (beam_range + CONTACT_REACH)
	beam_cast.force_shapecast_update()

	# The beam sprite is 8px thick, so its hitbox is a 4px-radius shape rather than
	# a zero-width ray - otherwise the beam visibly crosses a block and misses it.
	# ShapeCast2D returns every overlap, so pick the nearest one by hand.
	var endpoint := muzzle_point + aim_dir * beam_range
	var target: Object = null
	var best := INF
	# Plain terrain stops the beam where its centre line meets it, not where
	# the 4px edge first grazes it. Aimed down past the floor's edge at a crack
	# in the next tile, the edge caught the corner of the tile underfoot and
	# the beam never reached the crack (tester MIN-2, level 12). Things the
	# beam can unmake keep the full width.
	var ray := PhysicsRayQueryParameters2D.create(to_global(muzzle_point),
		to_global(muzzle_point + aim_dir * beam_range), beam_cast.collision_mask, [get_rid()])
	ray.collide_with_areas = true
	# A hand pushed into a wall starts the ray inside it: that wall still stops
	# the beam at the hand.
	ray.hit_from_inside = true
	var wall := get_world_2d().direct_space_state.intersect_ray(ray)
	if not wall.is_empty() and not (wall.collider and wall.collider.has_method("disintegrate")):
		var wall_point := to_local(wall.position)
		best = origin.distance_squared_to(wall_point)
		endpoint = wall_point
	for i in beam_cast.get_collision_count():
		var point := to_local(beam_cast.get_collision_point(i))
		var collider := beam_cast.get_collider(i)
		# Terrain comes from the ray above. That also keeps the backward
		# stretch (there for bodies in contact) from ever picking a wall behind
		# the player over the enemy in front of them.
		if not (collider and collider.has_method("disintegrate")):
			continue
		var d := origin.distance_squared_to(point)
		if d < best:
			best = d
			endpoint = point
			target = collider

	if target and target.has_method("disintegrate"):
		target.disintegrate(beam_dps * delta)

	# A target in contact resolves behind the hand. The beam is still drawn
	# forward from the muzzle rather than doubling back over the player.
	var draw_end := endpoint
	if (draw_end - muzzle_point).dot(aim_dir) < 0.0:
		draw_end = muzzle_point
	beam.points = PackedVector2Array([muzzle_point, draw_end])
	muzzle.position = muzzle_point
	impact.visible = target != null
	impact.position = draw_end
	impact.frame = int(Time.get_ticks_msec() / 60.0) % 4


# ------------------------------------------------------------------ guard ---

func _update_guard(delta: float) -> void:
	if _dead or not Input.is_action_pressed("block"):
		_guard_elapsed = -1.0
		return
	# 0.0 on the frame the guard goes up, so the parry window is open from the
	# first frame rather than from the frame after.
	_guard_elapsed = 0.0 if _guard_elapsed < 0.0 else _guard_elapsed + delta


func is_blocking() -> bool:
	return _guard_elapsed >= 0.0


## Inside the perfect-block window. Note this is a function of *when the guard
## went up*, not of when the hit arrives: a held guard stops parrying.
func is_parrying() -> bool:
	return _guard_elapsed >= 0.0 and _guard_elapsed <= perfect_block_window


func guard_state() -> int:
	if is_parrying():
		return GUARD_PARRY
	return GUARD_BLOCK if is_blocking() else GUARD_NONE


## How an incoming hit landed, applying whatever damage survives the guard.
## Returns one of GUARD_NONE / GUARD_BLOCK / GUARD_PARRY. A projectile asks this
## before dealing damage, so that it can reflect itself on a parry; melee does
## not need to ask, because take_damage() consults the same guard.
func guard_against(amount: float, allow_parry := true) -> int:
	var verdict := guard_state()
	if not allow_parry and verdict == GUARD_PARRY:
		# A heavy shot: the guard is up, so it only softens the hit.
		if _invuln <= 0.0 and not _dead:
			_hurt(amount * block_damage_mult)
		return GUARD_BLOCK
	match verdict:
		GUARD_PARRY:
			_on_parried()
		GUARD_BLOCK:
			take_damage(amount)
	return verdict


func _on_parried() -> void:
	_parry_flash = 0.25
	# A parry is its own mercy window, so a burst cannot punish the recovery.
	_invuln = maxf(_invuln, hurt_invuln)
	if energy < max_energy:
		energy = minf(max_energy, energy + parry_energy_reward)
		energy_changed.emit(energy, max_energy)
	var fx := ParryScene.instantiate()
	get_parent().add_child(fx)
	fx.global_position = global_position + Vector2(0, -16)
	parried.emit()


# ------------------------------------------------------------------ death ---

## Top up from a pickup. Returns how much was actually restored, so a potion can
## decline to be consumed at full health rather than evaporating for nothing.
func heal(amount: float) -> float:
	if _dead or amount <= 0.0:
		return 0.0
	var before := health
	health = minf(max_health, health + amount)
	var given := health - before
	if given > 0.0:
		health_changed.emit(health, max_health)
		DamageNumber.spawn(self, global_position + Vector2(0, -34), given,
			Color(0.42, 0.78, 0.45))
	return given


func take_damage(amount: float) -> void:
	if _invuln > 0.0 or _dead:
		return
	# A parry eats the hit whole; a late guard only softens it. Melee arrives
	# here directly, so the guard has to be consulted here rather than only in
	# guard_against() - otherwise blocking would work on shots and not on fists.
	match guard_state():
		GUARD_PARRY:
			_on_parried()
			return
		GUARD_BLOCK:
			amount *= block_damage_mult
	_hurt(amount)


func _hurt(amount: float) -> void:
	_invuln = hurt_invuln
	_hurt_hold = 0.25
	health -= amount
	health_changed.emit(health, max_health)
	DamageNumber.spawn(self, global_position + Vector2(0, -34), amount,
		Color(0.851, 0.31, 0.239))
	if health <= 0.0:
		die("damage")


## Ends the run. There is no free respawn: dying hands off to the death screen,
## which returns to the menu.
func die(cause := "fall") -> void:
	if _dead:
		return
	_dead = true
	died.emit()
	# Stop simulating immediately so a body already inside a hazard cannot die
	# twice before the scene swaps.
	set_physics_process(false)
	velocity = Vector2.ZERO
	beam.visible = false
	muzzle.visible = false
	impact.visible = false
	GameFlow.player_died(cause)


# -------------------------------------------------------------- animation ---

func _set_anim(name: String) -> void:
	if _anim == name:
		return
	_anim = name
	_anim_time = 0.0
	var a: Dictionary = BODY_ANIMS[name]
	body.texture = _body_texture(a)
	body.hframes = a["frames"]
	body.frame = 0


## Two-armed sheet at rest, one-armed "aim" sheet while the AimArm is shown.
## Same size and frame count, so swapping it mid-animation keeps the frame.
func _body_texture(a: Dictionary) -> Texture2D:
	return a.get("aim_tex", a["tex"]) if _aiming else a["tex"]


func _update_anim(delta: float) -> void:
	# The guard outranks everything but being hit: it is a held state, and a
	# player who is blocking while airborne is still blocking.
	if _hurt_hold > 0.0:
		_set_anim("hurt")
	elif is_blocking():
		_set_anim("block")
	elif _cast_hold > 0.0:
		_set_anim("cast")
	elif not is_on_floor():
		_set_anim("jump")
	elif absf(velocity.x) > 5.0:
		_set_anim("run")
	else:
		_set_anim("idle")

	# blink while the mercy window is running so the state is visible
	body.modulate.a = 0.45 if _invuln > 0.0 and int(_invuln * 20.0) % 2 == 0 else 1.0
	# A parry is a frame-perfect read, so it needs to be legible after the fact:
	# flash toward the cyan the beam uses, then decay back.
	if _parry_flash > 0.0:
		body.modulate = Color(0.6, 1.5, 1.6, body.modulate.a)
	elif body.modulate.r != 1.0 or body.modulate.g != 1.0:
		var a2 := body.modulate.a
		body.modulate = Color.WHITE.lerp(body.modulate, 0.6)
		body.modulate.a = a2

	# The arm stands in for the body's front arm, so it blinks and flashes with it.
	arm.modulate = body.modulate

	var a: Dictionary = BODY_ANIMS[_anim]
	# Aiming started or stopped mid-animation: swap the sheet, keep the clock,
	# so a run does not hitch back to frame 0.
	var tex := _body_texture(a)
	if body.texture != tex:
		body.texture = tex
	_anim_time += delta
	body.frame = int(_anim_time * float(a["fps"])) % int(a["frames"])

	if _circle_time >= 0.0:
		_circle_time += delta
		var f := int(_circle_time * 18.0)
		if f >= 6:
			circle.visible = false
			_circle_time = -1.0
		else:
			circle.frame = f
