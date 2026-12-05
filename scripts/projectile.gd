extends Area2D
class_name Projectile
## Enemy shot. Deliberately fragile: it dies on any solid contact, which is what
## makes the design doc's two counters work - Create a wall to eat it, or
## Disintegrate it out of the air. A third counter is the guard: a perfectly
## timed block parries the shot and sends it back (see `_reflect`).
##
## Most shots fly straight. Earth mages lob theirs, so a shot can carry its own
## gravity and arc over cover; the firing enemy solves the launch angle.

const DebrisScene := preload("res://scenes/fx_burst.tscn")

## Layers a parried shot hits: terrain (1) + enemies (4) + landed blocks (8).
## The player layer (2) is dropped, so a reflected shot cannot come back at the
## hand that turned it. Note this is also the only projectile in the game that
## collides with enemies at all - `projectile.tscn` masks the enemy layer out,
## which is why an ordinary enemy shot passes through its own allies.
const REFLECTED_MASK := 13

@export var speed := 150.0
@export var damage := 10.0
@export var lifetime := 3.0
@export var frame_fps := 12.0
## px/s^2 of downward acceleration. Zero for a flat shot, which is the common
## case. Named `fall_accel` rather than `gravity` because Area2D already has a
## `gravity` property of its own (the one it applies to bodies inside it).
@export var fall_accel := 0.0

var direction := Vector2.RIGHT
## False for a heavy shot (a cannon's `heavy=1`): a timed guard only blocks it,
## so it cannot be sent back. Drawn darker and larger so the player can tell.
var parryable := true
## A body this shot must not collide with - normally whatever fired it.
##
## Cannons are terrain (layer 1), and this projectile's mask includes terrain,
## so a cannon shot registered its own barrel and burst on frame one: every
## cannon in the game fired shots that travelled 0px. `created_block.gd` has the
## same exception for its thrower and for the same reason. Enemy shots never
## needed it, because the mask excludes the enemy layer entirely.
var ignore_body: Node = null

var _velocity := Vector2.ZERO
var _t := 0.0
var _life := 0.0
## Set once a parry has turned this shot around. Guards against the same frame's
## remaining contacts, which would otherwise burst it immediately.
var _reflected := false
## Set for good once a parry has turned this shot around (unlike `_reflected`,
## which only lasts the frame). A parried shot breaks what it hits - see
## `_on_body_entered()`.
var parried := false
## Damage a parried shot deals to anything the beam could unmake (cracked
## walls, cannons, crates, blocks): one cracked tile or one cannon per shot.
## The puzzle tool for tier 7 (LEVEL_PLAN.md D2): a parry is how you reach what
## the beam can't.
const PARRIED_BREAK := 60.0

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	_life = lifetime
	_velocity = direction * speed
	add_to_group("projectile")
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	_face(direction)


func configure(tex: Texture2D, hframes: int, dir: Vector2, dmg: float, spd: float,
		grav := 0.0) -> void:
	# Called before add_child, so this runs ahead of _ready().
	direction = dir.normalized()
	damage = dmg
	speed = spd
	fall_accel = grav
	var s: Sprite2D = get_node("Sprite")
	s.texture = tex
	s.hframes = hframes


## Snap facing to right angles only: a free rotation resamples an 8px sprite into
## mush. Diagonal and arcing shots keep their travel direction, just not a tilted
## sprite.
func _face(dir: Vector2) -> void:
	rotation = roundf(dir.angle() / (PI / 2.0)) * (PI / 2.0)


func _physics_process(delta: float) -> void:
	# Lift the parry latch at the top of the next physics frame, once the
	# deferred mask swap has landed. After this the shot dies on terrain
	# normally - what the latch prevents is dying on the frame it was parried.
	_reflected = false
	if fall_accel != 0.0:
		_velocity.y += fall_accel * delta
		_face(_velocity)
	global_position += _velocity * delta

	_life -= delta
	if _life <= 0.0:
		queue_free()
		return

	_t += delta
	if sprite.hframes > 1:
		sprite.frame = int(_t * frame_fps) % sprite.hframes


## Ropes are areas (they don't stop a walking player), so a shot meets them
## here rather than in `_on_body_entered`. Only a parried shot cuts one: its
## mask gains layer 4 when it is turned around, and a cannon's own shot never
## has it.
func _on_area_entered(area: Area2D) -> void:
	if parried and not _reflected and area.has_method("disintegrate"):
		area.disintegrate(PARRIED_BREAK)
		_burst()


func _on_body_entered(body: Node) -> void:
	if body == ignore_body:
		return
	# `body_entered` can fire more than once in a frame - one call per body - and
	# the mask swap in `_reflect()` is deferred, so a shot parried while it is
	# also touching terrain used to be reflected by the first call and then
	# burst by the second. Parrying with your back to a wall destroyed the shot
	# instead of returning it. One reflection per shot, and nothing else lands
	# on it in the same frame.
	if _reflected:
		return
	# Ask a guarding target how the hit landed before dealing it. A parry turns
	# the shot around instead of consuming it, which is the only way a shot ever
	# changes sides.
	if body.has_method("guard_against"):
		match body.guard_against(damage, parryable):
			2:  # Player.GUARD_PARRY
				_reflect(body)
				return
			1:  # Player.GUARD_BLOCK - damage was applied by the guard
				_burst()
				return
	# Enemies keep taking ordinary (parry-boosted) damage: this is a puzzle
	# rule for the things the beam unmakes, not a combat change.
	if parried and body.has_method("disintegrate") and not body.is_in_group("enemy"):
		body.disintegrate(PARRIED_BREAK)
	elif body.has_method("take_damage"):
		body.take_damage(damage)
	_burst()


## Hand this shot to the other side. Aimed along the parrying node's own aim
## where it has one, so a parry is a throw rather than a bounce - reading the
## attack is half the skill and placing the answer is the other half.
func _reflect(by: Node) -> void:
	_reflected = true
	parried = true
	# Free to hit the cannon that fired it: returning a shot to its sender is
	# the point of a parry. (The exception only ever existed so a shot would
	# not burst on its own barrel at birth.)
	ignore_body = null
	var dir := -direction
	if "aim_dir" in by:
		dir = by.aim_dir
	direction = dir.normalized()
	if "parry_speed_mult" in by:
		speed *= by.parry_speed_mult
	if "parry_damage_mult" in by:
		damage *= by.parry_damage_mult
	# A parried lob flies straight. An arcing shot solved its angle for a target
	# that is no longer where it is going, so keeping the arc would mostly mean
	# dropping the shot at the player's feet.
	fall_accel = 0.0
	_velocity = direction * speed
	_life = lifetime
	_face(direction)
	sprite.modulate = Color(0.6, 1.4, 1.5)
	# Swap which side it can hit: enemies in, the player out. Deferred because an
	# Area2D cannot be re-masked inside its own signal callback - the physics
	# server is mid-flush, exactly as created_block.gd documents for freezing.
	set_deferred("collision_mask", REFLECTED_MASK)


## Incoming fire is no longer something the right hand can erase. The beam's cast
## does not include the projectile layer and a shot is not in the "destructible"
## group, so this is deliberately not a `disintegrate()` target: a shot has to be
## blocked with terrain or dodged, not deleted.


func _burst() -> void:
	var fx := DebrisScene.instantiate()
	get_parent().add_child(fx)
	fx.global_position = global_position
	queue_free()
