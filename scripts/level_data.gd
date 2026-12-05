extends RefCounted
class_name LevelData
## One puzzle level, read from a `.lvl` text file (see LEVEL_PLAN.md §5).
##
## The file is the level: an ASCII map (one character per 16px tile), a header
## of `key = value` settings, parameters for the objects that need them, hint
## labels, and the stored solution that `qa_levels` replays through real input.
## It is plain text on purpose - a 50-level diff stays reviewable, and the
## checkers in `devtools/check_levels.gd` read it without running physics.
##
##   title = Three Blocks          # header: key = value, `#` starts a comment
##   [map]                         # rows of the map, all the same width
##   [objects]                     # <Letter><n> key=value ...   (N1, S1, ...)
##   [hints]                       # col,row  text, `\n` for a line break
##   [solution]                    # one verb per line, tokens split on spaces
##
## Map legend - the same table check_levels and the loader use:
const LEGEND := {
	"#": "stone",
	"%": "cracked wall",
	"K": "crate",
	"b": "loose block",
	"N": "cannon",
	"S": "scale (post base)",
	"P": "pressure plate (on the floor below it)",
	"|": "gate (a vertical run of these is one gate)",
	"R": "rope anchor (holds the first crate below it)",
	"X": "crystal switch",
	"@": "player",
	"D": "door",
	"*": "shard",
	"h": "hidden room (air)",
	".": "air",
	"~": "air (pit marker)",
}

var path := ""
var id := ""
var header := {}
var map: PackedStringArray = []
## "N1" -> {"aim": "180", ...}
var objects := {}
## [{"cell": Vector2i, "text": String}]
var hints: Array = []
## Each line split into tokens: [["walk_to", "5"], ["throw", "6"], ...]
var solution: Array = []
var errors: PackedStringArray = []


static func load_file(file_path: String) -> LevelData:
	var d := LevelData.new()
	d.path = file_path
	d.id = file_path.get_file().get_basename()
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		d.errors.append("cannot open %s" % file_path)
		return d
	d._parse(f.get_as_text())
	return d


func _parse(text: String) -> void:
	var section := ""
	for raw in text.split("\n"):
		var line := raw.strip_edges(false, true)
		if section == "map":
			# A map row may legitimately start with '#', so comments are not
			# stripped here: a map ends at the next [section] or a blank line.
			if line.begins_with("["):
				section = ""
			elif line.strip_edges() == "":
				continue
			else:
				map.append(line.strip_edges())
				continue
		var cmt := line.find("#")
		if cmt >= 0:
			line = line.substr(0, cmt)
		line = line.strip_edges()
		if line == "":
			continue
		if line.begins_with("[") and line.ends_with("]"):
			section = line.substr(1, line.length() - 2)
			continue
		match section:
			"":
				var eq := line.find("=")
				if eq < 0:
					errors.append("header line without '=': %s" % line)
					continue
				header[line.substr(0, eq).strip_edges()] = line.substr(eq + 1).strip_edges()
			"objects":
				var parts := line.split(" ", false)
				var params := {}
				for i in range(1, parts.size()):
					var kv := parts[i].split("=")
					if kv.size() == 2:
						params[kv[0]] = kv[1]
				objects[parts[0]] = params
			"hints":
				var sp := line.find(" ")
				var at := line.substr(0, sp).split(",")
				if sp < 0 or at.size() != 2 or not at[0].is_valid_int() or not at[1].is_valid_int():
					errors.append("hint line without a `col,row` at its start: %s" % line)
					continue
				hints.append({
					"cell": Vector2i(int(at[0]), int(at[1])),
					"text": line.substr(sp + 1).strip_edges().replace("\\n", "\n"),
				})
			"solution":
				solution.append(Array(line.split(" ", false)))
	_validate()


func _validate() -> void:
	if map.is_empty():
		errors.append("no [map]")
		return
	var w := map[0].length()
	for r in map.size():
		if map[r].length() != w:
			errors.append("map row %d is %d wide, expected %d" % [r, map[r].length(), w])
		for ch in map[r]:
			if not LEGEND.has(ch):
				errors.append("unknown map character '%s' in row %d" % [ch, r])
	if cells_of("@").size() != 1:
		errors.append("needs exactly one @ (player)")
	if cells_of("D").size() != 1:
		errors.append("needs exactly one D (door)")


# ------------------------------------------------------------------ reads ---

func get_str(key: String, fallback := "") -> String:
	return str(header.get(key, fallback))


func get_int(key: String, fallback := -1) -> int:
	return int(header[key]) if header.has(key) else fallback


func get_float(key: String, fallback := -1.0) -> float:
	return float(header[key]) if header.has(key) else fallback


func get_bool(key: String, fallback := true) -> bool:
	if not header.has(key):
		return fallback
	return str(header[key]).to_lower() in ["on", "yes", "true", "1"]


func title() -> String:
	return get_str("title", id)


func tier() -> int:
	return get_int("tier", 1)


func width() -> int:
	return map[0].length() if not map.is_empty() else 0


func height() -> int:
	return map.size()


func char_at(cell: Vector2i) -> String:
	if cell.y < 0 or cell.y >= map.size() or cell.x < 0 or cell.x >= map[cell.y].length():
		return " "
	return map[cell.y][cell.x]


## Every cell holding `ch`, in reading order (left to right, top to bottom).
## Object parameters are keyed by this order: the first N is N1.
func cells_of(ch: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in map.size():
		for x in map[y].length():
			if map[y][x] == ch:
				out.append(Vector2i(x, y))
	return out


func params(key: String) -> Dictionary:
	return objects.get(key, {})


## Whether the level has a shard to find (the third star).
func has_shard() -> bool:
	return not cells_of("*").is_empty()
