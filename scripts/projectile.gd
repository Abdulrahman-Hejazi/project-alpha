extends Area2D
class_name Projectile
## Enemy shot. Deliberately fragile: it dies on any solid contact, which is what
## makes the design doc's two counters work - Create a wall to eat it, or
## Disintegrate it out of the air.
##
## Most shots fly straight. Earth mages lob theirs, so a shot can carry its own
## gravity and arc over cover; the firing enemy solves the launch angle.

const DebrisScene := preload("res://scenes/fx_burst.tscn")

@export var speed := 150.0
@export var damage := 10.0
@export var lifetime := 3.0
@export var frame_fps := 12.0
## px/s^2 of downward acceleration. Zero for a flat shot, which is the common
## case. Named `fall_accel` rather than `gravity` because Area2D already has a
## `gravity` property of its own (the one it applies to bodies inside it).
@export var fall_accel := 0.0

var direction := Vector2.RIGHT

var _velocity := Vector2.ZERO
var _t := 0.0
var _life := 0.0

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	_life = lifetime
	_velocity = direction * speed
	add_to_group("projectile")
	body_entered.connect(_on_body_entered)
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


func _on_body_entered(body: Node) -> void:
	if body.has_method("take_damage"):
		body.take_damage(damage)
	_burst()


## Incoming fire is no longer something the right hand can erase. The beam's cast
## does not include the projectile layer and a shot is not in the "destructible"
## group, so this is deliberately not a `disintegrate()` target: a shot has to be
## blocked with terrain or dodged, not deleted.


func _burst() -> void:
	var fx := DebrisScene.instantiate()
	get_parent().add_child(fx)
	fx.global_position = global_position
	queue_free()
