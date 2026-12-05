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

## How long the player has to stand at an open door, walled off from it by
## their own block, before the hint says so.
const BLOCKED_HINT_DELAY := 0.6
## How close counts as "at the door": four tiles either side, same floor.
const BLOCKED_REACH := Vector2(64, 24)
var _blocked_for := 0.0


func _ready() -> void:
	sprite.texture = DOOR_SHEET
	sprite.hframes = 2
	sprite.frame = 0
	body_entered.connect(_on_body_entered)
	_refresh()


func set_locked(value: bool) -> void:
	locked = value
	_refresh()
	if not locked:
		# `body_entered` only fires on a crossing, so a door that unlocks with the
		# player already standing in it would sit open and inert until they
		# stepped out and walked back in. Enemies patrol onto the door tile -
		# level 2's GunnerFar starts two tiles away and walks onto it - so
		# clearing the room from inside the doorway is the likely case, not an
		# edge one.
		#
		# Deferred: overlap data is only valid after a physics step, and the
		# unlock can arrive mid-callback while the tree is still processing.
		_admit_whoever_is_already_here.call_deferred()


## Re-check the doorway after an unlock, for the player who never had to enter.
func _admit_whoever_is_already_here() -> void:
	if _used or locked or not is_inside_tree():
		return
	for body in get_overlapping_bodies():
		if body.is_in_group("player"):
			_on_body_entered(body)
			return


func _set_remaining(value: int) -> void:
	remaining = value
	if is_node_ready():
		_refresh()


func _refresh() -> void:
	sprite.modulate = LOCKED_TINT if locked else OPEN_TINT
	label.visible = locked or _blocked_for >= BLOCKED_HINT_DELAY
	if locked:
		label.text = "%d left" % remaining if remaining > 0 else "sealed"
	elif label.visible:
		label.text = "your block is
in the way"


## Created blocks can seal an open exit, and that is kept on purpose - walling
## yourself in and cutting your way out is a puzzle, and the beam is free, so
## it is never a soft-lock. What it was not is readable: two blocks in a
## doorway stop the player 13px short of an exit they can see is open. So a
## player standing at an open door with one of their own blocks between them
## and it is told what is in the way.
func _physics_process(delta: float) -> void:
	if locked or _used:
		return
	var was_showing := _blocked_for >= BLOCKED_HINT_DELAY
	_blocked_for = _blocked_for + delta if _own_block_in_the_way() else 0.0
	if (_blocked_for >= BLOCKED_HINT_DELAY) != was_showing:
		_refresh()


func _own_block_in_the_way() -> bool:
	var player := get_tree().get_first_node_in_group("player") as CharacterBody2D
	if player == null or not player.is_on_floor():
		return false
	var offset := (player.global_position - global_position).abs()
	if offset.x > BLOCKED_REACH.x or offset.y > BLOCKED_REACH.y:
		return false
	var from := player.global_position + Vector2(0, -10)
	var ray := PhysicsRayQueryParameters2D.create(
		from, global_position + Vector2(0, -10), 9, [player.get_rid()])
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and hit.collider.get("thrower") == player


func _on_body_entered(body: Node) -> void:
	if _used or not body.is_in_group("player"):
		return
	# A player who died this frame is still a body in the "player" group, and
	# still overlapping. Advancing the level for them raced the death screen:
	# whichever scene change was queued second won, so dying on the threshold
	# either dropped you into level 1 or skipped you into a level you had never
	# played. Death wins the tie; the exit is for the living.
	if body.has_method("is_dead") and body.is_dead():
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
