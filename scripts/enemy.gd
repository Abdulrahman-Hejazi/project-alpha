extends CharacterBody2D
class_name Enemy
## Two behaviours off one rig, per the design doc's enemy roster.
##
##   PASSIVE     - patrols its ledge, turns at walls and drop-offs, ignores you.
##                 Useful as a moving target for the beam.
##   AGGRESSIVE  - patrols until it sees you, then closes and attacks on a cooldown.
##
## Both are blocked by created walls (collision mask includes the block layer),
## which is the whole point of Create as a defensive tool.

enum Behavior { PASSIVE, AGGRESSIVE }
## How an aggressive enemy closes the fight. MELEE walks into contact range;
## RANGED holds its distance and shoots.
enum AttackStyle { MELEE, RANGED }

const SHEETS := {
	"human_melee": {
		"idle": preload("res://assets/sprites/enemies/human_melee_idle.png"),
		"run": preload("res://assets/sprites/enemies/human_melee_run.png"),
		"hurt": preload("res://assets/sprites/enemies/human_melee_hurt.png"),
		"attack": preload("res://assets/sprites/enemies/human_melee_cast.png"),
	},
	"human_ranged": {
		"idle": preload("res://assets/sprites/enemies/human_ranged_idle.png"),
		"run": preload("res://assets/sprites/enemies/human_ranged_run.png"),
		"hurt": preload("res://assets/sprites/enemies/human_ranged_hurt.png"),
		"attack": preload("res://assets/sprites/enemies/human_ranged_cast.png"),
	},
	"mage_fire": {
		"idle": preload("res://assets/sprites/enemies/mage_fire_idle.png"),
		"run": preload("res://assets/sprites/enemies/mage_fire_run.png"),
		"hurt": preload("res://assets/sprites/enemies/mage_fire_hurt.png"),
		"attack": preload("res://assets/sprites/enemies/mage_fire_cast.png"),
	},
}
const FRAMES := {"idle": 4, "run": 4, "hurt": 1, "attack": 3}
const FPS := {"idle": 6.0, "run": 10.0, "hurt": 1.0, "attack": 12.0}

const DebrisScene := preload("res://scenes/fx_burst.tscn")
const ProjectileScene := preload("res://scenes/projectile.tscn")
const MUZZLE_SHEET := preload("res://assets/sprites/projectiles/muzzle_flash.png")

const SHOTS := {
	"bullet": preload("res://assets/sprites/projectiles/bullet.png"),
	"orb_fire": preload("res://assets/sprites/projectiles/orb_fire.png"),
	"orb_water": preload("res://assets/sprites/projectiles/orb_water.png"),
	"orb_earth": preload("res://assets/sprites/projectiles/orb_earth.png"),
	"orb_wind": preload("res://assets/sprites/projectiles/orb_wind.png"),
}
const SHOT_FRAMES := {"bullet": 2, "orb_fire": 4, "orb_water": 4, "orb_earth": 4, "orb_wind": 4}

@export var behavior: Behavior = Behavior.PASSIVE
@export_enum("human_melee", "human_ranged", "mage_fire") var sprite_set := "human_melee"
@export var max_health := 60.0
@export var patrol_speed := 30.0
@export var chase_speed := 70.0
@export var detect_range := 130.0
@export var attack_style: AttackStyle = AttackStyle.MELEE
@export var attack_range := 22.0
@export_group("Ranged")
@export_enum("bullet", "orb_fire", "orb_water", "orb_earth", "orb_wind") var shot := "bullet"
## The gap a ranged enemy tries to hold. It advances when further than this and
## backs off inside 60% of it, so it stays shootable but keeps pressure on.
@export var preferred_range := 110.0
@export var projectile_speed := 165.0
@export var projectile_damage := 8.0
@export var aim_height := -12.0
@export var attack_damage := 12.0
@export var attack_cooldown := 1.1
@export var gravity := 900.0
## Falling past this Y removes the enemy. Without it a knocked-off or pit-chasing
## enemy falls forever: still alive, still in the enemy group, leaking for the
## whole session. The level overwrites this from its own bounds.
@export var fall_kill_y := 400.0
## Hide the health bar while the enemy is untouched, so a quiet patrol isn't
## cluttered with full bars. Off by default: seeing every enemy's health is more
## useful than a clean screen while the POC is being tuned.
@export var hide_health_when_full := false

signal killed

@onready var sprite: Sprite2D = $Sprite
@onready var floor_probe: RayCast2D = $FloorProbe
@onready var health_bar: Node2D = $HealthBar
@onready var bar_fill: Sprite2D = $HealthBar/BarFill

var _health := 0.0
var _dir := 1
var _anim := ""
var _anim_time := 0.0
var _attack_cd := 0.0
var _attack_hold := 0.0
var _hurt_flash := 0.0


func _ready() -> void:
	_health = max_health
	add_to_group("enemy")
	add_to_group("destructible")
	_set_anim("idle")
	_update_health_bar()


