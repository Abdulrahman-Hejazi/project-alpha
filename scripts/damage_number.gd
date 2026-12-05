extends Node2D
class_name DamageNumber
## A short-lived floating number. Spawned wherever damage lands, so hits read as
## a quantity instead of just a flash: the beam's DPS, an enemy's shot, a mage's
## heavy orb all now say how much they actually took off.
##
## Spawn through `DamageNumber.spawn()` rather than instancing by hand - it wants
## a parent that outlives the thing being damaged (an enemy frees itself on the
## killing blow, which would take its own number with it).

## Loaded lazily rather than preloaded: the scene it points at preloads this
## script back, and a preload cycle between the two fails to resolve.
static var _scene: PackedScene

const RISE := 22.0    ## px travelled upward over the lifetime
const LIFETIME := 0.7
const DRIFT := 9.0    ## horizontal spread, so stacked hits don't overlap exactly

@export var color := Color(0.851, 0.835, 0.906)

var _amount := 0.0
## A word instead of a number, for `spawn_text()`.
var _text := ""
var _t := 0.0
var _drift := 0.0

@onready var label: Label = $Label


## Pop a number at `world_pos`. `host` only needs to be a node in the level; the
## number reparents nothing and cleans itself up.
static func spawn(host: Node, world_pos: Vector2, amount: float,
		tint: Color = Color(0.851, 0.835, 0.906)) -> void:
	if host == null or not host.is_inside_tree():
		return
	# Parented to the level rather than to the thing that was hit: an enemy frees
	# itself on the killing blow, which would take its own number with it.
	var level := host.get_tree().current_scene
	if level == null:
		return
	if _scene == null:
		_scene = load("res://scenes/damage_number.tscn")
	var n: DamageNumber = _scene.instantiate()
	n._amount = amount
	n.color = tint
	level.add_child(n)
	# After add_child: global_position is only meaningful once it has a parent.
	n.global_position = world_pos


## A short word that floats off like a number: why a cast was refused, say
## (tester MIN-3). Same look and life, so it reads as part of the same system.
static func spawn_text(host: Node, world_pos: Vector2, text: String,
		tint: Color = Color(0.851, 0.31, 0.239)) -> void:
	if host == null or not host.is_inside_tree():
		return
	var level := host.get_tree().current_scene
	if level == null:
		return
	if _scene == null:
		_scene = load("res://scenes/damage_number.tscn")
	var n: DamageNumber = _scene.instantiate()
	n._text = text
	n.color = tint
	level.add_child(n)
	n.global_position = world_pos


func _ready() -> void:
	# Round for display only: fractional beam ticks are an implementation detail,
	# and "7" reads at 480x270 where "6.8" does not.
	label.text = _text if _text != "" else str(maxi(1, int(roundf(_amount))))
	label.add_theme_color_override("font_color", color)
	# Centre the label on the hit point. Deferred so the label has measured itself.
	_centre.call_deferred()
	_drift = 0.0 if _text != "" else randf_range(-DRIFT, DRIFT)


func _centre() -> void:
	label.position = -label.size * 0.5


func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFETIME:
		queue_free()
		return
	var k := _t / LIFETIME
	# Ease out: the number pops away from the hit, then hangs while it fades.
	position.y -= RISE * (1.0 - k) * delta / LIFETIME * 2.0
	position.x += _drift * delta
	modulate.a = 1.0 if k < 0.6 else 1.0 - (k - 0.6) / 0.4
