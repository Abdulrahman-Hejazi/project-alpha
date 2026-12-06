extends Level
class_name PuzzleLevel
## A catalogue level, built at runtime from its `.lvl` file (see LevelData).
##
## Everything the base `Level` already does from data is reused rather than
## re-implemented: the map's stone becomes `solid_rects`, cracked walls become
## `breakable_rects`, loose blocks become `target_cells`, and `Level._ready()`
## paints, fences, measures and bounds the room exactly as it does for the
## sandbox. What this adds is the rest of the legend - player, door, crates,
## cannons, scales, shards, the hidden room, hint labels - and the per-level
## rules from the header (Create budget, block cap, energy, ability switches).

const PlayerScene := preload("res://scenes/player.tscn")
const DoorScene := preload("res://scenes/door.tscn")
const CrateScene := preload("res://scenes/crate.tscn")
const CannonScene := preload("res://scenes/cannon.tscn")
const ScaleScene := preload("res://scenes/scale.tscn")
const ShardScene := preload("res://scenes/shard.tscn")
const HiddenRoomScene := preload("res://scenes/hidden_room.tscn")
const HINT_COLOUR := Color(0.604, 0.592, 0.722, 1)

## Set by GameFlow just before it changes to this scene; read once on _ready.
static var pending := ""

## The file this level is built from. Empty means "take `pending`".
@export_file("*.lvl") var data_path := ""

var data: LevelData = null


## A level ready to add to the tree, for the dev suites.
static func make(path: String) -> PuzzleLevel:
	var lv: PuzzleLevel = load("res://scenes/puzzle_level.tscn").instantiate()
	lv.data_path = path
	return lv


func _ready() -> void:
	if data_path == "":
		data_path = pending
	if data_path == "":
		# Opened on its own (check_project instantiates every scene): an empty
		# room is the honest result.
		super._ready()
		return
	data = LevelData.load_file(data_path)
	for e in data.errors:
		push_error("%s: %s" % [data_path, e])
	name = data.id
	door_needs_clear = false
	ceiling_headroom = data.get_int("headroom", 2)
	_fill_rect_lists()
	_add_player()
	super._ready()
	_name_cells()
	_add_objects()
	_add_hints()
	_start_lost_watch()


## Give the walls and loose blocks Level painted from the rect lists names that
## say where they are (`Wall_16_7`, `Block_10_8`), so a stored solution can name
## the thing it is cutting.
func _name_cells() -> void:
	for c in get_children():
		if c is BreakableWall:
			var cell := Level.cell_of(c.position)
			c.name = "Wall_%d_%d" % [cell.x, cell.y]
		elif c is RigidBody2D and c.get("thrower") == null and c.scene_file_path.ends_with("created_block.tscn"):
			var cell := Level.cell_of(c.position)
			c.name = "Block_%d_%d" % [cell.x, cell.y]


func _fill_rect_lists() -> void:
	solid_rects.clear()
	breakable_rects.clear()
	target_cells.clear()
	for c in data.cells_of("#"):
		solid_rects.append(Rect2i(c, Vector2i.ONE))
	for c in data.cells_of("%"):
		breakable_rects.append(Rect2i(c, Vector2i.ONE))
	for c in data.cells_of("b"):
		target_cells.append(c)


static func feet(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * 16 + 8, (cell.y + 1) * 16)


static func centre(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * 16 + 8, cell.y * 16 + 8)


## The player goes in before `Level._ready()`, which hands it the kill plane and
## clamps its camera.
func _add_player() -> void:
	var p := PlayerScene.instantiate()
	p.name = "Player"
	p.position = feet(data.cells_of("@")[0])
	p.create_budget = data.get_int("budget", -1)
	p.max_created_blocks = data.get_int("cap", p.max_created_blocks)
	p.start_energy = data.get_float("start_energy", -1.0)
	if data.header.has("regen"):
		p.energy_regen = 0.0 if data.get_str("regen") == "off" else data.get_float("regen")
	p.create_enabled = data.get_bool("create", true)
	p.beam_enabled = data.get_bool("beam", true)
	add_child(p)


