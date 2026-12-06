extends CanvasLayer
## The sandbox's own overlay: a reset button, and a legend of what is where.
##
## Reset exists because prototyping a physics idea means running it, watching it
## fall apart, and running it again. Created blocks are permanent and cost about
## 0.6s of beam each to remove, so without this an experiment has to be
## un-built by hand before the next one can start.
##
## It is a **button**, not only a key, on purpose: Phase 2 is heading to touch,
## and a keyboard-only reset would not survive the port. The key is a
## convenience on top, not the interface.
##
## Sandbox-only by construction - this node lives in `test_level.tscn` and
## nothing instances it elsewhere. The levels must not grow a free restart: the
## death screen already offers Retry, and that is the level's contract.

@onready var button: Button = $Reset


func _ready() -> void:
	button.pressed.connect(reset)
	InputMode.bind(button, "{Reset (R)|Reset|Reset}")
	# Never take keyboard focus. A focused button swallows Space, which is jump,
	# and the first thing anyone does after clicking Reset is jump.
	button.focus_mode = Control.FOCUS_NONE


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_sandbox"):
		reset()


## Reload the sandbox from scratch: created blocks gone, target blocks back,
## walls whole, enemies alive, player at spawn. Routed through GameFlow rather
## than reloading the scene directly, so it takes the same clean path every
## other entry into the sandbox takes - including resetting carried health.
func reset() -> void:
	GameFlow.open_sandbox()
