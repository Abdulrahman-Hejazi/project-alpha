extends CanvasLayer
## Player HUD. Lives inside player.tscn so every level gets it automatically
## and nothing has to be wired up per-scene.

@onready var fill: TextureProgressBar = $Root/HpFill
@onready var icon_create: TextureRect = $Root/IconCreate
@onready var icon_disintegrate: TextureRect = $Root/IconDisintegrate

var _player: Node = null

const DIM := Color(0.45, 0.45, 0.55, 1.0)


func _ready() -> void:
	_player = get_parent()
	if _player.has_signal("health_changed"):
		_player.health_changed.connect(_on_health_changed)
		_on_health_changed(_player.health, _player.max_health)


func _on_health_changed(current: float, maximum: float) -> void:
	fill.max_value = maximum
	fill.value = current


func _process(_delta: float) -> void:
	if _player == null:
		return
	# Dim the Create icon while it's recharging; the beam icon lights while firing.
	icon_create.modulate = DIM if _player.create_cooldown_ratio() > 0.0 else Color.WHITE
	icon_disintegrate.modulate = (Color.WHITE if Input.is_action_pressed("disintegrate")
		else DIM)
