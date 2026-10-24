extends Node2D
class_name BalanceScale
## A balance: two pans on an arm, and whichever side is heavier goes down.
##
## It is the first thing in the game that asks what a block *weighs* rather than
## where it is. Create has always been a way to make floor; here four blocks in a
## tray are a counterweight, and the player rides the other pan up.
##
## **It is weighed, not simulated.** A pinned `RigidBody2D` beam would be the
## obvious build and it does not work here: a `CharacterBody2D` has no mass as
## far as the physics server is concerned, so the player could stand on a pan
## and the beam would not notice them. The load on each side is counted instead
## — a block is worth `block_weight`, the player `player_weight` — and the pans
## are moved to match. Everything the player can see is still physical: the pans
## are `AnimatableBody2D`, so they carry whatever is standing in them.
##
## The other half of the mechanic lives in `created_block.gd`: a block that lands
## in a pan does **not** freeze into terrain. Freezing is what every other
## surface does to a thrown block, and it would make the scale useless — the
## block would stop being an object with weight and start being level geometry,
## hanging in the air the moment the pan moved out from under it.

## Pans are found by group rather than by path, so `created_block` can ask
## "did I just land in a pan" without knowing anything about this script.
const PAN_GROUP := "scale_pan"

## How far a pan travels from level, in pixels, at full tilt. Sized against the
## level it sits in rather than chosen for looks: the pan has to be boardable
## from the floor at rest, and high enough at full tilt to be worth riding.
@export var travel := 32.0
## Load difference that tips it as far as it goes. At 3, a burst of four blocks
## with the player aboard is exactly full tilt, which is the shape of the
## puzzle: one pool of transmute energy, spent as weight instead of as floor.
@export var full_tilt_load := 3.0
@export var block_weight := 1.0
## The player is worth a block. They are standing on the pan they want lifted,
## so they are always counterweighting themselves - that is why four blocks are
## needed rather than three, and it is the part people work out by doing it.
@export var player_weight := 1.0
## Pixels per second the pans glide at. Slow enough to read as weight settling,
## fast enough not to be a wait.
@export var glide := 60.0

@onready var pan_left: AnimatableBody2D = $PanLeft
@onready var pan_right: AnimatableBody2D = $PanRight
@onready var arm: Line2D = $Arm

## Where each pan sits at rest, so travel is measured from the scene's layout
## rather than from a number that has to agree with it.
var _home_left := 0.0
var _home_right := 0.0


func _ready() -> void:
	add_to_group("scale")
	pan_left.add_to_group(PAN_GROUP)
	pan_right.add_to_group(PAN_GROUP)
	# sync_to_physics is what makes a moving pan carry its load instead of
	# sliding out from under it; it also requires the move to happen in
	# _physics_process, which is where it does.
	pan_left.sync_to_physics = true
	pan_right.sync_to_physics = true
	_home_left = pan_left.position.y
	_home_right = pan_right.position.y
	_draw_arm()


func _physics_process(delta: float) -> void:
	var want_left := _home_left + tilt_target() * travel
	# The arm is rigid, so the pans move as one: whatever the left one does, the
	# right one does the opposite by the same amount.
	var step := move_toward(pan_left.position.y, want_left, glide * delta) \
		- pan_left.position.y
	var sinking := pan_left if step > 0.0 else pan_right
	if step != 0.0 and _blocked_below(sinking, absf(step)):
		step = 0.0
	pan_left.position.y += step
	pan_right.position.y -= step
	_draw_arm()


## Whether a pan sinking `dy` pixels would come down on something.
##
## A lift's safety stop, and the fix for a crush that left the player stuck: an
## `AnimatableBody2D` drives whatever it meets, and driving a player into the
## floor has no resolution - they end up inside the tilemap and cannot move.
## So a pan does not descend onto a player or a block; it waits, holding the arm
## where it is, and carries on once the space under it is clear. Holding it up
## by standing there is legible in a way a crush death in a tutorial is not.
func _blocked_below(pan: AnimatableBody2D, dy: float) -> bool:
	var floor_shape: CollisionShape2D = pan.get_node("Floor")
	var size: Vector2 = (floor_shape.shape as RectangleShape2D).size
	var sweep := RectangleShape2D.new()
	sweep.size = Vector2(size.x, dy + 1.0)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = sweep
	query.transform = Transform2D(0.0, floor_shape.global_position
		+ Vector2(0.0, size.y / 2.0 + sweep.size.y / 2.0))
	# Player, landed blocks, loose blocks - the same things a pan can weigh.
	query.collision_mask = 2 | 8 | 32
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


## -1 for the right pan all the way down, +1 for the left. Public because the
## dev suites assert on it, and because it is the whole state of the thing.
func tilt_target() -> float:
	if full_tilt_load <= 0.0:
		return 0.0
	return clampf((load_on(pan_left) - load_on(pan_right)) / full_tilt_load,
		-1.0, 1.0)


## What is sitting in a pan, in weight units.
##
## Counted off the pan's own `Load` area rather than by looking for contacts,
## because a pile is not a contact: only the bottom layer of blocks touches the
## tray, and a tray that weighed its bottom layer would stop responding at three
## blocks. The area is a column above the tray, tall enough for a stack.
##
## The player is the exception, and is counted only while they are standing on
## something. The column has to be tall for the blocks, and without this a jump
## over the tray would lean on it from the air.
##
## A frozen block is not counted either: it is terrain, and terrain has no
## weight. One can end up inside the column - a block that missed the tray and
## set against its rim - and it must not tip the arm from outside the tray.
func load_on(pan: Node2D) -> float:
	var total := 0.0
	var area: Area2D = pan.get_node("Load")
	for body in area.get_overlapping_bodies():
		if body.is_in_group("player"):
			if body.is_on_floor():
				total += player_weight
		elif body is RigidBody2D and body.is_in_group("destructible") 				and not body.freeze:
			total += block_weight
	return total


## The arm is a `Line2D` between the two pans rather than a rotated sprite.
## Nothing in this project rotates a sprite freely - a 24x16 cannon resamples
## into mush, which is why it snaps to right angles - and a balance has to sit
## at whatever angle its load puts it at. The player's beam is already drawn
## this way, so the line is the precedent as well as the easy answer.
func _draw_arm() -> void:
	arm.points = PackedVector2Array([
		pan_left.position + Vector2(0, -2),
		pan_right.position + Vector2(0, -2),
	])
