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
## Create budget readout (D3). PLACEHOLDER ART: pips drawn in code.
var pips: BudgetPips = null
## Instant restart (D5), as a button because the game is heading to touch; the
## R key does the same. PLACEHOLDER ART: a plain themed button.
var restart_button: Button = null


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
	_build_budget()
	_build_restart()


func _build_budget() -> void:
	pips = BudgetPips.new()
	pips.name = "BudgetPips"
	pips.position = Vector2(44, 33)
	$Root.add_child(pips)
	if "create_budget" in _player:
		pips.budget = _player.create_budget
		pips.used = _player.creates_used
		_player.creates_changed.connect(func(u: int, b: int):
			pips.used = u
			pips.budget = b
			pips.queue_redraw())
	pips.visible = pips.budget >= 0


func _build_restart() -> void:
	restart_button = Button.new()
	restart_button.name = "Restart"
	restart_button.text = "R"
	restart_button.tooltip_text = "Restart the level (R)"
	# Never take keyboard focus: a focused button swallows Space, which is jump.
	restart_button.focus_mode = Control.FOCUS_NONE
	restart_button.anchor_left = 1.0
	restart_button.anchor_right = 1.0
	restart_button.offset_left = -22.0
	restart_button.offset_top = 6.0
	restart_button.offset_right = -6.0
	restart_button.offset_bottom = 22.0
	restart_button.pressed.connect(func(): GameFlow.restart_level())
	$Root.add_child(restart_button)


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
	# Lit only while the beam is really out: held, allowed in this level, and not
	# cancelled by the guard (BUG-08).
	var firing: bool = _player.beam_firing() if _player.has_method("beam_firing") 		else Input.is_action_pressed("disintegrate")
	icon_disintegrate.modulate = Color.WHITE if firing else DIM
	if "create_enabled" in _player:
		icon_create.visible = _player.create_enabled
		icon_disintegrate.visible = _player.beam_enabled
