extends Area2D
class_name RopeSegment
## One piece of a `Rope`. The beam and parried shots look for `disintegrate()`
## on whatever they hit, so each segment has it and passes the damage up.

var rope: Rope = null
var index := 0


func disintegrate(amount: float) -> void:
	if is_instance_valid(rope):
		rope.segment_hit(index, amount)
