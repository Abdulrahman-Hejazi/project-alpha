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
	$Panel/Sub.text = "%d levels cleared" % GameFlow.LEVELS.size()
	$Panel/Buttons/Again.pressed.connect(_again)
	$Panel/Buttons/Menu.pressed.connect(_menu)
	$Panel/Buttons/Menu.grab_focus()


func _process(delta: float) -> void:
	_t += delta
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
