extends Node2D
class_name Level
## Base for every level. Paints tiles from a list of solid rectangles, fences the
## playfield in, sets the fall plane from the level's own extents, and scatters
## optional beam targets.
## Levels differ only by exported data, so a new one is a scene with new numbers.

const TargetBlock := preload("res://scenes/created_block.tscn")
const BreakableWallScene := preload("res://scenes/breakable_wall.tscn")

## Solid tile rectangles in tile coords: Rect2i(x, y, width, height).
@export var solid_rects: Array[Rect2i] = []
## Loose blocks to shoot, in tile coords.
@export var target_cells: Array[Vector2i] = []
## Wall that can be destroyed, in tile coords: Rect2i(x, y, width, height).
##
## These cells are *skipped* when the tilemap is painted and get a body each
## instead. A tilemap cell has no health and nothing to attach a script to, so a
## breakable wall cannot be a tile - and painting both would leave indestructible
## terrain sitting inside the wall the player just broke.
##
## They still count as solid for the neighbour mask, so the tiles around a
## breakable patch join to it correctly and the hole reads as a hole rather than
## as a wall that was always open.
@export var breakable_rects: Array[Rect2i] = []
## Extra drop below the lowest tile before a fall counts as death.
@export var fall_margin := 64.0
## Gate the exit on clearing the encounter. The doc's level structure implies you
## fight your way to the door rather than walking past everything; levels that are
## pure traversal (the sandbox) turn this off.
@export var door_needs_clear := true
## Headroom above the highest tile, in tiles, before the ceiling. Small on
## purpose: the ceiling is what stops a block tower being stacked out of the
## level, so it wants to sit just above the intended play space.
@export var ceiling_headroom := 2

@onready var ground: TileMapLayer = $Ground

## World bounds in pixels, derived from `solid_rects`. Blocks and characters are
## killed below `kill_y`; the camera and the fence are built from `bounds`.
var bounds := Rect2()
var kill_y := 400.0

var _live_enemies := 0


func _ready() -> void:
	add_to_group("level")
	_paint_tiles()
	_spawn_breakables()
	_measure()
	_build_fence()
	_limit_camera()
	_seed_targets()
	_wire_encounter()


# ----------------------------------------------------------------- tiles ---

func _paint_tiles() -> void:
	var solid := {}
	for r in solid_rects:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				solid[Vector2i(x, y)] = true
	# Breakable cells are solid for the purposes of the neighbour mask - the
	# tiles beside them should join to them - but they are not painted, because
	# a body goes there instead.
	var breakable := _breakable_cells()
	for cell: Vector2i in breakable:
		solid[cell] = true

	# Pick the tile whose exposed edges match the neighbourhood.
	# mask bits: 1 = solid above, 2 = right, 4 = below, 8 = left
	for cell: Vector2i in solid:
		if breakable.has(cell):
			continue
		var mask := 0
		if solid.has(cell + Vector2i.UP): mask |= 1
		if solid.has(cell + Vector2i.RIGHT): mask |= 2
		if solid.has(cell + Vector2i.DOWN): mask |= 4
		if solid.has(cell + Vector2i.LEFT): mask |= 8
		ground.set_cell(cell, 0, Vector2i(mask % 4, mask / 4))


func _breakable_cells() -> Dictionary:
	var out := {}
	for r in breakable_rects:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				out[Vector2i(x, y)] = true
	return out


func _spawn_breakables() -> void:
	for cell: Vector2i in _breakable_cells():
		var w := BreakableWallScene.instantiate()
		w.position = Vector2(cell.x * 16 + 8, cell.y * 16 + 8)
		add_child(w)


func _seed_targets() -> void:
	for cell in target_cells:
		var b := TargetBlock.instantiate()
		b.global_position = Vector2(cell.x * 16 + 8, cell.y * 16 + 8)
		add_child(b)


# ---------------------------------------------------------------- bounds ---

