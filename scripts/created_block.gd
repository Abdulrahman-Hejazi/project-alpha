extends RigidBody2D
## A block transmuted by the left hand. Thrown as a physics body, then frozen into
## permanent terrain on first solid impact — and destructible by the right hand.
##
## One exception: a block that lands in a balance pan stays an object, because
## the scale weighs what is in it and terrain does not weigh anything. See
## `_on_body_entered()`.

const FORM_SHEET := preload("res://assets/sprites/objects/created_form.png")
const WALL_TEX := preload("res://assets/sprites/objects/created_wall.png")
const DebrisScene := preload("res://scenes/fx_burst.tscn")

@export var max_health := 40.0

## Falling past this Y frees the block. A block thrown into a pit used to fall
## forever - the same leak enemies had before the kill plane, which simply did
## not cover blocks. Overwritten from the level's own bounds in _ready().
var fall_kill_y := 4000.0

## Whoever threw this. Ignored while in flight, otherwise the block registers a
## contact with its own thrower on frame one and freezes at their feet instead of
## arcing away - which reads as "placed" rather than "thrown". Other characters are
## handled by the in-flight collision layer instead (see created_block.tscn).
var thrower: Node2D = null

## Group for blocks resting in a balance pan, so one can recognise another
## without either of them knowing what a scale is.
const IN_PAN := "block_in_pan"

var landed := false
## Resting in a balance pan: still a body with weight, never frozen into
## terrain. Re-checked rather than latched: a block that bounces off a rim, or is
## knocked out of the tray, stops being in-pan once it has been clear of every
## pan for `LEAVE_PAN_FRAMES` and lands like any other block. See
## `_check_still_in_pan()`.
var in_pan := false
## How long a block has to be out of every pan before it stops being in one.
## A few frames rather than one so a block on the edge of a tipping tray, half in
## and half out of its load column, does not flicker between object and terrain.
const LEAVE_PAN_FRAMES := 6
## The player's collision layer, for the landing check in `_clear_of_player()`.
const PLAYER_LAYER := 2
var _frames_out_of_pan := 0
## Where the block was when it first touched something, for `_land()` to snap
## from. NAN until a contact happens.
var _contact_at := Vector2(NAN, NAN)
var _health := 0.0
var _form_time := 0.0
## The highest point (smallest y) of the flight, for `_clear_of_player()` to
## tell a block that came down on the player from one thrown down beside them.
var _highest_y := INF
var _age := 0.0
## Sliding down the thrower's ledge face toward a pan; see
## `_grazes_ledge_over_pan()`.
var _grazing := false
## Set by `_supported_beside_player()` when the aimed side has no surface to
## rest on but has room: the block falls that way instead of freezing.
var _drop_instead := false
## A block is let go at most once; its next contact lands it as usual (a second
## let-go would re-place it against the same ledge face every frame).
var _dropped := false

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	_health = max_health
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	if thrower:
		add_collision_exception_with(thrower)
	sprite.texture = FORM_SHEET
	sprite.hframes = 5
	sprite.frame = 0
	add_to_group("destructible")
	# Blocks are spawned at runtime by the player, so they can't be handed their
	# bounds the way the level's own nodes are - they ask the level instead.
	var level := get_tree().get_first_node_in_group("level")
	if level:
		fall_kill_y = level.kill_y
	_highest_y = global_position.y


func _process(delta: float) -> void:
	if _form_time < 0.0:
		return
	_form_time += delta
	var f := int(_form_time * 24.0)
	if f >= 5:
		_form_time = -1.0
		sprite.texture = WALL_TEX
		sprite.hframes = 1
		sprite.frame = 0
	else:
		sprite.frame = f


func _on_body_entered(body: Node) -> void:
	if landed or in_pan:
		return
	# A balance pan is the one surface a block does not set on. Freezing is what
	# makes a thrown block useful everywhere else - it becomes terrain you can
	# stand on - and it is exactly wrong here: terrain has no weight to put on a
	# scale, and a frozen block would hang in the air the moment the pan it was
	# sitting in moved out from under it. In a pan a block stays an object.
	if _landed_in_a_pan(body):
		_settle_in_pan.call_deferred()
		return
	if _grazes_ledge_over_pan(body):
		_grazing = true
		return
	landed = true
	# Physics state can't be changed inside a collision callback (the server is
	# mid-query-flush), so the actual freeze happens one deferred step later.
	# The block keeps flying until then, so the cell is decided from where it
	# was at the moment of contact rather than wherever the deferred freeze
	# finds it - and `_settle_cell()` makes sure that cell touches something.
	_contact_at = global_position
	_land.call_deferred()


