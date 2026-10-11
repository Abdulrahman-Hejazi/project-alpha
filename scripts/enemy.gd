extends CharacterBody2D
class_name Enemy
## Two behaviours off one rig, per the design doc's enemy roster.
##
##   PASSIVE     - patrols its ledge, turns at walls and drop-offs, ignores you.
##                 Useful as a moving target for the beam.
##   AGGRESSIVE  - patrols until it sees you, then closes and attacks on a cooldown.
##
## Both are blocked by created walls (collision mask includes the block layer),
## which is the whole point of Create as a defensive tool.
##
## Ranged enemies check an actual line of fire before shooting, so they no longer
## fire through walls they are standing behind or through their own allies, and a
## hurt one will duck out of the firing line while its attack recharges.

enum Behavior { PASSIVE, AGGRESSIVE }
## How an aggressive enemy closes the fight. MELEE walks into contact range;
## RANGED holds its distance and shoots.
enum AttackStyle { MELEE, RANGED }

## Physics layers. 1 terrain, 2 player, 4 enemy, 8 landed blocks.
const L_TERRAIN := 1
const L_ENEMY := 4
const L_BLOCK := 8
## What blocks sight: solid geometry only. Allies do not hide the player.
const SIGHT_MASK := L_TERRAIN | L_BLOCK
## What blocks a shot: solid geometry *and* other enemies.
const FIRE_MASK := L_TERRAIN | L_ENEMY | L_BLOCK

const SHEETS := {
	"human_melee": {
		"idle": preload("res://assets/sprites/enemies/human_melee_idle.png"),
		"run": preload("res://assets/sprites/enemies/human_melee_run.png"),
		"hurt": preload("res://assets/sprites/enemies/human_melee_hurt.png"),
		"attack": preload("res://assets/sprites/enemies/human_melee_cast.png"),
	},
	"human_ranged": {
		"idle": preload("res://assets/sprites/enemies/human_ranged_idle.png"),
		"run": preload("res://assets/sprites/enemies/human_ranged_run.png"),
		"hurt": preload("res://assets/sprites/enemies/human_ranged_hurt.png"),
		"attack": preload("res://assets/sprites/enemies/human_ranged_cast.png"),
	},
	"mage_fire": {
		"idle": preload("res://assets/sprites/enemies/mage_fire_idle.png"),
		"run": preload("res://assets/sprites/enemies/mage_fire_run.png"),
		"hurt": preload("res://assets/sprites/enemies/mage_fire_hurt.png"),
		"attack": preload("res://assets/sprites/enemies/mage_fire_cast.png"),
	},
	"mage_water": {
		"idle": preload("res://assets/sprites/enemies/mage_water_idle.png"),
		"run": preload("res://assets/sprites/enemies/mage_water_run.png"),
		"hurt": preload("res://assets/sprites/enemies/mage_water_hurt.png"),
		"attack": preload("res://assets/sprites/enemies/mage_water_cast.png"),
	},
	"mage_earth": {
		"idle": preload("res://assets/sprites/enemies/mage_earth_idle.png"),
		"run": preload("res://assets/sprites/enemies/mage_earth_run.png"),
		"hurt": preload("res://assets/sprites/enemies/mage_earth_hurt.png"),
		"attack": preload("res://assets/sprites/enemies/mage_earth_cast.png"),
	},
	"mage_wind": {
		"idle": preload("res://assets/sprites/enemies/mage_wind_idle.png"),
		"run": preload("res://assets/sprites/enemies/mage_wind_run.png"),
		"hurt": preload("res://assets/sprites/enemies/mage_wind_hurt.png"),
		"attack": preload("res://assets/sprites/enemies/mage_wind_cast.png"),
	},
}
const FRAMES := {"idle": 4, "run": 4, "hurt": 1, "attack": 3}
const FPS := {"idle": 6.0, "run": 10.0, "hurt": 1.0, "attack": 12.0}

const DebrisScene := preload("res://scenes/fx_burst.tscn")
const ProjectileScene := preload("res://scenes/projectile.tscn")
const MUZZLE_SHEET := preload("res://assets/sprites/projectiles/muzzle_flash.png")

