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
var _frames_out_of_pan := 0
var _health := 0.0
var _form_time := 0.0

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
	landed = true
	# Physics state can't be changed inside a collision callback (the server is
	# mid-query-flush), so the actual freeze happens one deferred step later.
	_land.call_deferred()


## Is this contact a pan, or something already resting in one?
##
## The second half matters as much as the first. Four blocks go into a tray, and
## only the first of them touches the tray itself - without this the second one
## freezes on top of the first, becomes terrain, and the scale can neither move
## it nor weigh it.
func _landed_in_a_pan(body: Node) -> bool:
	return body.is_in_group(BalanceScale.PAN_GROUP) or body.is_in_group(IN_PAN)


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
	# origin is the block centre, so snap the centre onto tile centres
	global_position = _clear_of_pans(
		(global_position - Vector2(8, 8)).snapped(Vector2(16, 16)) + Vector2(8, 8))
	add_to_group("terrain")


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
	if sprite.modulate != Color.WHITE:
		sprite.modulate = sprite.modulate.lerp(Color.WHITE, 0.25)
	if in_pan:
		_check_still_in_pan()
	# Not `landed`: a frozen block never moves, so only a falling one can leave.
	if not landed and global_position.y > fall_kill_y:
		queue_free()
