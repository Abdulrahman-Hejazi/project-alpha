extends Node2D
class_name OutOfBounds
## Everything outside the playfield, dimmed.
##
## The background is a tiled brick `TextureRect` on a `CanvasLayer`, which means
## it fills the screen whether or not there is any level there — so the void
## above a short level looked exactly like the room the player was standing in,
## and the edge of the world was invisible until you walked into it. This draws
## a grey sheet over everything outside the box the fence actually builds, so
## "there is nothing here" reads as a fact about the world rather than as a
## surprise about the controls.
##
## Built by `level.gd` from the same numbers as the fence and the camera limits,
## because three descriptions of the same boundary is two too many.

## The playable box, in world pixels: the tiles plus whatever headroom the level
## leaves above them.
var play_area := Rect2()
## How far past the play area to paint. One viewport in each direction covers
## everything the camera can be looking at, since it is clamped to this box.
var margin := Vector2(480, 270)
## Dark and desaturated rather than opaque: the brick stays faintly readable, so
## the outside reads as "not for you" instead of as a hole in the rendering.
var shade := Color(0.05, 0.04, 0.07, 0.8)


func _ready() -> void:
	# Above the background `CanvasLayer` (which is always behind everything) and
	# below the tiles, so terrain, props and the player all draw over it.
	z_index = -50
	queue_redraw()


func _draw() -> void:
	if play_area.size == Vector2.ZERO:
		return
	var outer := play_area.grow_individual(margin.x, margin.y, margin.x, margin.y)
	# Four bands around the play area. Drawn as rectangles rather than as one
	# big rect with a hole punched in it, because a hole needs either a mask or
	# a shader and this needs neither.
	draw_rect(Rect2(outer.position.x, outer.position.y,
		outer.size.x, play_area.position.y - outer.position.y), shade)
	draw_rect(Rect2(outer.position.x, play_area.end.y,
		outer.size.x, outer.end.y - play_area.end.y), shade)
	draw_rect(Rect2(outer.position.x, play_area.position.y,
		play_area.position.x - outer.position.x, play_area.size.y), shade)
	draw_rect(Rect2(play_area.end.x, play_area.position.y,
		outer.end.x - play_area.end.x, play_area.size.y), shade)
