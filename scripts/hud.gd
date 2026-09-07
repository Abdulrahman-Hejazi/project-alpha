extends CanvasLayer
## Player HUD. Lives inside player.tscn so every level gets it automatically
## and nothing has to be wired up per-scene.
##
## Three readouts: health, transmute energy (the Create limiter), and a boss bar
## that only appears when a level actually contains a boss.

@onready var fill: TextureProgressBar = $Root/HpFill
@onready var energy: TextureProgressBar = $Root/EnergyFill
@onready var icon_create: TextureRect = $Root/IconCreate
@onready var icon_disintegrate: TextureRect = $Root/IconDisintegrate
@onready var boss_root: Control = $Root/Boss
@onready var boss_fill: TextureProgressBar = $Root/Boss/Fill
@onready var boss_name: Label = $Root/Boss/Name

const DIM := Color(0.45, 0.45, 0.55, 1.0)
const DENIED := Color(0.851, 0.31, 0.239, 1.0)

var _player: Node = null
var _boss: Node = null


func _ready() -> void:
	add_to_group("hud")
	boss_root.visible = false
	_player = get_parent()
	if _player.has_signal("health_changed"):
		_player.health_changed.connect(_on_health_changed)
		_on_health_changed(_player.health, _player.max_health)
	if _player.has_signal("energy_changed"):
		_player.energy_changed.connect(_on_energy_changed)
		_on_energy_changed(_player.energy, _player.max_energy)


func _on_health_changed(current: float, maximum: float) -> void:
	fill.max_value = maximum
	fill.value = current


func _on_energy_changed(current: float, maximum: float) -> void:
	energy.max_value = maximum
	energy.value = current


# ------------------------------------------------------------------- boss ---

## Called by an enemy flagged `is_boss`. Only one boss bar is supported, which
## matches the design doc: level 5 is the single boss encounter.
func bind_boss(enemy: Node) -> void:
	_boss = enemy
	boss_root.visible = true
	boss_name.text = enemy.display_name if enemy.display_name != "" else "BOSS"
	boss_fill.max_value = 1.0
	boss_fill.value = 1.0
	if enemy.has_signal("health_ratio_changed"):
		enemy.health_ratio_changed.connect(_on_boss_ratio)
	enemy.tree_exited.connect(_on_boss_gone)


func _on_boss_ratio(ratio: float) -> void:
	boss_fill.value = ratio


func _on_boss_gone() -> void:
	_boss = null
	boss_root.visible = false


# ------------------------------------------------------------------ icons ---

func _process(_delta: float) -> void:
	if _player == null:
		return
	# The Create icon reads the energy pool: lit when a block is affordable, dim
	# while it recharges, red for a beat when a click was refused outright.
	if _player.create_denied():
		icon_create.modulate = DENIED
	else:
		icon_create.modulate = Color.WHITE if _player.can_create() else DIM
	icon_disintegrate.modulate = (Color.WHITE if Input.is_action_pressed("disintegrate")
		else DIM)
