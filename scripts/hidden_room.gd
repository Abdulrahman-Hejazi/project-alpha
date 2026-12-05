extends Node2D
class_name HiddenRoom
## A room nobody knows is there until the wall in front of it comes down.
##
## The room itself is real from the first frame — its air, its floor and
## whatever is standing in it are all in the scene, and the flood-fill test in
## `test_gameplay` proves the only way in is through the wall. What changes on
## breaking that wall is whether the player can *see* it: a grey sheet is drawn
## over the room until then, and fades out when the seal is broken.
##
## Drawn rather than hidden, deliberately. Turning the contents invisible would
## be cheaper, but a grey sheet reads as "something is behind this" the moment
## the first crack lets light in, and a secret the player cannot tell they have
## found is not a secret, it is a bug report.

## The room, in tiles, measured from this node's position. A node placed on a
## cell corner with a size of 4x2 covers exactly four tiles by two.
@export var size := Vector2i(4, 2)
## Desaturated and nearly opaque: shapes show through as ghosts, which is what
## makes the reveal read as a reveal rather than as a pop-in.
@export var shade := Color(0.17, 0.16, 0.2, 0.94)
@export var fade_time := 0.5

## Emitted the moment the seal breaks, for anything that wants to react.
signal revealed

var _walls: Array = []
var _fading := false
var _alpha := 1.0


func _ready() -> void:
	add_to_group("hidden_room")
	# Over the tiles, the pickups and the player. The player cannot be inside
	# before the reveal - that is what the wall is for - so there is nothing in
	# here this can hide that it should not.
	z_index = 5
	set_process(false)
	# Deferred: sibling `_ready()` order decides whether the walls have joined
	# their groups yet, and a room that happened to sit above its own wall in
	# the scene tree would otherwise find nothing to listen to.
	_seal.call_deferred()


## Find the walls that seal this room and listen for them going.
func _seal() -> void:
	var area := Rect2(Vector2.ZERO, Vector2(size) * 16.0).grow(10.0)
	for node in get_tree().get_nodes_in_group("destructible"):
		if node is BreakableWall and area.has_point(to_local(node.global_position)):
			_walls.append(node)
			node.broke.connect(_on_wall_broke)
	if _walls.is_empty():
		push_warning("HiddenRoom at %s has no breakable wall touching it, so "
			% global_position + "nothing can ever open it")
	queue_redraw()


## Any hole is enough. Waiting for the last tile of a two-tile seal would mean a
## player who has already opened a gap and looked through it is still being told
## there is nothing there.
func _on_wall_broke() -> void:
	if _fading:
		return
	_fading = true
	set_process(true)
	revealed.emit()


## 1.0 while sealed, 0.0 once the room is fully in view. The dev suites assert
## on this rather than on a pixel.
func cover() -> float:
	return _alpha


func is_revealed() -> bool:
	return _fading


func _process(delta: float) -> void:
	_alpha = maxf(0.0, _alpha - delta / maxf(0.01, fade_time))
	queue_redraw()
	if _alpha <= 0.0:
		set_process(false)


func _draw() -> void:
	if _alpha <= 0.0:
		return
	var c := shade
	c.a *= _alpha
	draw_rect(Rect2(Vector2.ZERO, Vector2(size) * 16.0), c)