const SHOTS := {
	"bullet": preload("res://assets/sprites/projectiles/bullet.png"),
	"orb_fire": preload("res://assets/sprites/projectiles/orb_fire.png"),
	"orb_water": preload("res://assets/sprites/projectiles/orb_water.png"),
	"orb_earth": preload("res://assets/sprites/projectiles/orb_earth.png"),
	"orb_wind": preload("res://assets/sprites/projectiles/orb_wind.png"),
}
const SHOT_FRAMES := {"bullet": 2, "orb_fire": 4, "orb_water": 4, "orb_earth": 4, "orb_wind": 4}

## Firing pattern per shot type. The four elemental mages used to be palette
## swaps firing the identical single orb; the doc asked for a pattern each, so
## the element now changes what the fight feels like, not just its hue.
##
##   count    projectiles per volley
##   stagger  seconds between them (0 = all leave at once)
##   spread   radians between adjacent shots in the volley
##   gravity  px/s^2 applied to the shot; non-zero makes it arc, and the muzzle
##            direction is solved ballistically so it still lands on the player
const PATTERNS := {
	# gunner: one flat, fast round
	"bullet":    {"count": 1, "stagger": 0.0,  "spread": 0.0,  "gravity": 0.0},
	# fire: a three-round burst down one line - punishes standing still
	"orb_fire":  {"count": 3, "stagger": 0.11, "spread": 0.0,  "gravity": 0.0},
	# water: a fan released at once - punishes hiding behind a single narrow block
	"orb_water": {"count": 3, "stagger": 0.0,  "spread": 0.20, "gravity": 0.0},
	# earth: one heavy boulder, lobbed - arcs over cover, so a wall is not enough
	"orb_earth": {"count": 1, "stagger": 0.0,  "spread": 0.0,  "gravity": 220.0},
	# wind: paired fast darts, slightly split - hard to disintegrate out of the air
	"orb_wind":  {"count": 2, "stagger": 0.07, "spread": 0.13, "gravity": 0.0},
}

## Beam damage arrives every physics frame, so numbers are batched over this
## window rather than spraying one per tick.
const DAMAGE_FLUSH := 0.22
## How long an enemy keeps hunting after losing sight of the player.
const ALERT_MEMORY := 1.8

@export var behavior: Behavior = Behavior.PASSIVE
@export_enum("human_melee", "human_ranged", "mage_fire", "mage_water", "mage_earth",
	"mage_wind") var sprite_set := "human_melee"
@export var max_health := 60.0
@export var patrol_speed := 30.0
@export var chase_speed := 70.0
@export var detect_range := 130.0
@export var attack_style: AttackStyle = AttackStyle.MELEE
@export var attack_range := 22.0
@export_group("Ranged")
@export_enum("bullet", "orb_fire", "orb_water", "orb_earth", "orb_wind") var shot := "bullet"
## The gap a ranged enemy tries to hold. It advances when further than this and
## backs off inside 60% of it, so it stays shootable but keeps pressure on.
@export var preferred_range := 110.0
@export var projectile_speed := 165.0
@export var projectile_damage := 8.0
@export var aim_height := -12.0
@export var attack_damage := 12.0
@export var attack_cooldown := 1.1
@export_group("Cover")
## Whether this enemy retreats out of the firing line while its attack recharges.
## Only consulted for RANGED - a melee enemy has nothing to do at a distance. Turn
## it off for an enemy that should stay a simple stationary target, as level 1's
## does.
@export var takes_cover := true
## It only starts doing that once hurt below this fraction of its health, so an
## untouched enemy still steps up and fights.
@export var cover_health_ratio := 0.7
@export_group("Boss")
## Routes this enemy's health to the HUD's boss bar instead of the small bar over
## its head. The design doc has exactly one of these, in level 5.
@export var is_boss := false
@export var display_name := ""
@export_group("")
@export var gravity := 900.0
## Falling past this Y removes the enemy. Without it a knocked-off or pit-chasing
## enemy falls forever: still alive, still in the enemy group, leaking for the
## whole session. The level overwrites this from its own bounds.
@export var fall_kill_y := 400.0
## Hide the health bar while the enemy is untouched, so a quiet patrol isn't
## cluttered with full bars. Off by default: seeing every enemy's health is more
## useful than a clean screen while the POC is being tuned.
## Default on. It was off when a level held two enemies; level 2 shows three
## full red bars at once and level 5 held five, which reads as a wall of threat
## rather than as information. A bar that only appears once the enemy is hurt is
## the thing worth looking at.
@export var hide_health_when_full := true

