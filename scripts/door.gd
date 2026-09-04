extends Area2D
## Level exit. Lights up when the player is close, and advances on contact.

const DOOR_SHEET := preload("res://assets/sprites/objects/door.png")

## Emitted before the scene changes, in case a level wants to react.
signal entered

@onready var sprite: Sprite2D = $Sprite

var _used := false


func _ready() -> void:
	sprite.texture = DOOR_SHEET
	sprite.hframes = 2
	sprite.frame = 0
	body_entered.connect(_on_body_entered)
	body_exited.connect(func(_b): if not _used: sprite.frame = 0)


func _on_body_entered(body: Node) -> void:
	if _used or not body.is_in_group("player"):
		return
	_used = true
	sprite.frame = 1
	entered.emit()
	GameFlow.next_level()