func _add_objects() -> void:
	var door := DoorScene.instantiate()
	door.name = "Door"
	door.position = feet(data.cells_of("D")[0])
	add_child(door)

	var n := 0
	for c in data.cells_of("K"):
		n += 1
		var k := CrateScene.instantiate()
		k.name = "Crate%d" % n
		k.position = centre(c)
		add_child(k)

	n = 0
	for c in data.cells_of("N"):
		n += 1
		var prm := data.params("N%d" % n)
		var cn := CannonScene.instantiate()
		cn.name = "Cannon%d" % n
		cn.position = centre(c)
		cn.aim_degrees = float(prm.get("aim", 180))
		cn.fire_interval = float(prm.get("interval", 2.0))
		cn.phase = float(prm.get("phase", 0.0))
		cn.projectile_gravity = float(prm.get("gravity", 0.0))
		cn.projectile_speed = float(prm.get("speed", 150.0))
		cn.projectile_damage = float(prm.get("damage", 10.0))
		cn.projectile_lifetime = float(prm.get("life", 3.0))
		cn.projectile_parryable = int(prm.get("heavy", 0)) == 0
		# `hp`: a cannon a level needs to keep (one you must parry, say) can be
		# made too tough to break by accident.
		if prm.has("hp"):
			cn.max_health = float(prm.hp)
		add_child(cn)

	n = 0
	for c in data.cells_of("S"):
		n += 1
		var prm := data.params("S%d" % n)
		var s := ScaleScene.instantiate()
		s.name = "Scale%d" % n
		s.position = feet(c)
		s.travel = float(prm.get("travel", 32.0))
		s.full_tilt_load = float(prm.get("full_tilt", 3.0))
		# `span`: how far each pan sits from the post (64 in the scene). Closer
		# pans can be loaded by a throw from the other pan - at 64 they are out
		# of throwing range, which is half of what BUG-05 was.
		if prm.has("span"):
			var span := float(prm.span)
			s.get_node("PanLeft").position.x = -span
			s.get_node("PanRight").position.x = span
		add_child(s)
		if prm.has("load_height"):
			_set_load_height(s, float(prm.load_height))

	_add_plates_and_gates()
	_add_ropes()

	n = 0
	for c in data.cells_of("*"):
		n += 1
		var sh := ShardScene.instantiate()
		sh.name = "Shard%d" % n
		sh.position = centre(c)
		add_child(sh)

	var hidden := data.cells_of("h")
	if not hidden.is_empty():
		var lo := hidden[0]
		var hi := hidden[0]
		for c in hidden:
			lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
			hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
		var room := HiddenRoomScene.instantiate()
		room.name = "HiddenRoom"
		room.position = Vector2(lo * 16)
		room.size = hi - lo + Vector2i.ONE
		add_child(room)


## Gates are the vertical runs of `|` in the map, numbered in reading order of
## their top cell (`Gate1`, ...). Plates (`P`) and crystals (`X`) are numbered
## the same way, each naming the gates it drives: `P1 gate=2 need=1 hold=0`,
## `X1 gate=1 invert=true lit=false once=false` (`gate=1,2` for more than one; it defaults
## to the gate with the source's own number). A gate is open while any of its
## sources is active.
func _add_plates_and_gates() -> void:
	var bars := {}
	for c in data.cells_of("|"):
		bars[c] = true
	var gates: Array[Gate] = []
	for c in data.cells_of("|"):
		if bars.has(c + Vector2i.UP):
			continue  # not the top of its run
		var g := Gate.new()
		g.name = "Gate%d" % (gates.size() + 1)
		g.position = Vector2(c * 16)
		var k := 1
		while bars.has(c + Vector2i(0, k)):
			k += 1
		g.tiles = k
		add_child(g)
		gates.append(g)
	var n := 0
	for c in data.cells_of("X"):
		n += 1
		var prm := data.params("X%d" % n)
		var x := Crystal.new()
		x.name = "Crystal%d" % n
		x.position = centre(c)
		x.invert = String(prm.get("invert", "false")) == "true"
		x.lit = String(prm.get("lit", "false")) == "true"
		x.once = String(prm.get("once", "false")) == "true"
		add_child(x)
		_link(x, String(prm.get("gate", str(n))), gates, "Crystal%d" % n)
	n = 0
	for c in data.cells_of("P"):
		n += 1
		var prm := data.params("P%d" % n)
		var p := PressurePlate.new()
		p.name = "Plate%d" % n
		p.position = feet(c)
		p.need = float(prm.get("need", 1.0))
		p.hold = float(prm.get("hold", 0.0))
		add_child(p)
		_link(p, String(prm.get("gate", str(n))), gates, "Plate%d" % n)
	# With more than one gate, each is marked and so is whatever drives it.
	if gates.size() > 1:
		for i in gates.size():
			gates[i].mark = i + 1
		for c in get_children():
			if c is Gate or c is PressurePlate or c is Crystal:
				c.queue_redraw()


## Make `source` (a plate or a crystal: anything with `is_active()`) drive the
## gates named in `names` ("1" or "1,2").
func _link(source: Node, names: String, gates: Array[Gate], label: String) -> void:
	for s in names.split(",", false):
		var i := int(s) - 1
		if i >= 0 and i < gates.size():
			if "gates" in source:
				source.gates.append(gates[i])
			gates[i].plates.append(source)
		else:
			push_error("%s: %s names gate %s, which the map does not have" % [data_path, label, s])


