extends RigidBody2D
## A block transmuted by the left hand. Thrown as a physics body, then frozen into
## permanent terrain on first solid impact — and destructible by the right hand.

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

var landed := false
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


func _on_body_entered(_body: Node) -> void:
	if landed:
		return
	landed = true
	# Physics state can't be changed inside a collision callback (the server is
	# mid-query-flush), so the actual freeze happens one deferred step later.
	_land.call_deferred()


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
	global_position = (global_position - Vector2(8, 8)).snapped(Vector2(16, 16)) + Vector2(8, 8)
	add_to_group("terrain")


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
	# Not `landed`: a frozen block never moves, so only a falling one can leave.
	if not landed and global_position.y > fall_kill_y:
		queue_free()
