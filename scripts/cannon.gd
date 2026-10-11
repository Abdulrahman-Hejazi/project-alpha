extends StaticBody2D
class_name Cannon
## A fixed emplacement that fires on a clock, whether or not anyone is watching.
##
## Deliberately not an enemy. Enemies wake on sight and chase, which makes a room
## reactive; a cannon is a metronome, and a metronome is what a puzzle can be
## built against — you solve the gap between shots rather than the cannon itself.
## It is solid, so it doubles as terrain you can stand on and hide behind, and it
## is destructible, so the right hand is always an answer of last resort.

const ProjectileScene := preload("res://scenes/projectile.tscn")
const DebrisScene := preload("res://scenes/fx_burst.tscn")

const SHOTS := {
	"bullet": preload("res://assets/sprites/projectiles/bullet.png"),
	"orb_fire": preload("res://assets/sprites/projectiles/orb_fire.png"),
	"orb_water": preload("res://assets/sprites/projectiles/orb_water.png"),
	"orb_earth": preload("res://assets/sprites/projectiles/orb_earth.png"),
	"orb_wind": preload("res://assets/sprites/projectiles/orb_wind.png"),
}
const SHOT_FRAMES := {"bullet": 2, "orb_fire": 4, "orb_water": 4, "orb_earth": 4,
	"orb_wind": 4}

@export_group("Firing")
## Seconds between shots. The whole point of the thing is that this is knowable.
@export var fire_interval := 2.0
## Offset into the cycle at start. Two cannons on the same interval with
## different phases make a corridor you have to time rather than rush.
@export var phase := 0.0
## Where it points, degrees clockwise from east: 0 right, 90 down, 180 left,
## 270 up. The shot uses this angle exactly; the sprite snaps to the nearest
## right angle, because a freely rotated 24x16 sprite resamples into mush
## (`projectile.gd` makes the same trade for the same reason).
@export var aim_degrees := 0.0
@export_enum("bullet", "orb_fire", "orb_water", "orb_earth", "orb_wind")
var shot := "bullet"
@export var projectile_damage := 10.0
@export var projectile_speed := 150.0
## px/s^2 on the shot. Non-zero arcs it, so a cannon can lob over cover.
@export var projectile_gravity := 0.0
## Distance from the centre the shot is born at, so it clears the cannon's own
## collider instead of dying on it the frame it spawns.
@export var muzzle_offset := 14.0

@export_group("Survival")
@export var max_health := 60.0

var _health := 0.0
var _t := 0.0
var _recoil := 0.0

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	_health = max_health
	add_to_group("destructible")
	add_to_group("terrain")
	# Negative time means the first shot waits out the phase. fposmod keeps a
	# phase larger than the interval (or negative) sane rather than silently
	# never firing.
	_t = -fposmod(phase, maxf(fire_interval, 0.001))
	_orient()


func aim() -> Vector2:
	return Vector2.RIGHT.rotated(deg_to_rad(aim_degrees))


func _orient() -> void:
	var a := aim()
	# Snap the art to right angles only; the shot keeps the exact angle.
	sprite.rotation = roundf(a.angle() / (PI / 2.0)) * (PI / 2.0)
	sprite.frame = 0


func _physics_process(delta: float) -> void:
	if _recoil > 0.0:
		_recoil -= delta
		if _recoil <= 0.0:
			sprite.frame = 0

	if fire_interval <= 0.0:
		return
	_t += delta
	if _t >= fire_interval:
		_t -= fire_interval
		_fire()


func _fire() -> void:
	var dir := aim()
	var shot_node: Area2D = ProjectileScene.instantiate()
	shot_node.configure(SHOTS[shot], SHOT_FRAMES[shot], dir,
		projectile_damage, projectile_speed, projectile_gravity)
	shot_node.global_position = global_position + dir * muzzle_offset
	get_parent().add_child(shot_node)
	sprite.frame = 1
	_recoil = 0.1


## Same interface the created blocks expose, so the right hand needs no special
## case: a cannon is just another thing the beam can eat.
func disintegrate(amount: float) -> void:
	_health -= amount
	if _health > 0.0:
		sprite.modulate = Color(0.6, 1.4, 1.5)
		return
	var fx := DebrisScene.instantiate()
	get_parent().add_child(fx)
	fx.global_position = global_position
	queue_free()


func _process(_delta: float) -> void:
	if sprite.modulate != Color.WHITE:
		sprite.modulate = sprite.modulate.lerp(Color.WHITE, 0.25)
