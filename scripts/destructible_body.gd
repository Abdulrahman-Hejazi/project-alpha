extends StaticBody2D
class_name DestructibleBody
## Shared base for solid things the right hand can eat.
##
## Extracted when breakable walls became the third copy of this exact body:
## `created_block.gd` and `cannon.gd` both carried an identical health counter,
## cyan damage flash, debris burst and `queue_free()`. `created_block` keeps its
## own, because it is a `RigidBody2D` and has to be thrown before it is terrain;
## everything static shares this.
##
## The beam does not know or care about this class. `player.gd` duck-types on
## `has_method("disintegrate")`, so the interface is the method, not the type.

const DebrisScene := preload("res://scenes/fx_burst.tscn")

@export var max_health := 60.0

## Emitted just before the node is freed, so a level can count what is left.
signal broke

var _health := 0.0

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	_health = max_health
	add_to_group("destructible")
	add_to_group("terrain")
	_on_ready()


## Hook for subclasses, so they do not have to remember to call super._ready().
func _on_ready() -> void:
	pass


## Health remaining as 0..1. Subclasses key their damage art off this.
func health_ratio() -> float:
	return 0.0 if max_health <= 0.0 else clampf(_health / max_health, 0.0, 1.0)


func disintegrate(amount: float) -> void:
	_health -= amount
	if _health > 0.0:
		# flash toward the beam's colour so chewing through reads clearly
		sprite.modulate = Color(0.6, 1.4, 1.5)
		_on_damaged()
		return
	broke.emit()
	var fx := DebrisScene.instantiate()
	get_parent().add_child(fx)
	fx.global_position = global_position
	queue_free()


## Hook for subclasses that show damage, rather than only dying.
func _on_damaged() -> void:
	pass


func _process(_delta: float) -> void:
	if sprite.modulate != Color.WHITE:
		sprite.modulate = sprite.modulate.lerp(Color.WHITE, 0.25)
