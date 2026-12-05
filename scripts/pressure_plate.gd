extends Node2D
class_name PressurePlate
## A plate in the floor that holds its gates open while something weighs on it.
##
## It weighs the way the scale does (`BalanceScale.load_on`), so the two pieces
## agree on what has weight: the player standing on the floor, a crate, a loose
## block. A **frozen** block is terrain and weighs nothing - a block thrown at the
## plate sets on it and the plate does not notice, which is the lesson of level
## 37. A scale pan that comes down on it presses it fully (level 39).
##
## It is not solid: it is drawn flush with the floor, so a crate slides over it
## and comes to rest on it like any other floor tile.
##
## Placeholder art, drawn in code (LEVEL_PLAN.md §8 lists the real sprite).

## Weight needed to press it, in the scale's units (player = crate = block = 1).
@export var need := 1.0
## Seconds it keeps its gates open after the weight comes off. 0 is "only while
## pressed"; level 38 runs on this.
@export var hold := 0.0
## The gates it drives (set by the level; a plate can drive more than one).
var gates: Array[Node] = []

const COLOUR_UP := Color(0.85, 0.55, 0.2)
const COLOUR_DOWN := Color(1.0, 0.85, 0.35)
const COLOUR_BASE := Color(0.3, 0.22, 0.15)

var _area: Area2D
var _pressed := false
var _timer := 0.0


func _ready() -> void:
	add_to_group("plate")
	# The weighing column: the cell above the floor, less a pixel at the bottom
	# so the floor itself never overlaps it.
	_area = Area2D.new()
	_area.name = "Load"
	_area.collision_layer = 0
	_area.collision_mask = 1 | 2 | 8 | 32
	_area.monitorable = false
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(14, 12)
	col.shape = shape
	col.position = Vector2(0, -7)
	_area.add_child(col)
	add_child(_area)


func _physics_process(delta: float) -> void:
	var down := weight() >= need
	if down:
		_timer = hold
	elif _timer > 0.0:
		_timer = maxf(0.0, _timer - delta)
	var was := _pressed
	_pressed = down
	if was != _pressed:
		queue_redraw()


## Whether its gates should be open: pressed, or released less than `hold` ago.
func is_active() -> bool:
	return _pressed or _timer > 0.0


func is_pressed() -> bool:
	return _pressed


## What is on it, in weight units. Public for the dev suites.
func weight() -> float:
	var total := 0.0
	for body in _area.get_overlapping_bodies():
		if body.is_in_group("player"):
			if body.is_on_floor():
				total += 1.0
		elif body is RigidBody2D and body.is_in_group("destructible") and not body.freeze:
			total += 1.0
		elif body.is_in_group(BalanceScale.PAN_GROUP):
			total += need
	return total


func _draw() -> void:
	# Origin is the floor surface at the cell's centre.
	draw_rect(Rect2(-8, -1, 16, 1), COLOUR_BASE)
	if _pressed:
		draw_rect(Rect2(-6, -2, 12, 1), COLOUR_DOWN)
	else:
		draw_rect(Rect2(-6, -4, 12, 3), COLOUR_UP)
		draw_rect(Rect2(-6, -4, 12, 1), COLOUR_DOWN)
	_draw_marks()


## The pips of the gates this plate drives, on the floor face below it.
func _draw_marks() -> void:
	var y := 2.0
	for g in gates:
		if is_instance_valid(g) and g.mark > 0:
			Gate.draw_mark(self, Vector2(0, y), g.mark)
			y += 6.0