signal killed
## Boss health as 0..1, for the HUD bar. Emitted regardless of `is_boss`; only
## a boss has anything listening.
signal health_ratio_changed(ratio: float)

@onready var sprite: Sprite2D = $Sprite
@onready var floor_probe: RayCast2D = $FloorProbe
@onready var health_bar: Node2D = $HealthBar
@onready var bar_fill: Sprite2D = $HealthBar/BarFill

var _health := 0.0
## Latched the moment this enemy dies, by whichever route gets there first.
## `queue_free()` is deferred, so a dead enemy is still in the tree and still
## processing for the rest of the frame - long enough to be killed a second
## time. The level counts `killed` emissions to decide when the exit opens, so
## a second one took two enemies off a one-enemy death and unsealed the door
## with the room still occupied. This makes `killed` fire exactly once.
var _dead := false
var _dir := 1
var _anim := ""
var _anim_time := 0.0
var _attack_cd := 0.0
var _attack_hold := 0.0
var _hurt_flash := 0.0
var _pending_damage := 0.0
var _pending_t := 0.0
var _alert := 0.0


func _ready() -> void:
	_health = max_health
	add_to_group("enemy")
	add_to_group("destructible")
	_set_anim("idle")
	if is_boss:
		# The boss reports to the HUD bar, so the little bar over its head would
		# only be a second copy of the same number.
		health_bar.visible = false
		_bind_boss_bar.call_deferred()
	_update_health_bar()


func _bind_boss_bar() -> void:
	for hud in get_tree().get_nodes_in_group("hud"):
		hud.bind_boss(self)


func _physics_process(delta: float) -> void:
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_attack_hold = maxf(0.0, _attack_hold - delta)
	_tick_damage_numbers(delta)

	if not is_on_floor():
		velocity.y += gravity * delta

	if global_position.y > fall_kill_y:
		_fall_out()
		return

	var player := get_tree().get_first_node_in_group("player") as Node2D
	# A corpse is not a target. `take_damage()` already refuses damage once the
	# player is dead, so this was never a damage bug - but for the frame or two
	# before the death screen swaps in, every enemy in the room kept lunging at
	# a body, which reads as the game not having noticed.
	if player and player.has_method("is_dead") and player.is_dead():
		player = null
	# Sight is now line-of-sight, so ducking behind a created wall breaks it.
	# Alertness outlives the sighting by a beat, otherwise an enemy forgets you
	# the instant you step behind cover and flips straight back to patrolling.
	_alert = maxf(0.0, _alert - delta)
	if behavior == Behavior.AGGRESSIVE and player and _can_see(player):
		_alert = ALERT_MEMORY

	var chasing := false
	if behavior == Behavior.AGGRESSIVE and player and _alert > 0.0:
		chasing = true
		var to_player := player.global_position - global_position
		_dir = 1 if to_player.x > 0.0 else -1
		var gap := absf(to_player.x)
		if attack_style == AttackStyle.RANGED:
			_ranged_step(player, gap)
		# Contact range is a circle, not a column. Measuring only the horizontal
		# gap gave melee an infinitely tall reach: it hit a player standing on a
		# block step through the floor they were on, and a jump never escaped one.
		elif to_player.length() <= attack_range:
			velocity.x = 0.0
			_try_attack(player)
		else:
			_walk(_dir, chase_speed)

	if not chasing:
		_patrol()

	move_and_slide()
	_update_anim(delta)


# ---------------------------------------------------------------- senses ---

## Can this enemy actually see the player, rather than merely be near them?
## Range plus an unobstructed line - solid geometry breaks it, allies do not.
func _can_see(player: Node2D) -> bool:
	var to_player := player.global_position - global_position
	if to_player.length() >= detect_range:
		return false
	return _clear_line(_eye(), player.global_position + Vector2(0, aim_height),
		SIGHT_MASK)


## Is there a clear shot? Same as sight, but other enemies count as obstructions:
## a gunner that fires anyway puts a round into the back of its own squadmate.
func _has_line_of_fire(player: Node2D) -> bool:
	return _clear_line(_muzzle(), player.global_position + Vector2(0, aim_height),
		FIRE_MASK)


func _eye() -> Vector2:
	return global_position + Vector2(0, aim_height)