func _physics_process(delta: float) -> void:
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_attack_hold = maxf(0.0, _attack_hold - delta)

	if not is_on_floor():
		velocity.y += gravity * delta

	if global_position.y > fall_kill_y:
		_fall_out()
		return

	var player := get_tree().get_first_node_in_group("player") as Node2D
	var chasing := false
	if behavior == Behavior.AGGRESSIVE and player:
		var to_player := player.global_position - global_position
		if to_player.length() < detect_range:
			chasing = true
			_dir = 1 if to_player.x > 0.0 else -1
			var gap := absf(to_player.x)
			if attack_style == AttackStyle.RANGED:
				# hold the line: advance if too far, retreat if crowded
				if gap > preferred_range:
					_walk(_dir, chase_speed)
				elif gap < preferred_range * 0.6:
					_walk(-_dir, chase_speed)
				else:
					velocity.x = 0.0
				_try_shoot(player)
			elif gap <= attack_range:
				velocity.x = 0.0
				_try_attack(player)
			else:
				_walk(_dir, chase_speed)

	if not chasing:
		_patrol()

	move_and_slide()
	_update_anim(delta)


## Is there ground under the next step in `dir`?
func _floor_ahead(dir: int) -> bool:
	floor_probe.position.x = float(dir) * 9.0
	floor_probe.force_raycast_update()
	return floor_probe.is_colliding()


## Walk, but never off a ledge. Chasing used to bypass this check entirely, so an
## aggressive enemy would beeline over the edge of a pit.
func _walk(dir: int, speed: float) -> void:
	if is_on_floor() and not _floor_ahead(dir):
		velocity.x = 0.0
	else:
		velocity.x = float(dir) * speed


func _patrol() -> void:
	# Turn at a wall, or at the edge of the ledge we're standing on.
	if is_on_wall() or (is_on_floor() and not _floor_ahead(_dir)):
		_dir = -_dir
	velocity.x = float(_dir) * patrol_speed


func _try_attack(player: Node) -> void:
	if _attack_cd > 0.0:
		return
	_attack_cd = attack_cooldown
	_attack_hold = 0.25
	if player.has_method("take_damage"):
		player.take_damage(attack_damage)


func _try_shoot(player: Node2D) -> void:
	if _attack_cd > 0.0:
		return
	_attack_cd = attack_cooldown
	_attack_hold = 0.25

	var muzzle := global_position + Vector2(float(_dir) * 10.0, aim_height)
	var target := player.global_position + Vector2(0, aim_height)
	var dir := (target - muzzle).normalized()

	var shot_node: Area2D = ProjectileScene.instantiate()
	shot_node.configure(SHOTS[shot], SHOT_FRAMES[shot], dir,
		projectile_damage, projectile_speed)
	shot_node.global_position = muzzle
	get_parent().add_child(shot_node)

	var flash := DebrisScene.instantiate()
	flash.texture = MUZZLE_SHEET
	flash.hframes = 2
	flash.global_position = muzzle
	get_parent().add_child(flash)


# ------------------------------------------------------------------ damage ---

func disintegrate(amount: float) -> void:
	_health -= amount
	_hurt_flash = 0.12
	_update_health_bar()
	if _health <= 0.0:
		var fx := DebrisScene.instantiate()
		get_parent().add_child(fx)
		fx.global_position = global_position + Vector2(0, -12)
		killed.emit()
		queue_free()


func _update_health_bar() -> void:
	var ratio := clampf(_health / max_health, 0.0, 1.0)
	# Clip the fill by its region rather than scaling it: scaling a 3px-tall
	# sprite by a fraction smears the pixels.
	bar_fill.region_rect.size.x = roundf(16.0 * ratio)
	bar_fill.visible = ratio > 0.0
	health_bar.visible = not (hide_health_when_full and is_equal_approx(ratio, 1.0))


## Fell out of the level. No debris burst: nothing was disintegrated, the enemy
## just left the playfield.
func _fall_out() -> void:
	killed.emit()
	queue_free()


# --------------------------------------------------------------- animation ---

func _set_anim(name: String) -> void:
	if _anim == name:
		return
	_anim = name
	_anim_time = 0.0
	sprite.texture = SHEETS[sprite_set][name]
	sprite.hframes = FRAMES[name]
	sprite.frame = 0


func _update_anim(delta: float) -> void:
	if _attack_hold > 0.0:
		_set_anim("attack")
	elif absf(velocity.x) > 5.0:
		_set_anim("run")
	else:
		_set_anim("idle")

	_anim_time += delta
	sprite.frame = int(_anim_time * float(FPS[_anim])) % int(FRAMES[_anim])
	sprite.flip_h = _dir < 0
	health_bar.scale.x = 1.0  # never inherit the sprite flip

	if _hurt_flash > 0.0:
		_hurt_flash -= delta
		sprite.modulate = Color(0.6, 1.4, 1.5)
	else:
		sprite.modulate = Color.WHITE
