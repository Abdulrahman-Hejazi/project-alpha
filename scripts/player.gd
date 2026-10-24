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
##   body sheets are 24x24 strips, drawn facing right, origin at the feet
##   aim-arm sheets are DIR_COUNT frames of 16x16, counter-clockwise from east
##   the shoulder anchor sits at (4, -13) from the feet origin, mirrored when facing left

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

const SHOULDER := Vector2(4, -13)
const HAND_REACH := 6.0  # matches where the glove is drawn in the aim-arm art
## How far back along the aim the beam's cast starts, so a body standing inside
## the player is still swept. Covers the 10px to the hand plus the player's own
## half-width; the cast is lengthened to match, so forward reach is unchanged.
const CONTACT_REACH := 16.0

const BODY_ANIMS := {
	"idle": {"tex": preload("res://assets/sprites/player/player_idle.png"), "frames": 4, "fps": 6.0},
	"run":  {"tex": preload("res://assets/sprites/player/player_run.png"),  "frames": 4, "fps": 10.0},
	"jump": {"tex": preload("res://assets/sprites/player/player_jump.png"), "frames": 1, "fps": 1.0},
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
@export var perfect_block_window := 0.18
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
## Seconds since the guard went up, or -1 when it is down. The elapsed time is
## what decides a parry, so it has to be a clock rather than a flag.
var _guard_elapsed := -1.0
var _parry_flash := 0.0


signal died
signal health_changed(current: float, maximum: float)
signal energy_changed(current: float, maximum: float)
## Emitted on a perfect block, so the HUD and anything else can react without
## reaching into the guard clock.
signal parried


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
	energy = max_energy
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
			if energy >= create_cost:
				_do_create()
			else:
				_deny_flash = 0.25
		_do_disintegrate(delta if Input.is_action_pressed("disintegrate") else -1.0)

	_update_anim(delta)


# --------------------------------------------------------------- movement ---

func _move(delta: float) -> void:
	var dir := Input.get_axis("move_left", "move_right")
	velocity.x = dir * speed * (block_move_mult if is_blocking() else 1.0)
	if not is_on_floor():
		velocity.y += gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity
	move_and_slide()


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
	var v := get_local_mouse_position() - arm.position
	if v == Vector2.ZERO:
		v = Vector2(facing, 0)
	if not is_zero_approx(v.x):
		facing = 1 if v.x > 0.0 else -1

	var frame := aim_frame(v)
	aim_dir = frame_dir(frame)
	arm.frame = frame

	body.flip_h = facing < 0
	arm.position = Vector2(SHOULDER.x * facing, SHOULDER.y)

	# Only show the overlay arm while a hand is actually in use; otherwise the
	# body sheet's own arm reads better.
	if Input.is_action_pressed("disintegrate"):
		arm.texture = ARM_DISINTEGRATE
		arm.visible = true
	elif _cast_hold > 0.0:
		arm.texture = ARM_CREATE
		arm.visible = true
	else:
		arm.visible = false


func hand_position() -> Vector2:
	return arm.position + aim_dir * HAND_REACH


# ------------------------------------------------------- left hand: create ---

func can_create() -> bool:
	return energy >= create_cost


## Whether the run is already over for this player. The exit asks, so that dying
## on the threshold cannot also advance the level.
func is_dead() -> bool:
	return _dead


## True for a moment after a Create the pool couldn't pay for. The HUD flashes
## the gauge on this, so an ignored click reads as "no energy" rather than as a
## dropped input.
func create_denied() -> bool:
	return _deny_flash > 0.0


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
		return
	energy -= create_cost
	energy_changed.emit(energy, max_energy)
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

	# Start the cast behind the hand, not at it. Nothing stops an enemy standing
	# inside the player - the player's mask excludes the enemy layer, so the two
	# walk through each other - and a body occupying the player's own cell sits
	# *behind* a cast that begins 10px in front of them. The sweep went straight
	# past it, so an enemy that closed to contact became unhittable at exactly
	# the moment it was most dangerous. Reaching CONTACT_REACH back covers the
	# player's own body; the forward reach is unchanged, since the cast is made
	# that much longer to compensate.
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
	for i in beam_cast.get_collision_count():
		var point := to_local(beam_cast.get_collision_point(i))
		var collider := beam_cast.get_collider(i)
		# The backward stretch is there for bodies in contact, not for the world.
		# Without this a player with their back to a wall would pick the wall as
		# the nearest target and never reach the enemy in front of them.
		if (point - muzzle_point).dot(aim_dir) < 0.0 \
				and not (collider and collider.has_method("disintegrate")):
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
func guard_against(amount: float) -> int:
	var verdict := guard_state()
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
	fx.global_position = global_position + Vector2(0, -12)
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
		DamageNumber.spawn(self, global_position + Vector2(0, -26), given,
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
	_invuln = hurt_invuln
	_hurt_hold = 0.25
	health -= amount
	health_changed.emit(health, max_health)
	DamageNumber.spawn(self, global_position + Vector2(0, -26), amount,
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
	body.texture = a["tex"]
	body.hframes = a["frames"]
	body.frame = 0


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

	var a: Dictionary = BODY_ANIMS[_anim]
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
