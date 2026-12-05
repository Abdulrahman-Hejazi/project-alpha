extends Node
## Static checks over every catalogue level - no physics, just the `.lvl` text.
##
##   godot --headless --path . res://devtools/check_levels.tscn
##
## The replay in `qa_levels` proves a level *can* be won. This proves the other
## three things LEVEL_PLAN.md §6 asks for:
##
## 1. **Barrier** - the door is unreachable by walking and jumping alone, so the
##    level cannot be skipped. A grid search with the player's real limits (a
##    2-tile step, a 4-tile running gap) and deliberately generous rules: if even
##    the generous search cannot reach the door, a real player cannot either.
##    It is run twice - once with nothing, once with every cracked wall, loose
##    block, crate and cannon unmade - so it also says whether the beam alone
##    would be enough.
## 2. **Wedge and rim lints** - no 1-15px gap beside a scale pan in any of its
##    positions (the BUG-01 softlock), and every pan can be boarded either by a
##    jump that clears its rim with 4px to spare or by dropping in from above
##    (the BUG-02 class).
## 3. **No two levels alike** - map similarity at the best overlap (fail over
##    80%), unique `idea` tags (fail), and identical solution signatures (warn).
##
## It also scores each level's difficulty (§3) and checks that every tier's
## average is above the tier before it.

const JUMP_PX := 39.0          # apex of a standing jump (v^2 / 2g)
const RIM_MARGIN := 4.0
const SIMILAR_FAIL := 0.80
const MOVE_VERBS := ["walk_to", "hop", "hop_to", "jump", "aim", "wait", "expect_door",
	"expect_shard"]

var _fail := 0
var _warn := 0


func _ready() -> void:
	var levels: Array[LevelData] = []
	for path in GameFlow.LEVELS:
		levels.append(LevelData.load_file(path))
	print("CHECK LEVELS: %d level(s)\n" % levels.size())

	print("== parse")
	for d in levels:
		if d.errors.is_empty():
			print("  PASS  %s" % d.id)
		for e in d.errors:
			_bad("%s: %s" % [d.id, e])

	print("\n== barrier (walking and jumping alone must not reach the door)")
	for d in levels:
		var base := _reachable(d, false)
		var beam := _reachable(d, true)
		if base:
			_bad("%s: the door can be reached by walking and jumping alone" % d.id)
		else:
			print("  PASS  %s: needs a mechanic%s" % [d.id,
				"" if beam else " - and the beam alone is not enough"])

	print("\n== wedge and rim lints (scale pans)")
	for d in levels:
		_lint_pans(d)

	print("\n== uniqueness")
	_uniqueness(levels)

	print("\n== difficulty")
	_difficulty(levels)

	print("\nLEVEL CHECK RESULT failures=%d warnings=%d" % [_fail, _warn])
	get_tree().quit(1 if _fail > 0 else 0)


func _bad(what: String) -> void:
	_fail += 1
	printerr("  FAIL  ", what)


func _warning(what: String) -> void:
	_warn += 1
	print("  WARN  ", what)


# --------------------------------------------------------------- barrier ---

func _solid_set(d: LevelData, beam: bool) -> Dictionary:
	var out := {}
	for y in d.height():
		for x in d.width():
			var ch := d.char_at(Vector2i(x, y))
			# A gate is solid either way: only a plate opens it.
			if ch == "#" or ch == "|" or ch == "X" or (not beam and ch in ["%", "b", "K", "N"]):
				out[Vector2i(x, y)] = true
	# A scale's post is two tiles of solid above its base cell.
	for c in d.cells_of("S"):
		out[c] = true
		out[c + Vector2i.UP] = true
	return out


## Extra surfaces a pan offers, in every position it can take - generous on
## purpose, since this search is only ever used to prove something unreachable.
func _pan_floors(d: LevelData) -> Dictionary:
	var out := {}
	var n := 0
	for c in d.cells_of("S"):
		n += 1
		var prm := d.params("S%d" % n)
		var travel := float(prm.get("travel", 32.0))
		var base_y := float((c.y + 1) * 16)
		var span := float(prm.get("span", 64.0))
		for side in [-1, 1]:
			var cx: float = c.x * 16 + 8 + side * span
			for dy in [-travel, 0.0, travel]:
				var floor_top: float = base_y - 29.0 + dy
				var row := int(floor(floor_top / 16.0))
				for col in range(floori((cx - 22) / 16.0), floori((cx + 22) / 16.0) + 1):
					out[Vector2i(col, row)] = true
	return out


