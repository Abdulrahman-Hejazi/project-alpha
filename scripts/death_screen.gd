extends Control
## Shown when a run ends. Names the level that killed you and offers the two
## things worth doing about it.
##
## It used to time out back to the menu on its own, which meant a death cost you
## the trip through the menu and the level picker to get back to the same fight.
## Retry restarts the level directly; there are no checkpoints, so the level is
## the unit you replay.

## Input is ignored for this long, so a key still held from the moment of death
## doesn't pick an option for you.
const DEADZONE := 0.4

var _leaving := false
var _t := 0.0


func _ready() -> void:
	var how := "you fell in" if GameFlow.died_cause == "fall" else "you were killed in"
	$Panel/Where.text = "%s %s" % [how, GameFlow.level_name(GameFlow.died_on).to_lower()]
	$Panel/Buttons/Retry.pressed.connect(_retry)
	$Panel/Buttons/Menu.pressed.connect(_menu)
	# The deadzone has to hold for every input, not only Esc (BUG-04): a focused
	# Button takes ui_accept - Enter, and Space, which is also Jump - straight
	# away. So the buttons stay disabled, and unfocused, until it has passed.
	_set_live(false)


func _set_live(live: bool) -> void:
	for b in $Panel/Buttons.get_children():
		if b is Button:
			b.disabled = not live
	if live:
		$Panel/Buttons/Retry.grab_focus()


func _process(delta: float) -> void:
	var was_dead := _t < DEADZONE
	_t += delta
	if was_dead and _t >= DEADZONE:
		_set_live(true)
	# Fade the buttons in over the deadzone, so they aren't offered before they
	# will actually respond.
	$Panel/Buttons.modulate.a = clampf(_t / DEADZONE, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if _t < DEADZONE:
		return
	if event.is_action_pressed("ui_cancel"):
		_menu()


func _retry() -> void:
	if _leaving:
		return
	_leaving = true
	GameFlow.retry_level()


func _menu() -> void:
	if _leaving:
		return
	_leaving = true
	GameFlow.to_menu()
