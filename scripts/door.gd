extends Area2D
class_name Door
## Level exit. Stays shut until the level's encounter is cleared, then advances
## on contact.
##
## It used to open unconditionally, which meant every level could be finished by
## running past the fight. The level owns the unlock (see level.gd); the door only
## owns how that reads on screen.

const DOOR_SHEET := preload("res://assets/sprites/objects/door.png")

const LOCKED_TINT := Color(0.45, 0.44, 0.55, 1.0)
const OPEN_TINT := Color(1, 1, 1, 1)

## Emitted before the scene changes, in case a level wants to react.
signal entered

@onready var sprite: Sprite2D = $Sprite
@onready var label: Label = $Hint

var locked := false
## Enemies still standing, for the hint over the door. Set by the level.
var remaining := 0: set = _set_remaining

var _used := false


func _ready() -> void:
	sprite.texture = DOOR_SHEET
	sprite.hframes = 2
	sprite.frame = 0
	body_entered.connect(_on_body_entered)
	_refresh()


func set_locked(value: bool) -> void:
	locked = value
	_refresh()


func _set_remaining(value: int) -> void:
	remaining = value
	if is_node_ready():
		_refresh()


func _refresh() -> void:
	sprite.modulate = LOCKED_TINT if locked else OPEN_TINT
	label.visible = locked
	if locked:
		label.text = "%d left" % remaining if remaining > 0 else "sealed"


func _on_body_entered(body: Node) -> void:
	if _used or not body.is_in_group("player"):
		return
	if locked:
		# Say why nothing happened, rather than silently ignoring the player.
		_nudge()
		return
	_used = true
	sprite.frame = 1
	entered.emit()
	GameFlow.next_level()


## A brief pulse on the sealed door, so walking into it reads as "locked" instead
## of "broken".
func _nudge() -> void:
	var tween := create_tween()
	tween.tween_property(sprite, "modulate", Color(0.851, 0.31, 0.239), 0.08)
	tween.tween_property(sprite, "modulate", LOCKED_TINT, 0.25)