func _reachable(d: LevelData, beam: bool) -> bool:
	var solid := _solid_set(d, beam)
	var pans := _pan_floors(d)
	var w := d.width()
	var h := d.height()
	var air := func(c: Vector2i) -> bool:
		return c.x >= 0 and c.x < w and c.y >= 0 and c.y < h and not solid.has(c)
	var floor_under := func(c: Vector2i) -> bool:
		return solid.has(c + Vector2i.DOWN) or pans.has(c + Vector2i.DOWN)
	var can_stand := func(c: Vector2i) -> bool:
		return air.call(c) and air.call(c + Vector2i.UP) and floor_under.call(c)
	# Fall from c straight down to the first standing cell, or null off the map.
	var fall := func(c: Vector2i) -> Variant:
		var p := c
		while p.y < h:
			if not air.call(p):
				return null
			if floor_under.call(p):
				return p if air.call(p + Vector2i.UP) else null
			p += Vector2i.DOWN
		return null

	var start: Vector2i = d.cells_of("@")[0]
	var door: Vector2i = d.cells_of("D")[0]
	var first: Variant = fall.call(start)
	if first == null:
		return false
	var seen := {first: true}
	var queue: Array[Vector2i] = [first]
	while not queue.is_empty():
		var s: Vector2i = queue.pop_front()
		if s.y == door.y and absi(s.x - door.x) <= 0:
			return true
		var nexts: Array = []
		# Walk, or walk off an edge.
		for dx in [-1, 1]:
			var t := s + Vector2i(dx, 0)
			if air.call(t) and air.call(t + Vector2i.UP):
				nexts.append(fall.call(t))
		# Jump: up to two tiles up, up to four across (three when rising two),
		# further when the landing is lower.
		# A ceiling right over the head (a two-tall corridor) caps a jump at a
		# hop of about 12px: it clears a one-tile gap and nothing more.
		var low: bool = not air.call(s + Vector2i(0, -2))
		for up in [0, 1, 2]:
			var clear := true
			for k in range(1, up + 2):
				if not air.call(s + Vector2i(0, -k)):
					clear = false
			if not clear or (low and up > 0):
				continue
			var reach := 1 if low else (3 if up == 2 else 4)
			for dx in range(-reach - 3, reach + 4):
				if dx == 0:
					continue
				var top := s + Vector2i(dx, -up)
				if not air.call(top) or not air.call(top + Vector2i.UP):
					continue
				# Something solid at body height between here and there stops it.
				var blocked := false
				var step := 1 if dx > 0 else -1
				for x in range(s.x + step, top.x, step):
					if not air.call(Vector2i(x, mini(s.y, top.y) - 1)):
						blocked = true
				if blocked:
					continue
				var land: Variant = fall.call(top)
				if land == null:
					continue
				var drop: int = (land as Vector2i).y - s.y
				if absi(dx) <= reach + (0 if low else maxi(0, drop)):
					nexts.append(land)
		for n in nexts:
			if n != null and not seen.has(n):
				seen[n] = true
				queue.append(n)
	return false


# ----------------------------------------------------------------- lints ---

