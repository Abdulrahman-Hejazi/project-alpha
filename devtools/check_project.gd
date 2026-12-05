extends Node
## Dev-only smoke check. Run headless as the main scene so autoloads exist:
##   godot --headless --path . devtools/check_project.tscn
## Parses every script and instantiates every scene, so GDScript and scene-wiring
## errors surface here instead of at play time.

func _ready() -> void:
	var bad := 0
	for path in _all("res://scripts", [".gd"]):
		if not _script_ok(path):
			printerr("SCRIPT FAILED: ", path)
			bad += 1
	# devtools/ is scanned too, minus this file. That gap is how a parse error in
	# this suite's own sibling went unreported: the broken script was never
	# loaded here, the scene it backed came up inert, `_ready()` never ran, and
	# the run idled forever while this check printed failures=0.
	#
	# Self is skipped deliberately. Re-loading the script that is currently
	# executing, with the cache bypassed, hangs the VM - and on the way to
	# finding that it also produced a segfault and a run of bogus "Internal
	# script error" opcodes that looked like engine corruption.
	var self_path: String = get_script().resource_path
	for path in _all("res://devtools", [".gd"]):
		if path == self_path:
			continue
		if not _script_ok(path):
			printerr("SCRIPT FAILED: ", path)
			bad += 1

	for path in _all("res://scenes", [".tscn"]):
		# A missing dependency does not stop a scene loading: Godot substitutes
		# a placeholder for an unresolvable ext_resource and carries on, so a
		# PNG that had never been imported sailed through here while the console
		# filled with "referenced non-existent resource".
		for dep_path in _ext_resources(path):
			if not ResourceLoader.exists(dep_path):
				printerr("MISSING DEPENDENCY: ", path, " -> ", dep_path)
				bad += 1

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


## Does this script actually compile?
##
## `ResourceLoader.load()` is not the test it looks like: a GDScript whose parse
## failed still comes back as a non-null resource, so the old `== null` check
## counted zero failures while the console printed the parse error right next to
## it. That is why a broken script read as a hang rather than as a failure - and
## it was blind in `scripts/` just as much as in `devtools/`. `can_instantiate()`
## is false for a script that did not compile, which is the question being asked.
func _script_ok(path: String) -> bool:
	var res := ResourceLoader.load(path, "Script", ResourceLoader.CACHE_MODE_IGNORE)
	if res == null:
		return false
	var sc := res as GDScript
	if sc == null:
		return true
	return sc.can_instantiate()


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


## Every `res://` path an `[ext_resource]` line of a .tscn points at.
##
## Read as text rather than asked for with `ResourceLoader.get_dependencies()`,
## which segfaults the engine on 4.7.2. Text is the honest source anyway: the
## question is what the scene *claims* to need, and a loader that quietly
## substitutes placeholders for what is missing is the thing being checked.
func _ext_resources(scene_path: String) -> Array[String]:
	var out: Array[String] = []
	var text := FileAccess.get_file_as_string(scene_path)
	if text.is_empty():
		return out
	for line in text.split("
"):
		if not line.begins_with("[ext_resource"):
			continue
		var key := line.find("path=\"")
		if key < 0:
			continue
		var from := key + 6
		var to := line.find("\"", from)
		if to > from:
			out.append(line.substr(from, to - from))
	return out