func _measure() -> void:
	var all := solid_rects.duplicate()
	all.append_array(breakable_rects)
	if all.is_empty():
		bounds = Rect2(0, 0, 480, 270)
	else:
		var r := Rect2(all[0].position * 16, all[0].size * 16)
		for extra in all:
			r = r.merge(Rect2(extra.position * 16, extra.size * 16))
		bounds = r
	# One kill plane for everything that can leave the level downward - the
	# player, enemies, and created blocks. Without it each of those falls forever:
	# still simulating, never despawning, leaking for the rest of the session.
	kill_y = bounds.end.y + fall_margin

	var player := get_node_or_null("Player")
	if player:
		player.fall_kill_y = kill_y
	for e in get_tree().get_nodes_in_group("enemy"):
		e.fall_kill_y = kill_y


## An invisible box around the playfield: ceiling plus a wall at each side.
##
## Without it a patient player stacks created blocks into a staircase and leaves
## the level entirely (QA-4) - the transmute-energy limiter only slows that down,
## because blocks are permanent, so a tower can always be rebuilt. The ceiling
## makes the tower top out; the side walls stop a thrown block sailing off into
## empty space and falling forever just outside the tiles.
func _build_fence() -> void:
	var fence := StaticBody2D.new()
	fence.name = "Bounds"
	fence.collision_layer = 1  # terrain, so everything already collides with it
	fence.collision_mask = 0
	add_child(fence)

	var t := 16.0
	var top := bounds.position.y - float(ceiling_headroom) * 16.0
	var pieces := {
		"Ceiling": Rect2(bounds.position.x - t, top - t, bounds.size.x + t * 2.0, t),
		"WallLeft": Rect2(bounds.position.x - t, top - t, t, bounds.end.y - top + t),
		"WallRight": Rect2(bounds.end.x, top - t, t, bounds.end.y - top + t),
	}
	for piece_name: String in pieces:
		var r: Rect2 = pieces[piece_name]
		var shape := RectangleShape2D.new()
		shape.size = r.size
		var col := CollisionShape2D.new()
		col.name = piece_name
		col.shape = shape
		col.position = r.get_center()
		fence.add_child(col)


## Keep the view inside the level. The camera used to be unbounded, so walking to
## an edge showed the void past the tiles.
func _limit_camera() -> void:
	var cam := get_node_or_null("Player/Camera2D") as Camera2D
	if cam == null:
		return
	var view := Vector2(
		ProjectSettings.get_setting("display/window/size/viewport_width", 480),
		ProjectSettings.get_setting("display/window/size/viewport_height", 270))
	var top := bounds.position.y - float(ceiling_headroom) * 16.0
	# A level smaller than the viewport can't have its box satisfied, so the
	# slack is pushed outward from the far edge rather than the near one: the
	# ground stays at the bottom of the frame and the spare room becomes sky.
	# Growing downward instead would float the level and show void under it.
	cam.limit_bottom = int(bounds.end.y)
	cam.limit_top = int(minf(top, bounds.end.y - view.y))
	cam.limit_right = int(maxf(bounds.end.x, bounds.position.x + view.x))
	cam.limit_left = int(minf(bounds.position.x, cam.limit_right - view.x))


# ------------------------------------------------------------- encounter ---

## Count the enemies the level starts with and keep the exit shut until they are
## gone. Doors used to open unconditionally, so every level could be skipped by
## running past the fight.
func _wire_encounter() -> void:
	var doors := _doors()
	var enemies := get_tree().get_nodes_in_group("enemy")
	_live_enemies = enemies.size()

	if not door_needs_clear or _live_enemies == 0:
		for d in doors:
			d.set_locked(false)
		return

	for d in doors:
		d.set_locked(true)
		d.remaining = _live_enemies
	for e in enemies:
		e.killed.connect(_on_enemy_down)


func _on_enemy_down() -> void:
	_live_enemies = maxi(0, _live_enemies - 1)
	for d in _doors():
		d.remaining = _live_enemies
		if _live_enemies == 0:
			d.set_locked(false)


func _doors() -> Array:
	var out: Array = []
	for child in get_children():
		if child is Door:
			out.append(child)
	return out


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		GameFlow.to_menu()
