extends Control
## Shown after the last level, so a full clear ends with something rather than
## simply stopping.
##
## Finishing level 5 used to hand the player straight back to the main menu,
## which is indistinguishable from backing out of a level with Esc — the one
## moment the POC is built around read as a navigation event. This is the same
## shape as the death screen on purpose: a verdict, a line of context, and the
## two things worth doing next.

## Input is ignored for this long, so the key that opened the exit does not also
## pick an option here. Same reasoning as the death screen's deadzone.
const DEADZONE := 0.4

var _leaving := false
var _t := 0.0


func _ready() -> void:
	# From the player's records, not the catalogue (tester COS-1).
	var done := GameFlow.done_count()
	$Panel/Sub.text = ("all %d levels cleared" % done) if done == GameFlow.LEVELS.size() \
		else "%d of %d levels cleared" % [done, GameFlow.LEVELS.size()]
	$Panel/Buttons/Again.pressed.connect(_again)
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
		$Panel/Buttons/Menu.grab_focus()


func _process(delta: float) -> void:
	var was_dead := _t < DEADZONE
	_t += delta
	if was_dead and _t >= DEADZONE:
		_set_live(true)
	$Panel/Buttons.modulate.a = clampf(_t / DEADZONE, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if _t < DEADZONE:
		return
	if event.is_action_pressed("ui_cancel"):
		_menu()


func _again() -> void:
	if _leaving:
		return
	_leaving = true
	GameFlow.start_level(0)


func _menu() -> void:
	if _leaving:
		return
	_leaving = true
	GameFlow.to_menu()
