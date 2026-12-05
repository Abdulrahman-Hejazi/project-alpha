extends StaticBody2D
class_name Gate
## A solid gate, as tall as its run of `|` cells in the map, opened by plates.
##
## Open, it has no collision; closed, it is terrain (layer 1), so it stops the
## player, crates, blocks, shots and the beam alike - the beam hits it the way it
## hits stone. It opens the moment any of its plates is active and closes once
## none is, **but never onto something**: while a body stands in the doorway it
## waits, the same rule the scale's pans follow (`BalanceScale._blocked_below`),
## because a gate that closed on the player would trap them inside a solid.
##
## Placeholder art, drawn in code (LEVEL_PLAN.md §8 lists the real sprite).

## Height in tiles; the level sets it from the map before adding the gate.
var tiles := 3
## What opens it: plates and crystals, anything with `is_active()`.
var plates: Array[Node] = []

## Which gate this is, in a level with more than one: drawn as that many pips
## in this gate's colour on the gate and on every plate or crystal that drives
## it, so which switch opens which gate can be read (tester MIN-7, level 40).
## 0 draws nothing. Set by the level.
var mark := 0
const MARK_COLOURS := [Color(0.35, 0.85, 1.0), Color(1.0, 0.45, 0.8),
	Color(0.6, 1.0, 0.35), Color(1.0, 0.6, 0.2)]


static func draw_mark(ci: CanvasItem, centre: Vector2, m: int) -> void:
	if m <= 0:
		return
	# 4px pips with a dark 1px outline, so they read against stone and against
	# the gate's own yellow edge (they were 2px and easy to miss: tester recheck).
	var col: Color = MARK_COLOURS[(m - 1) % MARK_COLOURS.size()]
	var w := m * 6 - 2
	for i in m:
		var x := roundf(centre.x - w / 2.0) + i * 6
		ci.draw_rect(Rect2(x - 1, centre.y - 1, 6, 6), Color(0.06, 0.05, 0.1))
		ci.draw_rect(Rect2(x, centre.y, 4, 4), col)


const COLOUR_BAR := Color(0.45, 0.47, 0.55)
const COLOUR_EDGE := Color(0.95, 0.8, 0.25)
const COLOUR_OPEN := Color(0.95, 0.8, 0.25, 0.35)

var _shape: CollisionShape2D
var _open := false


func _ready() -> void:
	add_to_group("gate")
	collision_layer = 1
	collision_mask = 0
	_shape = CollisionShape2D.new()
	_shape.name = "Collision"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(16, tiles * 16)
	_shape.shape = rect
	# Origin is the top-left of the top cell.
	_shape.position = Vector2(8, tiles * 8)
	add_child(_shape)


func _physics_process(_delta: float) -> void:
	var want := false
	for p in plates:
		if p.is_active():
			want = true
	if want and not _open:
		_set_open(true)
	elif not want and _open and not _occupied():
		_set_open(false)


func is_open() -> bool:
	return _open


func _set_open(v: bool) -> void:
	_open = v
	_shape.set_deferred("disabled", v)
	queue_redraw()


## Whether anything that could be crushed is in the doorway.
func _occupied() -> bool:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _shape.shape
	query.transform = Transform2D(0.0, global_position + _shape.position)
	query.collision_mask = 2 | 8 | 32
	query.exclude = [get_rid()]
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


func _draw() -> void:
	var h := tiles * 16
	if _open:
		draw_rect(Rect2(0.5, 0.5, 15, h - 1), COLOUR_OPEN, false, 1.0)
		draw_mark(self, Vector2(8, 3), mark)
		return
	draw_rect(Rect2(0, 0, 16, h), Color(0.12, 0.12, 0.16))
	for x in [2, 7, 12]:
		draw_rect(Rect2(x, 1, 2, h - 2), COLOUR_BAR)
	draw_rect(Rect2(0, 0, 16, 2), COLOUR_EDGE)
	draw_rect(Rect2(0, h - 2, 16, 2), COLOUR_EDGE)
	draw_mark(self, Vector2(8, 3), mark)