## A steep throw off a ledge lip, down into a pan below, brushes the ledge's
## own face on the way. Freezing there stuck the block to the wall under the
## player's feet, and on L24 it caught most throws meant for the tray (tester
## recheck round 2: only aim 25 of 25-31 went in). So for the first moments of
## a throw, terrain right under the thrower is slid past when a pan is below:
## the block was going into the pan. Everywhere else a block freezes on
## contact as always - throwing one down beside your own ledge to make a step
## is a move the levels use.
func _grazes_ledge_over_pan(body: Node) -> bool:
	if not is_instance_valid(thrower) or _age > 0.6 or linear_velocity.y <= 0.0:
		return false
	if body.is_in_group(BalanceScale.PAN_GROUP) or body is RigidBody2D or body is CharacterBody2D:
		return false
	# Level tiles are a TileMapLayer, which is not a CollisionObject2D.
	if not (body is TileMapLayer or (body is CollisionObject2D and (body as CollisionObject2D).collision_layer & 1)):
		return false
	var feet := thrower.global_position
	if not (global_position.y > feet.y - 4.0 and absf(global_position.x - feet.x) < 24.0
			and global_position.y < feet.y + 48.0):
		return false
	for pan in get_tree().get_nodes_in_group(BalanceScale.PAN_GROUP):
		var p := (pan as Node2D).global_position
		if p.y > global_position.y and p.y < global_position.y + 96.0 				and absf(p.x - global_position.x) < 40.0:
			return true
	return false


## Is this contact a pan, or something already resting in one?
##
## The second half matters as much as the first. Four blocks go into a tray, and
## only the first of them touches the tray itself - without this the second one
## freezes on top of the first, becomes terrain, and the scale can neither move
## it nor weigh it.
##
## A crate riding a pan counts too, for the same reason: a block that froze on
## top of one became terrain overlapping it, and physics settled the overlap by
## pushing the crate down through the pan floor (tester MAJ-1, level 44).
func _landed_in_a_pan(body: Node) -> bool:
	if body.is_in_group(BalanceScale.PAN_GROUP) or body.is_in_group(IN_PAN):
		return true
	if body.is_in_group("crate"):
		for pan in get_tree().get_nodes_in_group(BalanceScale.PAN_GROUP):
			var column: Area2D = pan.get_node_or_null("Load")
			if column and column.overlaps_body(body):
				return true
	return false


## Come to rest in a pan: an object rather than terrain.
##
## Deferred, like `_land()`, because it changes collision state and the physics
## server is mid-flush inside the contact callback.
func _settle_in_pan() -> void:
	if in_pan or landed:
		return
	in_pan = true
	add_to_group(IN_PAN)
	# Join the landed-block layer without freezing. Blocks in flight share one
	# layer that nothing else collides with, so four of them dropped into a tray
	# would otherwise occupy the same space: this is what makes a loaded tray a
	# pile rather than one block wearing three others.
	collision_layer = 8
	if thrower:
		remove_collision_exception_with(thrower)
	# Into the pan means down, not across: a throw landing on the pile kept its
	# sideways speed and slid off the far side and out (tester recheck round 2:
	# L21's third block went in at 6 of 10 aims).
	linear_velocity.x = 0.0


## Leave the pan if this block is no longer in one.
##
## "In a pan" means inside a pan's `Load` column, the same test the scale weighs
## by, so a block is an object exactly while the scale can feel it. Once it is
## out it is an ordinary block again: resting on something, it lands where it
## is; still falling, it lands on its next contact through `_on_body_entered()`.
## Without this a missed throw that grazed a rim stayed loose litter for the
## rest of the level - unbuildable, unreliable to stand on, and weightless.
func _check_still_in_pan() -> void:
	for pan in get_tree().get_nodes_in_group(BalanceScale.PAN_GROUP):
		var column: Area2D = pan.get_node_or_null("Load")
		if column and column.overlaps_body(self):
			_frames_out_of_pan = 0
			return
	_frames_out_of_pan += 1
	if _frames_out_of_pan < LEAVE_PAN_FRAMES:
		return
	in_pan = false
	_frames_out_of_pan = 0
	remove_from_group(IN_PAN)
	for body in get_colliding_bodies():
		if not _landed_in_a_pan(body):
			landed = true
			_land()
			return