func _muzzle() -> Vector2:
	return global_position + Vector2(float(_dir) * 10.0, aim_height)


## True when nothing on `mask` sits between the two points. Excludes self, so an
## enemy's own body never counts as its own cover.
func _clear_line(from: Vector2, to: Vector2, mask: int) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, to, mask, [get_rid()])
	query.collide_with_areas = false
	# Without this a ray that starts *inside* a collider reports no hit at all.
	# The muzzle sits 10px in front of the body, so a block created directly
	# ahead swallowed the ray origin and the enemy read a clear shot through the
	# wall it was touching. Self is still excluded by RID, so an enemy never
	# counts as its own cover.
	query.hit_from_inside = true
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


# -------------------------------------------------------------- movement ---

## Is there ground under the next step in `dir`?
func _floor_ahead(dir: int) -> bool:
	floor_probe.position.x = float(dir) * 9.0
	floor_probe.force_raycast_update()
	return floor_probe.is_colliding()


## Walk, but never off a ledge. Chasing used to bypass this check entirely, so an
## aggressive enemy would beeline over the edge of a pit.
func _walk(dir: int, speed: float) -> void:
	if is_on_floor() and not _floor_ahead(dir):
		velocity.x = 0.0
	else:
		velocity.x = float(dir) * speed


func _patrol() -> void:
	# Turn at a wall, or at the edge of the ledge we're standing on.
	if is_on_wall() or (is_on_floor() and not _floor_ahead(_dir)):
		_dir = -_dir
	velocity.x = float(_dir) * patrol_speed


## One frame of ranged behaviour: hold the preferred gap, break the firing line
## while reloading if hurt, and reposition instead of firing into an obstruction.
##
## The cover this produces is opportunistic rather than planned - it backs away
## from the player and takes whatever the terrain gives it. It does not path to a
## chosen piece of cover, which is a bigger job than the POC needs.
func _ranged_step(player: Node2D, gap: float) -> void:
	var can_fire := _has_line_of_fire(player)

	if takes_cover and _attack_cd > 0.0 and _health < max_health * cover_health_ratio:
		# Reloading and hurt: get out of the line rather than stand in it.
		if can_fire:
			_walk(-_dir, chase_speed)
		else:
			velocity.x = 0.0
		return

	if not can_fire:
		# Something is in the way - a wall, or a squadmate. Close the distance to
		# clear the angle instead of firing into it.
		_walk(_dir, chase_speed)
		return

	if gap > preferred_range:
		_walk(_dir, chase_speed)
	elif gap < preferred_range * 0.6:
		_walk(-_dir, chase_speed)
	else:
		velocity.x = 0.0
	_try_shoot(player)


# --------------------------------------------------------------- attacks ---

func _try_attack(player: Node) -> void:
	if _attack_cd > 0.0:
		return
	_attack_cd = attack_cooldown
	_attack_hold = 0.25
	if player.has_method("take_damage"):
		player.take_damage(attack_damage)


func _try_shoot(player: Node2D) -> void:
	if _attack_cd > 0.0:
		return
	_attack_cd = attack_cooldown
	_attack_hold = 0.25

	var pattern: Dictionary = PATTERNS[shot]
	var from := _muzzle()
	var target := player.global_position + Vector2(0, aim_height)
	var grav: float = pattern["gravity"]
	var base := (_ballistic_dir(from, target, projectile_speed, grav) if grav > 0.0
		else (target - from).normalized())

	var count: int = pattern["count"]
	var spread: float = pattern["spread"]
	var stagger: float = pattern["stagger"]
	for i in count:
		# Centre the fan on the aim line: 3 shots go -spread, 0, +spread.
		var offset := (float(i) - float(count - 1) * 0.5) * spread
		var dir := base.rotated(offset)
		if stagger > 0.0 and i > 0:
			# Later rounds of a burst leave after a beat, re-aimed at nothing -
			# they keep the direction chosen when the trigger was pulled, which
			# is what makes a burst dodgeable.
			_fire_later(from, dir, grav, stagger * float(i))
		else:
			_fire(from, dir, grav)

	var flash := DebrisScene.instantiate()
	flash.texture = MUZZLE_SHEET
	flash.hframes = 2
	flash.global_position = from
	get_parent().add_child(flash)


