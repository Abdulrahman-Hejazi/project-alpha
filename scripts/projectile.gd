extends Area2D
class_name Projectile
## Enemy shot. Deliberately fragile: it dies on any solid contact, which is what
## makes the design doc's two counters work - Create a wall to eat it, or
## Disintegrate it out of the air.

const DebrisScene := preload("res://scenes/fx_burst.tscn")

@export var speed := 150.0
@export var damage := 10.0
@export var lifetime := 3.0
@export var frame_fps := 12.0

var direction := Vector2.RIGHT

var _t := 0.0
var _life := 0.0

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	_life = lifetime
	add_to_group("destructible")
	add_to_group("projectile")
	body_entered.connect(_on_body_entered)
	# Snap facing to right angles only: a free rotation resamples an 8px sprite
	# into mush. Diagonal shots keep their travel direction, just not a tilted
	# sprite.
	rotation = roundf(direction.angle() / (PI / 2.0)) * (PI / 2.0)


func configure(tex: Texture2D, hframes: int, dir: Vector2, dmg: float, spd: float) -> void:
	# Called before add_child, so this runs ahead of _ready().
	direction = dir.normalized()
	damage = dmg
	speed = spd
	var s: Sprite2D = get_node("Sprite")
	s.texture = tex
	s.hframes = hframes


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta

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


## Shot out of the air by the Disintegrate beam.
func disintegrate(_amount: float) -> void:
	_burst()


func _burst() -> void:
	var fx := DebrisScene.instantiate()
	get_parent().add_child(fx)
	fx.global_position = global_position
	queue_free()
