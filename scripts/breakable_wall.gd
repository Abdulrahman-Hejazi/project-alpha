extends DestructibleBody
class_name BreakableWall
## One tile of wall that can be destroyed, and shows how close it is to going.
##
## Level terrain is painted into a single `TileMapLayer` from `solid_rects`, and
## a tilemap cell has no health and no node to hang one on — so a breakable wall
## cannot be "a tile that happens to be destructible". It is a body, placed
## either by hand or from `Level.breakable_rects`, which skips those cells when
## it paints so the two never overlap.
##
## The damage art is the point. Both other destructibles only flash and then
## vanish, which tells the player nothing about whether another second of beam
## will finish the job. Here the frame is a function of `health_ratio()`, so the
## wall visibly cracks as it goes and the player can decide whether to keep
## spending or back off.

## Shown in reverse: frame 0 is pristine, the last frame is nearly gone. The
## stage is picked from the health ratio, so adding frames to the sheet changes
## the resolution of the damage read without touching this script.
@onready var _stages: int = maxi(1, sprite.hframes)


func _on_ready() -> void:
	_refresh_stage()


func _on_damaged() -> void:
	_refresh_stage()


func _refresh_stage() -> void:
	# Ratio 1.0 is frame 0; anything below the last threshold is the final
	# frame. Guarding the top end matters because a wall at exactly full health
	# must not already look chipped.
	var damage := 1.0 - health_ratio()
	sprite.frame = clampi(int(damage * float(_stages)), 0, _stages - 1)
