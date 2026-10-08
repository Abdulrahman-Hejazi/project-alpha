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
	label.visible = locked
	if locked:
		label.text = "%d left" % remaining if remaining > 0 else "sealed"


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