func _land() -> void:
	# Where it goes, worked out first: a steep throw off a ledge lip with nothing
	# to rest against on the aimed side is let go to fall that way rather than
	# frozen behind the player (tester recheck, levels 24 and 2).
	# A block already let go snaps from where it is: its contact is the ledge
	# corner beside the player, and snapping from there put it back on them.
	var at := global_position if is_nan(_contact_at.x) or _dropped else _contact_at
	_drop_instead = false
	var target := _clear_of_player(_clear_of_pans(_settle_cell(at)))
	if _drop_instead:
		_dropped = true
		landed = false
		_contact_at = Vector2(NAN, NAN)
		global_position = target
		# Away from the player as well as down, so it does not brush the edge
		# they stand on (a crate's side, say) and snap back onto them.
		linear_velocity = Vector2(signf(target.x - thrower.global_position.x) * 60.0, 40.0) 			if is_instance_valid(thrower) else Vector2(0.0, 40.0)
		return
	# Freeze rather than swapping node types: same effect, keeps the instance and
	# its signal connections alive, and it can still be disintegrated later.
	freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	freeze = true
	# Snap to the 16px grid so landed blocks line up with level geometry instead of
	# settling at whatever sub-pixel angle they hit at.
	rotation = 0.0
	# Join the landed-block layer: characters collide with terrain, not with
	# blocks still in the air.
	collision_layer = 8
	if thrower:
		remove_collision_exception_with(thrower)
	# origin is the block centre, so snap the centre onto tile centres - from
	# where it first touched, when that is known (see `_on_body_entered()`).
	global_position = target
	add_to_group("terrain")


## The cell a block freezes in: the nearest one to `at` that is free and that
## shares a face with something solid.
##
## Plain rounding to the nearest cell is right almost always, and it is tried
## first. It goes wrong when the contact is reported late: a block made against
## the end of a bridge spawns a few pixels inside it, is pushed out, and only
## reports the contact once it is clear - by then the nearest cell can be one
## further out, touching nothing. Frozen there it floated in mid-air (found on
## level 6; `qa_levels` pins the exact stance). So the snapped cell has to be
## supported, and when it is not, the nearest neighbouring cell that is wins.
func _settle_cell(at: Vector2) -> Vector2:
	var base := (at - Vector2(8, 8)).snapped(Vector2(16, 16)) + Vector2(8, 8)
	var options: Array[Vector2] = []
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			options.append(base + Vector2(dx, dy) * 16.0)
	options.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.distance_squared_to(at) < b.distance_squared_to(at))
	options.erase(base)
	options.push_front(base)
	for c in options:
		if not _cell_hits(c, Vector2(14, 14)) and (_cell_hits(c, Vector2(18, 12))
				or _cell_hits(c, Vector2(12, 18))):
			return c
	return base


## Whether a box of `size` centred on `c` overlaps terrain or a landed block.
func _cell_hits(c: Vector2, size: Vector2) -> bool:
	var probe := RectangleShape2D.new()
	probe.size = size
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = probe
	query.transform = Transform2D(0.0, c)
	query.collision_mask = 1 | 8
	query.exclude = [get_rid()]
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


## A snapped cell that does not overlap a balance pan.
##
## Snapping moves a block up to 8px, and a block that came to rest against the
## outside of a tray's rim gets snapped *into* the rim. Frozen there it is
## terrain inside the tray, under its floor, holding the tray up for good - the
## pan will not descend onto a block. So if the nearest cell overlaps a pan, the
## block takes the nearest neighbouring cell that does not. A pan is the only
## moving solid in the game, which is why only pans are checked: anything else
## the snap could push into was already overlapping before it moved.
func _clear_of_pans(cell_centre: Vector2) -> Vector2:
	var options: Array[Vector2] = [cell_centre]
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
		options.append(cell_centre + d * 16.0)
	options.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.distance_squared_to(global_position) < b.distance_squared_to(global_position))
	options.erase(cell_centre)
	options.push_front(cell_centre)
	var probe := RectangleShape2D.new()
	probe.size = Vector2(14, 14)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = probe
	query.collision_mask = 1
	var space := get_world_2d().direct_space_state
	for at in options:
		query.transform = Transform2D(0.0, at)
		var hits_pan := false
		for hit in space.intersect_shape(query, 8):
			if hit.collider.is_in_group(BalanceScale.PAN_GROUP):
				hits_pan = true
				break
		if not hits_pan:
			return at
	return cell_centre


