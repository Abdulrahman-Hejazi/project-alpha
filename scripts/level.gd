extends Node2D
class_name Level
## Base for every level. Fences the playfield in, sets the fall plane from the
## level's own extents, and - for a level that does not carry its own tiles -
## paints them from a list of solid rectangles.
##
## There are two ways to build a room, and a level picks one:
##
## - **Authored tiles.** The map lives in the scene's own `TileMapLayer`, so the
##   level can be opened in the editor and read without running it. The five
##   tutorial levels are built this way, and the layer is left untouched on load.
## - **`solid_rects`.** A list of rectangles painted at `_ready()`. One line of
##   numbers rather than a map, which is what the sandbox wants: its layout
##   changes with every experiment and nobody needs to look at it in the editor.

const TargetBlock := preload("res://scenes/created_block.tscn")
const BreakableWallScene := preload("res://scenes/breakable_wall.tscn")

## Solid tile rectangles in tile coords: Rect2i(x, y, width, height).
##
## Only painted into a layer that is **empty**. A level whose tiles are authored
## in the editor leaves this at [] and the painter alone - see `_paint_tiles()`.
@export var solid_rects: Array[Rect2i] = []
## Loose blocks to shoot, in tile coords.
##
## Same split as the tiles: handy for the sandbox, where a row of targets is a
## line of numbers. A level that wants to be readable in the editor instances
## `created_block.tscn` as a child instead, so the block is visible where it sits.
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
##
## An authored level instances `breakable_wall.tscn` as a child and simply leaves
## those cells unpainted, which is the same arrangement arrived at by hand.
@export var breakable_rects: Array[Rect2i] = []
## Extra drop below the lowest tile before a fall counts as death.
@export var fall_margin := 64.0
## Gate the exit on clearing the encounter, for a level that has one. The five
## tutorial levels and the sandbox turn this off: there is nothing to fight in
## them, and what stands between the player and the exit is the route itself.
@export var door_needs_clear := true
## Headroom above the highest tile, in tiles, before the ceiling. Small on
## purpose: the ceiling is what stops a block tower being stacked out of the
## level, so it wants to sit just above the intended play space.
@export var ceiling_headroom := 2

@onready var ground: TileMapLayer = $Ground

## World bounds in pixels, measured from whatever the level is actually made of
## (see `_extent()`). Blocks and characters are killed below `kill_y`; the camera
## and the fence are built from `bounds`.
var bounds := Rect2()
var kill_y := 400.0

var _live_enemies := 0


func _ready() -> void:
	add_to_group("level")
	_paint_tiles()
	_spawn_breakables()
	_measure()
	_build_fence()
	_shade_outside()
	_limit_camera()
	_seed_targets()
	_wire_encounter()


# ----------------------------------------------------------------- tiles ---

## Paint `solid_rects`, unless the scene brought its own tiles.
##
## A layer with cells in it was authored in the editor, and that map is the
## level: painting over it would throw the authored work away every time the
## scene loaded. So the painter is for empty layers only, which keeps both ways
## of building a room working side by side without one being able to eat the
## other.
func _paint_tiles() -> void:
	if not ground.get_used_cells().is_empty():
		return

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


# ----------------------------------------------------------------- cells ---

## Every cell a body would find solid: the authored tiles, anything painted from
## `solid_rects`, and every breakable wall - placed by hand or from
## `breakable_rects`.
##
## Exists because the dev suites used to read a level's shape straight off
## `solid_rects`, which says nothing at all about a level that carries its own
## tiles. Asking the level is the one question that works for both.
func solid_cells() -> Dictionary:
	var out := {}
	for cell: Vector2i in ground.get_used_cells():
		out[cell] = true
	for r in solid_rects:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				out[Vector2i(x, y)] = true
	for cell: Vector2i in _breakable_cells():
		out[cell] = true
	for w: BreakableWall in breakable_walls():
		out[cell_of(w.position)] = true
	return out


## Every breakable wall in the level, however it got here.
func breakable_walls() -> Array:
	var out: Array = []
	for child in get_children():
		if child is BreakableWall:
			out.append(child)
	return out


