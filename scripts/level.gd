extends Node2D
class_name Level
## Base for every level. Paints tiles from a list of solid rectangles, sets the
## fall plane from the level's own extents, and scatters optional beam targets.
## Levels differ only by exported data, so a new one is a scene with new numbers.

const TargetBlock := preload("res://scenes/created_block.tscn")

## Solid tile rectangles in tile coords: Rect2i(x, y, width, height).
@export var solid_rects: Array[Rect2i] = []
## Loose blocks to shoot, in tile coords.
@export var target_cells: Array[Vector2i] = []
## Extra drop below the lowest tile before a fall counts as death.
@export var fall_margin := 64.0

@onready var ground: TileMapLayer = $Ground


func _ready() -> void:
	var solid := {}
	for r in solid_rects:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				solid[Vector2i(x, y)] = true

	# Pick the tile whose exposed edges match the neighbourhood.
	# mask bits: 1 = solid above, 2 = right, 4 = below, 8 = left
	for cell: Vector2i in solid:
		var mask := 0
		if solid.has(cell + Vector2i.UP): mask |= 1
		if solid.has(cell + Vector2i.RIGHT): mask |= 2
		if solid.has(cell + Vector2i.DOWN): mask |= 4
		if solid.has(cell + Vector2i.LEFT): mask |= 8
		ground.set_cell(cell, 0, Vector2i(mask % 4, mask / 4))

	var lowest := 0
	for r in solid_rects:
		lowest = maxi(lowest, r.end.y)
	# One kill plane for everything that can fall out of the level, not just the
	# player - an enemy without it falls forever and never despawns.
	var kill_y := float(lowest * 16) + fall_margin
	var player := get_node_or_null("Player")
	if player:
		player.fall_kill_y = kill_y
	for e in get_tree().get_nodes_in_group("enemy"):
		e.fall_kill_y = kill_y

	for cell in target_cells:
		var b := TargetBlock.instantiate()
		b.global_position = Vector2(cell.x * 16 + 8, cell.y * 16 + 8)
		add_child(b)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		GameFlow.to_menu()