## A snapped cell that is not inside the player.
##
## A block in flight does not collide with characters, so one thrown up comes
## straight back down through the player and lands in the cell they are
## standing in. Frozen there it is terrain overlapping a body, and physics
## ejected the player about 17px sideways - a visible teleport. Instead the
## block takes the first clear cell above them: they catch it, and it is a
## ceiling or a step rather than a shove. With no clear cell above (a low
## ceiling), it lands where it is and the old shove is the fallback.
func _clear_of_player(cell_centre: Vector2) -> Vector2:
	var probe := RectangleShape2D.new()
	probe.size = Vector2(14, 14)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = probe
	query.exclude = [get_rid()]
	var space := get_world_2d().direct_space_state
	query.transform = Transform2D(0.0, cell_centre)
	query.collision_mask = PLAYER_LAYER
	if space.intersect_shape(query, 1).is_empty():
		return cell_centre
	# Caught from above is only right for a block that came down from above.
	# One thrown steeply down off a ledge lip never rose past the player's
	# head; lifted over them it froze two cells up touching nothing (tester
	# MAJ-2, level 24). It goes against the nearest surface beside them.
	if is_instance_valid(thrower) and _highest_y > thrower.global_position.y - 20.0:
		var beside: Variant = _supported_beside_player(cell_centre)
		if beside != null:
			return beside
	# The player is 20px tall, so the cell above their feet can still hold
	# their head: up to three cells is enough to clear them.
	for step in range(1, 4):
		var at := cell_centre + Vector2.UP * 16.0 * step
		query.transform = Transform2D(0.0, at)
		query.collision_mask = collision_mask
		if not space.intersect_shape(query, 1).is_empty():
			return cell_centre
		query.collision_mask = PLAYER_LAYER
		if space.intersect_shape(query, 1).is_empty():
			return at
	return cell_centre


## The nearest cell around `cell_centre` that is free, clear of the player and
## shares a face with something solid; null when there is none.
func _supported_beside_player(cell_centre: Vector2) -> Variant:
	var from := global_position if is_nan(_contact_at.x) else _contact_at
	# Leaning the way it was thrown: a throw down-right ends up on the right.
	var aim: Variant = thrower.get("aim_dir")
	if aim is Vector2:
		from += aim * 12.0
	# Only the side it was thrown towards: a throw down-right never ends up on
	# the player's left (tester recheck: it settled behind them).
	var side := 0.0
	if aim is Vector2 and absf(aim.x) > 0.2:
		side = signf(aim.x)
	var px := thrower.global_position.x
	var options: Array[Vector2] = []
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var c := cell_centre + Vector2(dx, dy) * 16.0
			if (dx != 0 or dy != 0) and (side == 0.0 or (c.x - px) * side > -4.0):
				options.append(c)
	options.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.distance_squared_to(from) < b.distance_squared_to(from))
	var probe := RectangleShape2D.new()
	probe.size = Vector2(14, 14)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = probe
	query.collision_mask = PLAYER_LAYER
	var space := get_world_2d().direct_space_state
	for c in options:
		query.transform = Transform2D(0.0, c)
		if not space.intersect_shape(query, 1).is_empty():
			continue
		# Something under it, not just beside it: a block stuck to the face of
		# the lip the player stands on was in nobody's plan, and on L24 it
		# caught throws meant for the pan below (tester recheck round 2).
		if not _cell_hits(c, Vector2(14, 14)) and _cell_hits(c + Vector2(0, 9), Vector2(12, 4)):
			return c
	# Nothing to rest on that side: fall from the first free cell there.
	if side != 0.0 and not _dropped:
		for c in options:
			query.transform = Transform2D(0.0, c)
			if space.intersect_shape(query, 1).is_empty() and not _cell_hits(c, Vector2(14, 14)) 					and (c.x - px) * side > 8.0:
				_drop_instead = true
				return c
	return null


func disintegrate(amount: float) -> void:
	_health -= amount
	if _health > 0.0:
		# flash toward the beam's colour so chewing through a block reads clearly
		sprite.modulate = Color(0.6, 1.4, 1.5)
		return
	var fx := DebrisScene.instantiate()
	get_parent().add_child(fx)
	fx.global_position = global_position
	queue_free()


func _physics_process(_d: float) -> void:
	_age += _d
	if sprite.modulate != Color.WHITE:
		sprite.modulate = sprite.modulate.lerp(Color.WHITE, 0.25)
	# A block sliding down the thrower's ledge face toward a pan lands on the
	# first thing that is not that face (body_entered does not fire again for a
	# body it is still touching, so this checks every frame).
	if _grazing and not landed and not in_pan:
		for b in get_colliding_bodies():
			if _landed_in_a_pan(b):
				_grazing = false
				_settle_in_pan.call_deferred()
				break
			if not _grazes_ledge_over_pan(b) or linear_velocity.length() < 10.0:
				_grazing = false
				landed = true
				_contact_at = global_position
				_land.call_deferred()
				break
	if not landed and not in_pan:
		_highest_y = minf(_highest_y, global_position.y)
	if in_pan:
		_check_still_in_pan()
	# Not `landed`: a frozen block never moves, so only a falling one can leave.
	if not landed and global_position.y > fall_kill_y:
		queue_free()
