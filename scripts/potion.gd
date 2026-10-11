extends Area2D
class_name Potion
## A health pickup.
##
## Health belongs to the run rather than to the level, so there is no top-up at
## a door any more. That only works if there is *some* way back up: without one,
## reaching level 4 on 20 HP ends the run, and the player's best move is to die
## on purpose so Retry hands them a full bar. This is the way back up.
##
## It declines to be picked up at full health. Walking over a potion you cannot
## use and watching it vanish is the kind of small theft players remember, and
## leaving it standing costs nothing — it is still there on the way back.

const DebrisScene := preload("res://scenes/fx_burst.tscn")

@export var heal_amount := 35.0
## Height of the bob, in pixels. Cosmetic, but it is what separates a pickup
## from level furniture at a glance.
@export var bob_pixels := 1.0
@export var bob_fps := 6.0

var _t := 0.0
var _home := Vector2.ZERO

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	add_to_group("pickup")
	_home = position
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_t += delta
	if sprite.hframes > 1:
		sprite.frame = int(_t * bob_fps) % sprite.hframes
	position = _home + Vector2(0, -bob_pixels * sin(_t * 3.0))


func _on_body_entered(body: Node) -> void:
	if not body.has_method("heal"):
		return
	# heal() reports what it actually restored, so a full-health player leaves
	# the potion where it stands instead of wasting it.
	if body.heal(heal_amount) <= 0.0:
		return
	var fx := DebrisScene.instantiate()
	get_parent().add_child(fx)
	fx.global_position = global_position
	queue_free()
