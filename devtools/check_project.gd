extends Node
## Dev-only smoke check. Run headless as the main scene so autoloads exist:
##   godot --headless --path . devtools/check_project.tscn
## Parses every script and instantiates every scene, so GDScript and scene-wiring
## errors surface here instead of at play time.

func _ready() -> void:
	var bad := 0
	for path in _all("res://scripts", [".gd"]):
		if ResourceLoader.load(path, "Script", ResourceLoader.CACHE_MODE_IGNORE) == null:
			printerr("SCRIPT FAILED: ", path)
			bad += 1
	for path in _all("res://scenes", [".tscn"]):
		var ps := ResourceLoader.load(path, "PackedScene",
			ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		if ps == null:
			printerr("SCENE LOAD FAILED: ", path)
			bad += 1
			continue
		var n := ps.instantiate()
		if n == null:
			printerr("SCENE INSTANTIATE FAILED: ", path)
			bad += 1
		else:
			n.free()
	print("CHECK RESULT failures=", bad)
	get_tree().quit(1 if bad > 0 else 0)


func _all(root: String, exts: Array) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(root)
	if dir == null:
		return out
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		var p: String = root.path_join(f)
		if dir.current_is_dir():
			if not f.begins_with("."):
				out.append_array(_all(p, exts))
		else:
			for e in exts:
				if f.ends_with(e):
					out.append(p)
		f = dir.get_next()
	return out
