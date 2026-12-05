extends Area2D
class_name Shard
## The optional collectible behind a level's secret: the third star (D4).
##
## PLACEHOLDER ART: drawn in code as a bobbing diamond until the designers draw
## a sprite (listed in LEVEL_PLAN.md, "Placeholder art"). Picking it up only
## matters if the player then finishes the level - GameFlow records it at the
## door, so a shard grabbed on a run that ends in a fall is not kept.

const FILL := Color(0.55, 0.95, 1.0)
const EDGE := Color(0.106, 0.082, 0.149)

signal taken

var _t := 0.0


func _ready() -> void:
	add_to_group("shard")
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var y := -roundf(sin(_t * 3.0))
	var pts := PackedVector2Array([Vector2(0, -6 + y), Vector2(4, y), Vector2(0, 6 + y),
		Vector2(-4, y)])
	draw_colored_polygon(pts, FILL)
	pts.append(pts[0])
	draw_polyline(pts, EDGE, 1.0)


func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player"):
		return
	GameFlow.shard_taken = true
	taken.emit()
	queue_free()