func _fire(from: Vector2, dir: Vector2, grav: float) -> void:
	var shot_node: Area2D = ProjectileScene.instantiate()
	shot_node.configure(SHOTS[shot], SHOT_FRAMES[shot], dir,
		projectile_damage, projectile_speed, grav)
	shot_node.global_position = from
	get_parent().add_child(shot_node)


## Later rounds of a burst. Bound to a method rather than a lambda so the
## connection dies with this enemy: killing a mage mid-burst should stop the
## burst, and the origin is captured on purpose - a burst keeps coming out of
## where it started, which is what makes it dodgeable by moving.
func _fire_later(from: Vector2, dir: Vector2, grav: float, delay: float) -> void:
	get_tree().create_timer(delay).timeout.connect(
		_fire.bind(from, dir, grav), CONNECT_ONE_SHOT)


## Launch direction for a shot that falls: solve for the flatter of the two arcs
## that pass through `to`. Falls back to a straight line when the target is out
## of ballistic reach, so an earth mage still fires something rather than nothing.
static func _ballistic_dir(from: Vector2, to: Vector2, speed: float,
		grav: float) -> Vector2:
	var d := to - from
	var dx := absf(d.x)
	var sx := signf(d.x) if not is_zero_approx(d.x) else 1.0
	if dx < 1.0 or grav <= 0.0:
		return d.normalized()
	var dy := -d.y  # solve in Y-up, then convert back
	var v2 := speed * speed
	var disc := v2 * v2 - grav * (grav * dx * dx + 2.0 * dy * v2)
	if disc < 0.0:
		return d.normalized()
	var tan_theta := (v2 - sqrt(disc)) / (grav * dx)
	# Solved Y-up; Godot's Y points down, hence the negation.
	return Vector2(sx, -tan_theta).normalized()


# ------------------------------------------------------------------ damage ---

func disintegrate(amount: float) -> void:
	if _dead:
		return
	_health -= amount
	_hurt_flash = 0.12
	_pending_damage += amount
	_update_health_bar()
	if _health <= 0.0:
		_dead = true
		_flush_damage_number()
		var fx := DebrisScene.instantiate()
		get_parent().add_child(fx)
		fx.global_position = global_position + Vector2(0, -12)
		killed.emit()
		queue_free()


func _tick_damage_numbers(delta: float) -> void:
	if _pending_damage <= 0.0:
		return
	_pending_t += delta
	if _pending_t >= DAMAGE_FLUSH:
		_flush_damage_number()


func _flush_damage_number() -> void:
	if _pending_damage <= 0.0:
		return
	DamageNumber.spawn(self, global_position + Vector2(0, -28), _pending_damage,
		Color(0.369, 0.878, 0.902))
	_pending_damage = 0.0
	_pending_t = 0.0


func _update_health_bar() -> void:
	var ratio := clampf(_health / max_health, 0.0, 1.0)
	health_ratio_changed.emit(ratio)
	if is_boss:
		return
	# Clip the fill by its region rather than scaling it: scaling a 3px-tall
	# sprite by a fraction smears the pixels.
	bar_fill.region_rect.size.x = roundf(16.0 * ratio)
	bar_fill.visible = ratio > 0.0
	health_bar.visible = not (hide_health_when_full and is_equal_approx(ratio, 1.0))


## Fell out of the level. No debris burst: nothing was disintegrated, the enemy
## just left the playfield.
func _fall_out() -> void:
	if _dead:
		return
	_dead = true
	killed.emit()
	queue_free()


# --------------------------------------------------------------- animation ---

func _set_anim(name: String) -> void:
	if _anim == name:
		return
	_anim = name
	_anim_time = 0.0
	sprite.texture = SHEETS[sprite_set][name]
	sprite.hframes = FRAMES[name]
	sprite.frame = 0


func _update_anim(delta: float) -> void:
	if _attack_hold > 0.0:
		_set_anim("attack")
	elif absf(velocity.x) > 5.0:
		_set_anim("run")
	else:
		_set_anim("idle")

	_anim_time += delta
	sprite.frame = int(_anim_time * float(FPS[_anim])) % int(FRAMES[_anim])
	sprite.flip_h = _dir < 0
	health_bar.scale.x = 1.0  # never inherit the sprite flip

	if _hurt_flash > 0.0:
		_hurt_flash -= delta
		sprite.modulate = Color(0.6, 1.4, 1.5)
	else:
		sprite.modulate = Color.WHITE