## The cell a centred 16px body sits in.
static func cell_of(centre: Vector2) -> Vector2i:
	return Vector2i(floori(centre.x / 16.0), floori(centre.y / 16.0))


# ---------------------------------------------------------------- bounds ---

func _measure() -> void:
	bounds = _extent()
	# One kill plane for everything that can leave the level downward - the
	# player, enemies, and created blocks. Without it each of those falls forever:
	# still simulating, never despawning, leaking for the rest of the session.
	kill_y = bounds.end.y + fall_margin

	var player := get_node_or_null("Player")
	if player:
		player.fall_kill_y = kill_y
	for e in get_tree().get_nodes_in_group("enemy"):
		e.fall_kill_y = kill_y


## The playfield in pixels: the authored tiles, the rect lists, and any breakable
## wall, merged. A level with none of those gets one screen, so an empty scene
## still has a camera box and a kill plane rather than a degenerate one.
func _extent() -> Rect2:
	var r := Rect2()
	var have := false
	var used := ground.get_used_rect()
	if used.size != Vector2i.ZERO:
		r = Rect2(used.position * 16, used.size * 16)
		have = true

	var rects := solid_rects.duplicate()
	rects.append_array(breakable_rects)
	for extra: Rect2i in rects:
		var piece := Rect2(extra.position * 16, extra.size * 16)
		r = piece if not have else r.merge(piece)
		have = true
	# Breakable walls are bodies rather than tiles, so a level whose only wall is
	# a breakable one would otherwise measure as not containing it.
	for w: BreakableWall in breakable_walls():
		var piece := Rect2(w.position - Vector2(8, 8), Vector2(16, 16))
		r = piece if not have else r.merge(piece)
		have = true

	return r if have else Rect2(0, 0, 480, 270)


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


## The box the player is actually allowed to be in: the tiles, plus whatever
## headroom the level leaves above them. The fence is built on it, the camera is
## clamped to it, and `OutOfBounds` greys out everything past it.
func play_area() -> Rect2:
	var top := bounds.position.y - float(ceiling_headroom) * 16.0
	return Rect2(bounds.position.x, top, bounds.size.x, bounds.end.y - top)


## Grey out everything outside the playable box.
##
## The brick background is a `CanvasLayer` that fills the screen whether or not
## there is level there, so the void above a short level looked exactly like the
## room the player was standing in. Now the edge of the world is visible from
## inside it.
func _shade_outside() -> void:
	var shade := OutOfBounds.new()
	shade.name = "Outside"
	shade.play_area = play_area()
	add_child(shade)


## Keep the view inside the level. The camera used to be unbounded, so walking to
## an edge showed the void past the tiles.
##
## Android D3: the view is the real one, not the 480x270 base. With
## `aspect="expand"` a 20:9 phone shows 600x270 and a 4:3 tablet 480x360, and
## the limits are worked out again whenever the window changes shape.
func _limit_camera() -> void:
	limit_camera_for(get_viewport().get_visible_rect().size)
	if not get_viewport().size_changed.is_connected(_on_view_resized):
		get_viewport().size_changed.connect(_on_view_resized)


func _on_view_resized() -> void:
	limit_camera_for(get_viewport().get_visible_rect().size)


func limit_camera_for(view: Vector2) -> void:
	var cam := get_node_or_null("Player/Camera2D") as Camera2D
	if cam == null:
		return
	var top := play_area().position.y
	# A level smaller than the viewport can't have its box satisfied. Upward,
	# the slack goes above: the ground stays at the bottom of the frame and the
	# spare room becomes sky. Growing downward instead would float the level
	# and show void under it.
	cam.limit_bottom = int(bounds.end.y)
	cam.limit_top = int(minf(top, bounds.end.y - view.y))
	# Sideways, a room narrower than the screen sits in the middle of it, with
	# the shaded outside split between the two edges.
	var slack := maxf(0.0, view.x - bounds.size.x)
	cam.limit_left = int(floorf(bounds.position.x - slack * 0.5))
	cam.limit_right = int(ceilf(bounds.end.x + slack * 0.5))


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


## Esc or the pad's Start leaves. Not `ui_cancel`: that carries the pad's B,
## which in a level is the guard.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("leave_level"):
		_leave()


func _leave() -> void:
	GameFlow.to_menu()