func _lint_pans(d: LevelData) -> void:
	var scales := d.cells_of("S")
	if scales.is_empty():
		print("  --    %s: no scale" % d.id)
		return
	var solid := _solid_set(d, false)
	var n := 0
	for c in scales:
		n += 1
		var prm := d.params("S%d" % n)
		var travel := float(prm.get("travel", 32.0))
		var span := float(prm.get("span", 64.0))
		var base_y := float((c.y + 1) * 16)
		# Every position the pan can stop at, not just the ends: a part-loaded
		# scale rests in between, and a wedge can open at any height.
		var positions: Array[float] = []
		var step := -travel
		while step <= travel + 0.01:
			positions.append(step)
			step += 2.0
		for side in [-1, 1]:
			var label := "%s S%d %s pan" % [d.id, n, "left" if side < 0 else "right"]
			var cx: float = float(c.x * 16 + 8) + side * span
			var wedge_ok := true
			var best_margin := -INF
			var drop_in := false
			var wedges_seen := {}
			for dy in positions:
				var pan_y: float = base_y - 32.0 + dy
				var top: float = pan_y - 7.0       # rim top
				var bottom: float = pan_y + 7.0    # floor bottom
				# Wedge: the nearest solid tile beside the pan, at any row the
				# pan spans, must be flush (0) or at least a tile away.
				for dir in [-1, 1]:
					var edge: float = cx + dir * 24.0
					var gap := INF
					for row in range(floori(top / 16.0), floori((bottom - 0.01) / 16.0) + 1):
						for k in range(0, 3):
							var col: int = floori(edge / 16.0) + (k if dir > 0 else -k - 1)
							if dir > 0 and edge == float(col * 16) and k == 0:
								col = int(edge / 16.0)
							if solid.has(Vector2i(col, row)):
								var face: float = float(col * 16) if dir > 0 else float((col + 1) * 16)
								gap = minf(gap, absf(face - edge))
								break
					if gap > 0.0 and gap < 16.0:
						wedge_ok = false
						var key := "%d%d" % [dir, int(gap)]
						if not wedges_seen.has(key):
							wedges_seen[key] = true
							_bad("%s: %.0fpx gap on its %s side at y=%.0f (wedge)" % [label, gap,
								"right" if dir > 0 else "left", pan_y])
				# Rim: a standing surface within two tiles outside the pan.
				for dir in [-1, 1]:
					var edge_col: int = floori((cx + dir * 25.0) / 16.0)
					for k in range(0, 2):
						var col: int = edge_col + dir * k
						for row in range(1, d.height()):
							var cell := Vector2i(col, row)
							if solid.has(cell) and not solid.has(cell + Vector2i.UP):
								var surface := float(row * 16)
								if surface < top - 2.0:
									drop_in = true
								else:
									best_margin = maxf(best_margin, (top - RIM_MARGIN) - (surface - JUMP_PX))
								break
			if wedge_ok:
				print("  PASS  %s: no wedge gap at any of %d positions" % [label, positions.size()])
			if best_margin >= 0.0:
				print("  PASS  %s: boardable by a jump, %.0fpx over the rim" % [label, best_margin + RIM_MARGIN])
			elif drop_in:
				print("  PASS  %s: boardable by dropping in from above" % label)
			else:
				print("  NOTE  %s: not boardable from beside it - it has to be reached another way" % label)


# ------------------------------------------------------------ uniqueness ---

func _interior(d: LevelData) -> Dictionary:
	var out := {}
	for y in range(1, d.height() - 1):
		for x in range(1, d.width() - 1):
			if d.char_at(Vector2i(x, y)) != ".":
				out[Vector2i(x, y)] = d.char_at(Vector2i(x, y))
	return out


func _similarity(a: Dictionary, b: Dictionary) -> float:
	if a.is_empty() or b.is_empty():
		return 0.0
	var best := 0.0
	for dy in range(-3, 4):
		for dx in range(-8, 9):
			var inter := 0
			var off := Vector2i(dx, dy)
			for c in a:
				if b.get(c + off, "") == a[c]:
					inter += 1
			var j := float(inter) / float(a.size() + b.size() - inter)
			best = maxf(best, j)
	return best


## The solution's counted verbs, run-length encoded ("throw*4 wait_energy throw*2"),
## plus the declared mechanics. Movement is left out: two levels that differ only
## in where you walk are the same puzzle.
func _signature(d: LevelData) -> String:
	var verbs: PackedStringArray = []
	var last := ""
	var run := 0
	for step: Array in d.solution:
		var v: String = step[0]
		if MOVE_VERBS.has(v):
			continue
		if v == last:
			run += 1
			continue
		if last != "":
			verbs.append(last if run == 1 else "%s*%d" % [last, run])
		last = v
		run = 1
	if last != "":
		verbs.append(last if run == 1 else "%s*%d" % [last, run])
	return d.get_str("mechanics", "?") + " | " + " ".join(verbs)


