extends Control
## Shown when a run ends. Names the level that killed you, then hands back to the
## menu - either on its own after a beat, or immediately on any input.

const HOLD := 2.6

var _leaving := false
var _t := 0.0


func _ready() -> void:
	var how := "you fell in" if GameFlow.died_cause == "fall" else "you were killed in"
	$Panel/Where.text = "%s %s" % [how, GameFlow.level_name(GameFlow.died_on).to_lower()]


func _process(delta: float) -> void:
	_t += delta
	# fade the prompt in only once leaving is actually possible, so the player
	# isn't told to press something that does nothing yet
	$Panel/Prompt.modulate.a = clampf((_t - 0.6) * 2.0, 0.0, 1.0)
	if _t >= HOLD:
		_leave()


func _unhandled_input(event: InputEvent) -> void:
	if _t < 0.6:
		return
	if event is InputEventKey and event.pressed:
		_leave()
	elif event is InputEventMouseButton and event.pressed:
		_leave()


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	GameFlow.to_menu()
