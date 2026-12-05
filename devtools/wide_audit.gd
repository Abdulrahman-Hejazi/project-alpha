extends Node
## Android D3: what a wider (or taller) screen shows of each level.
##
##   godot --headless --fixed-fps 60 --path . res://devtools/wide_audit.tscn
##
## For every catalogue level, per screen shape (viewport at a 270px height:
## 20:9 = 600x270, 19.5:9 = 585x270; a 4:3 tablet expands the other way, to
## 480x360), it prints the play area, whether the whole room fits on screen,
## and which things the base 480x270 view does NOT show from the spawn point
## but the bigger view does: doors, shards, hidden rooms, plates, gates,
## enemies, cannons. Those are the candidates for a spoiled puzzle.

const SHAPES := {"16:9": Vector2(480, 270), "19.5:9": Vector2(585, 270),
	"20:9": Vector2(600, 270), "4:3": Vector2(480, 360)}


func _ready() -> void:
	GameFlow.persist = false
	GameFlow._leaving = true
	for i in GameFlow.LEVELS.size():
		await _audit(i)
	get_tree().quit()


## The rectangle a camera with these limits shows when it follows `at`.
static func view_rect(cam: Camera2D, at: Vector2, size: Vector2) -> Rect2:
	var pos := at - size * 0.5
	pos.x = minf(pos.x, cam.limit_right - size.x)
	pos.x = maxf(pos.x, cam.limit_left)
	pos.y = minf(pos.y, cam.limit_bottom - size.y)
	pos.y = maxf(pos.y, cam.limit_top)
	return Rect2(pos, size)


func _things(level: Node) -> Array:
	var out := []
	for n in level.find_children("*", "", true, false):
		var kind := ""
		if n is Door: kind = "door"
		elif n is HiddenRoom: kind = "hidden_room"
		elif n.is_in_group("enemy"): kind = "enemy"
		elif n.get_script() and str(n.get_script().resource_path).get_file() in \
				["shard.gd", "pressure_plate.gd", "gate.gd", "cannon.gd", "crystal.gd", "potion.gd"]:
			kind = str(n.get_script().resource_path).get_file().get_basename()
		if kind != "" and n is Node2D:
			out.append([kind, n])
	return out


func _audit(index: int) -> void:
	GameFlow.current = index
	var level: PuzzleLevel = PuzzleLevel.make(GameFlow.LEVELS[index])
	add_child(level)
	for k in 3:
		await get_tree().physics_frame
	var area: Rect2 = level.play_area()
	var p: Node2D = level.get_node("Player")
	var cam: Camera2D = p.get_node("Camera2D")
	var things := _things(level)
	var line := "%02d %-24s area %4dx%-4d" % [index + 1, GameFlow.LEVEL_IDS[index].substr(3),
		int(area.size.x), int(area.size.y)]
	var base_seen := {}
	for shape: String in SHAPES:
		var size: Vector2 = SHAPES[shape]
		level.limit_camera_for(size)
		var r := view_rect(cam, p.global_position, size)
		var fits := r.encloses(area.grow(-0.5))
		var newly := []
		for t in things:
			var pos: Vector2 = t[1].global_position
			var seen := r.has_point(pos)
			if shape == "16:9":
				base_seen[t[1]] = seen
			elif seen and not base_seen[t[1]]:
				newly.append("%s@%d,%d" % [t[0], int(pos.x / 16), int(pos.y / 16)])
		line += " | %s %s%s" % [shape, "ALL" if fits else "part", (" +" + ",".join(newly)) if newly else ""]
	print(line)
	level.queue_free()
	await get_tree().process_frame