## Ropes are `R` cells: an anchor that holds the first crate straight below it
## (`Crate3` and so on, numbered with the other crates). Added after the crates.
func _add_ropes() -> void:
	for c in data.cells_of("R"):
		var below := c + Vector2i.DOWN
		while below.y < data.height() and data.char_at(below) in [".", "~", "R"]:
			below += Vector2i.DOWN
		var crate: Node = null
		if data.char_at(below) == "K":
			for k in get_children():
				if k is Crate and Level.cell_of(k.position) == below:
					crate = k
		var r := Rope.new()
		r.name = "Rope_%d_%d" % [c.x, c.y]
		r.position = Vector2(c.x * 16 + 8, c.y * 16)
		r.length = float((below.y - c.y) * 16)
		r.crate = crate
		add_child(r)
		if crate == null:
			push_error("%s: the rope at %s holds no crate" % [data_path, c])


## Shorten a scale's weighing column. The default (96px, six tiles) is tall
## enough for a stack of blocks, and also tall enough to weigh a crate resting on
## a shelf above the pan; a level that hangs weight over a pan sets this so only
## what is in the tray counts. The shape is shared between instances, so it is
## duplicated rather than edited.
func _set_load_height(s: Node, h: float) -> void:
	for pan_name in ["PanLeft", "PanRight"]:
		var col: CollisionShape2D = s.get_node("%s/Load/Collision" % pan_name)
		var shape := (col.shape as RectangleShape2D).duplicate() as RectangleShape2D
		shape.size.y = h
		col.shape = shape
		# The column stands on the tray floor (top at +3), as the default one does.
		col.position.y = 3.0 - h / 2.0


func _add_hints() -> void:
	var holder := Node2D.new()
	holder.name = "Hints"
	add_child(holder)
	var i := 0
	for h: Dictionary in data.hints:
		i += 1
		var l := Label.new()
		l.name = "Hint%d" % i
		l.position = Vector2(h.cell * 16)
		l.add_theme_color_override("font_color", HINT_COLOUR)
		l.add_theme_font_size_override("font_size", 8)
		# `{keyboard|gamepad|touch}` groups follow the input in use, live.
		InputMode.bind(l, h.text)
		holder.add_child(l)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		GameFlow.restart_level()
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)


## A puzzle level is left for the picker, where the next choice is made
## (tester MIN-6: Esc used to go to the main menu, one more screen away).
func _leave() -> void:
	GameFlow.to_level_select()


# ------------------------------------------------------- lost for good ---

## Some mistakes leave a level that cannot be finished, and nothing used to say
## so (tester MIN-1). The level watches for the ones it can be sure of and
## shows one line: what happened, and that R restarts. Only certain losses -
## a crate that was pushed off its plate can be pushed back, so that is not one.
var _lost_label: Label = null
var _had_cannons := false
var _rope_crates: Array = []


func _start_lost_watch() -> void:
	for c in get_children():
		if c is Cannon:
			_had_cannons = true
		elif c is Rope and c.crate != null:
			_rope_crates.append(weakref(c.crate))
	var timer := Timer.new()
	timer.name = "LostWatch"
	timer.wait_time = 0.25
	timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	timer.timeout.connect(_check_lost)
	add_child(timer)
	timer.start()


## Why the level can no longer be finished, or "" while it still can.
func lost_reason() -> String:
	var crystals: Array = []
	var ropes: Array = []
	var cannons := 0
	for c in get_children():
		if c is Crystal:
			crystals.append(c)
		elif c is Rope:
			ropes.append(c)
		elif c is Cannon:
			cannons += 1
	# A `once` crystal that must not be lit, lit: its gates are shut for good.
	for c: Crystal in crystals:
		if c.once and c.invert and c.lit:
			return "that crystal stays lit for good"
	# A rope's crate is the point of the rope; once it is gone it is gone.
	for w: WeakRef in _rope_crates:
		var crate: Object = w.get_ref()
		if crate == null or not is_instance_valid(crate):
			return "the crate is gone"
	# With no beam of your own, the gun's shots are the only beam. Gone with a
	# rope still hanging or a crystal still dark, nothing can finish the job.
	var player := get_node_or_null("Player")
	if player and not player.beam_enabled and _had_cannons and cannons == 0:
		for r: Rope in ropes:
			if not r.is_cut():
				return "the gun is gone and the rope still holds"
		for c: Crystal in crystals:
			if not c.invert and not c.lit:
				return "the gun is gone and the crystal is still dark"
	return ""


func _check_lost() -> void:
	if _lost_label != null:
		return
	var why := lost_reason()
	if why == "":
		return
	var layer := CanvasLayer.new()
	layer.name = "LostBanner"
	layer.layer = 5
	_lost_label = Label.new()
	_lost_label.name = "Lost"
	_lost_label.text = "%s.
this can't be finished now - R (pad: Back) restarts" % why
	_lost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lost_label.add_theme_font_size_override("font_size", 8)
	_lost_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	_lost_label.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.1))
	_lost_label.add_theme_constant_override("outline_size", 3)
	_lost_label.anchor_left = 0.0
	_lost_label.anchor_right = 1.0
	_lost_label.offset_top = 44.0
	layer.add_child(_lost_label)
	add_child(layer)
