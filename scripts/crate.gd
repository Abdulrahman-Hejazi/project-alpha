extends RigidBody2D
class_name Crate
## A loose crate: the one block that never freezes.
##
## Everything else the player builds with becomes terrain the moment it lands -
## excellent for construction, and flatly incompatible with puzzles about
## stacking, pushing and dropping. A crate is the other half: an *object*. It
## falls, it stacks, the player can push it (see `Player._push_crates()`), the
## beam eats it, and a balance weighs it like a block in its pan, because the
## scale counts any unfrozen destructible body in its load column.
##
## Placed in levels, not made by Create. Whether the left hand should ever make
## one is a separate decision.
##
## Rotation is locked. A freely rotating 16px sprite resamples into mush - the
## same reason the cannon snaps to right angles and the balance arm is a line -
## so a crate slides and falls but does not tip over corners. A tower of them
## still topples in the sense that matters: push the bottom one out and the
## rest come down.

const DebrisScene := preload("res://scenes/fx_burst.tscn")

@export var max_health := 40.0

## Falling past this Y frees the crate, the same kill plane blocks and
## characters have. Overwritten from the level's own bounds in _ready().
var fall_kill_y := 4000.0
var _health := 0.0

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	_health = max_health
	# A crate rides 4px pan floors that move; swept collision keeps a fast
	# drop or a shove from carrying it through one (tester MAJ-1).
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	add_to_group("destructible")
	add_to_group("crate")
	var level := get_tree().get_first_node_in_group("level")
	if level:
		fall_kill_y = level.kill_y


func disintegrate(amount: float) -> void:
	_health -= amount
	if _health > 0.0:
		# flash toward the beam's colour so chewing through reads clearly
		sprite.modulate = Color(0.6, 1.4, 1.5)
		return
	var fx := DebrisScene.instantiate()
	get_parent().add_child(fx)
	fx.global_position = global_position
	queue_free()


func _physics_process(_d: float) -> void:
	if sprite.modulate != Color.WHITE:
		sprite.modulate = sprite.modulate.lerp(Color.WHITE, 0.25)
	if global_position.y > fall_kill_y:
		queue_free()


## A push that is not moving it. Two floor pieces side by side - the shelf's
## stone and a cracked cell, say - leave a seam the crate's corner can catch
## on, and a crate stuck on one stopped dead (tester MIN-4: level 19, x=312).
## If it has stayed put for a few pushed frames while the way ahead is clear a
## couple of pixels up, it is lifted over: a seam, not a wall.
var _stuck_frames := 0


func pushed(dir: float) -> void:
	if absf(linear_velocity.x) > 5.0:
		_stuck_frames = 0
		return
	_stuck_frames += 1
	if _stuck_frames < 4:
		return
	_stuck_frames = 0
	var shape: Shape2D = ($Collision as CollisionShape2D).shape
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, global_position + Vector2(signf(dir) * 2.0, -2.0))
	query.collision_mask = collision_mask & ~2   # not the player doing the pushing
	query.exclude = [get_rid()]
	if get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
		global_position.y -= 1.5
