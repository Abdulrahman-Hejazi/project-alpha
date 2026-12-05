extends Node2D
class_name Rope
## A rope from an anchor down to the crate it holds. Cut any segment - with the
## beam, or with a parried shot - and the crate drops.
##
## The crate is the ordinary `Crate`, held by freezing it (kinematic) until the
## cut. Frozen, it weighs nothing to a scale or a plate (both skip frozen
## bodies), so a crate hanging over a pan or a plate does nothing until it falls.
##
## Segments are areas, not bodies: the player walks and jumps through a rope.
## They sit on layer 4, which the beam's cast and a parried shot's mask both
## include, so either one finds them. A beam hits the first thing in line, so a
## rope behind a wall or a block cannot be cut through it.
##
## Placeholder art, drawn in code (LEVEL_PLAN.md §10 lists it).

const SEGMENT := 16.0
const SEGMENT_HP := 12.0
const COLOUR := Color(0.72, 0.56, 0.36)
const COLOUR_DARK := Color(0.45, 0.33, 0.2)

## Length in pixels from the anchor (this node's origin) down to the crate's top.
var length := 16.0
var crate: RigidBody2D = null

var _cut := false
var _segments: Array[RopeSegment] = []
var _hp: Array[float] = []


func _ready() -> void:
	add_to_group("rope")
	var n := maxi(1, int(ceil(length / SEGMENT)))
	for i in n:
		var a := RopeSegment.new()
		a.rope = self
		a.index = i
		a.name = "Segment%d" % (i + 1)
		a.collision_layer = 4
		a.collision_mask = 0
		a.monitoring = false
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		var h := minf(SEGMENT, length - i * SEGMENT)
		shape.size = Vector2(6, h)
		col.shape = shape
		col.position = Vector2(0, i * SEGMENT + h / 2.0)
		a.add_child(col)
		add_child(a)
		_segments.append(a)
		_hp.append(SEGMENT_HP)
	if crate:
		crate.freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
		crate.freeze = true
	queue_redraw()


func is_cut() -> bool:
	return _cut


## Damage a segment; `RopeSegment.disintegrate` passes it here.
func segment_hit(index: int, amount: float) -> void:
	if _cut or index < 0 or index >= _hp.size():
		return
	_hp[index] -= amount
	if _hp[index] <= 0.0:
		cut()


func cut() -> void:
	if _cut:
		return
	_cut = true
	if is_instance_valid(crate):
		# Deferred: a parried shot cuts from inside a physics callback
		# (`area_entered`), where a body's freeze can't be changed and the
		# crate would stay hanging.
		crate.set_deferred("freeze", false)
		crate.set_deferred("sleeping", false)
	for s in _segments:
		s.queue_free()
	_segments.clear()
	queue_redraw()


func _draw() -> void:
	if _cut:
		# A frayed stub left on the anchor.
		draw_rect(Rect2(-1, 0, 2, 4), COLOUR_DARK)
		return
	draw_rect(Rect2(-3, -2, 6, 2), COLOUR_DARK)   # the anchor plate
	var y := 0.0
	while y < length:
		draw_rect(Rect2(-1, y, 2, minf(3.0, length - y)), COLOUR)
		if y + 3.0 < length:
			draw_rect(Rect2(-1, y + 3.0, 2, 1), COLOUR_DARK)
		y += 4.0