func _uniqueness(levels: Array[LevelData]) -> void:
	var maps: Array = []
	for d in levels:
		maps.append(_interior(d))
	var ideas := {}
	var sigs := {}
	print("  most similar other level, per level (fail at %d%%):" % int(SIMILAR_FAIL * 100))
	for i in levels.size():
		var best := 0.0
		var best_j := -1
		for j in levels.size():
			if i == j:
				continue
			var s := _similarity(maps[i], maps[j])
			if s > best:
				best = s
				best_j = j
		var other := levels[best_j].id if best_j >= 0 else "-"
		if best >= SIMILAR_FAIL:
			_bad("%s and %s are %d%% the same map" % [levels[i].id, other, int(best * 100)])
		else:
			print("  PASS  %-20s closest %-20s %3d%%" % [levels[i].id, other, int(best * 100)])
		var idea := levels[i].get_str("idea", "")
		if idea == "":
			_bad("%s has no idea tag" % levels[i].id)
		elif ideas.has(idea):
			_bad("%s repeats the idea `%s` of %s" % [levels[i].id, idea, ideas[idea]])
		ideas[idea] = levels[i].id
		var sig := _signature(levels[i])
		if sigs.has(sig):
			_warning("%s has the same solution signature as %s: %s" % [levels[i].id, sigs[sig], sig])
		sigs[sig] = levels[i].id
	print("  PASS  %d unique idea tags" % ideas.size())


# ------------------------------------------------------------ difficulty ---

## Score = steps + 2 x mechanics + slack points + precision points + twist.
## Steps are the solution's counted verbs (everything but walking, jumping and
## waiting); slack is the Create budget left over at par (3 points at none
## spare, 2 at one, 1 at two, 0 when there is no budget or Create is off); precision is declared
## in the header (`window` in seconds, `angles` that work) because it is a
## property of the design, not of one replay.
func score(d: LevelData) -> Dictionary:
	var steps := 0
	for step: Array in d.solution:
		if not MOVE_VERBS.has(step[0]):
			steps += 1
	var mech := d.get_str("mechanics", "").split(" ", false).size()
	var budget := d.get_int("budget", -1)
	var par := d.get_int("par", 0)
	var slack_pts := 0
	# A budget of 0 is a room with no Create at all, not a tight budget.
	if budget > 0:
		slack_pts = clampi(3 - (budget - par), 0, 3)
	var prec := 0
	var window := d.get_float("window", -1.0)
	if window > 0.0:
		prec += 3 if window <= 0.4 else (2 if window <= 0.7 else 1)
	var angles := d.get_int("angles", -1)
	if angles > 0:
		prec += 2 if angles <= 2 else 1
	var twist := 2 if d.get_bool("twist", false) else 0
	return {"steps": steps, "mechanics": mech, "slack": slack_pts, "precision": prec,
		"twist": twist, "total": steps + 2 * mech + slack_pts + prec + twist}


func _difficulty(levels: Array[LevelData]) -> void:
	print("  %-20s tier  steps  mech  slack  prec  twist  SCORE" % "level")
	var tiers := {}
	for d in levels:
		var s := score(d)
		print("  %-20s  %2d   %4d  %4d  %5d  %4d  %5d  %5d" % [d.id, d.tier(), s.steps,
			s.mechanics, s.slack, s.precision, s.twist, s.total])
		if not tiers.has(d.tier()):
			tiers[d.tier()] = []
		tiers[d.tier()].append(s.total)
	var keys := tiers.keys()
	keys.sort()
	var last := -INF
	for t in keys:
		var sum := 0.0
		for v in tiers[t]:
			sum += v
		var avg: float = sum / float(tiers[t].size())
		if avg <= last:
			_bad("tier %d averages %.1f, not above the tier before it (%.1f)" % [t, avg, last])
		else:
			print("  PASS  tier %d average %.1f%s" % [t, avg,
				"" if last == -INF else " (above %.1f)" % last])
		last = avg
