extends Node
## Gamepad and keyboard controls outside the level select (tester MAJ-3, MIN-5,
## MIN-6, COS-1): the main menu, the death and victory screens, and a level.
##
##   godot --headless --fixed-fps 60 --path . res://devtools/qa_controls.tscn
##
## Events go through `Input.parse_input_event`, the way a real pad's do, so both
## the GUI (focused buttons take `ui_accept`) and the polled gameplay actions
## see them. Progress is in memory only (`GameFlow.persist` is off), and scene
## changes are caught, not followed: `GameFlow._leaving` is held true and the
## case reads `GameFlow.last_go`.

var _fails := 0
var _passes := 0


func _ready() -> void:
	GameFlow.persist = false
	GameFlow._leaving = true
	await _main_menu()
	await _death_screen()
	await _victory_screen()
	await _in_level()
	GameFlow.records = {}
	print("CONTROLS RESULT pass=%d fail=%d" % [_passes, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	if cond:
		_passes += 1
		print("  PASS  ", what)
	else:
		_fails += 1
		print("  FAIL  ", what)


# ------------------------------------------------------------- fixtures ---

func _progress(done: Array) -> void:
	var r := {}
	for i: int in done:
		var par: int = maxi(GameFlow.LEVEL_PAR[i], 0)
		r[GameFlow.LEVEL_IDS[i]] = {"done": true, "best_creates": par,
			"stars": GameFlow.stars_for(i, par, false), "shard": false}
	GameFlow.records = r
	GameFlow._refresh_unlocked()


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _button(button: JoyButton, pressed: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = pressed
	_send(e)


func _pad(button: JoyButton) -> void:
	_button(button, true)
	await _frames(2)
	_button(button, false)
	await _frames(2)


func _axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	_send(e)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = pressed
		_send(e)
		await _frames(2)


func _scene(path: String) -> Node:
	GameFlow.last_go = ""
	var s: Node = load(path).instantiate()
	add_child(s)
	await _frames(3)
	return s


# ---------------------------------------------------------------- cases ---

func _main_menu() -> void:
	print("== main menu")
	# Levels 1-6 and 8 done, 7 skipped: Start opens 7, and the label says so.
	_progress([0, 1, 2, 3, 4, 5, 7])
	var m := await _scene(GameFlow.MENU)
	var label: String = m.get_node("Menu/Start").text
	_ok(label == "Continue - " + GameFlow.level_name(6),
		"the Continue label names the level Start opens (%s)" % label)
	await _pad(JOY_BUTTON_A)
	_ok(GameFlow.last_go == GameFlow.PUZZLE_HOST and GameFlow.current == 6,
		"pad A on Continue starts level 7 (went to %s, level %d)" % [GameFlow.last_go, GameFlow.current + 1])
	GameFlow.last_go = ""
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	_ok(GameFlow.last_go == GameFlow.LEVEL_SELECT, "pad down then A opens the level select")
	m.free()
	_progress([])
	m = await _scene(GameFlow.MENU)
	_ok(m.get_node("Menu/Start").text == "Start", "a fresh save shows plain Start")
	m.free()


func _death_screen() -> void:
	print("== death screen")
	GameFlow.died_on = 3
	for c in [[JOY_BUTTON_A, GameFlow.PUZZLE_HOST, "A retries the level"],
			[JOY_BUTTON_B, GameFlow.MENU, "B goes to the menu"]]:
		var d := await _scene(GameFlow.DEATH)
		await _pad(c[0])
		_ok(GameFlow.last_go == "", "the pad is ignored during the deadzone")
		await _frames(30)
		await _pad(c[0])
		_ok(GameFlow.last_go == c[1], "death screen: pad %s (went to %s)" % [c[2], GameFlow.last_go])
		d.free()
	GameFlow.current = -1


func _victory_screen() -> void:
	print("== victory screen")
	var some: Array = []
	for i in GameFlow.LEVELS.size():
		if i < 5 or i % 5 != 2:
			some.append(i)
	_progress(some)
	var v := await _scene(GameFlow.VICTORY)
	var sub: String = v.get_node("Panel/Sub").text
	_ok(sub == "%d of %d levels cleared" % [some.size(), GameFlow.LEVELS.size()],
		"the victory count comes from the records (%s)" % sub)
	await _frames(30)
	await _pad(JOY_BUTTON_A)
	_ok(GameFlow.last_go == GameFlow.MENU, "victory: pad A on Menu goes to the menu")
	v.free()
	v = await _scene(GameFlow.VICTORY)
	await _frames(30)
	await _pad(JOY_BUTTON_B)
	_ok(GameFlow.last_go == GameFlow.MENU, "victory: pad B goes to the menu")
	v.free()
	_progress(range(GameFlow.LEVELS.size()))
	v = await _scene(GameFlow.VICTORY)
	_ok(v.get_node("Panel/Sub").text == "all %d levels cleared" % GameFlow.LEVELS.size(),
		"a full clear says all of them")
	v.free()
	_progress([])


func _in_level() -> void:
	print("== in a level, on the pad")
	GameFlow.current = 0
	var level: PuzzleLevel = PuzzleLevel.make(GameFlow.LEVELS[0])
	add_child(level)
	await _frames(20)
	var p: CharacterBody2D = level.get_node("Player")
	var x0 := p.global_position.x
	_axis(JOY_AXIS_LEFT_X, 1.0)
	await _frames(20)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_ok(p.global_position.x > x0 + 20.0, "the left stick walks (%.0f -> %.0f)" % [x0, p.global_position.x])
	x0 = p.global_position.x
	_button(JOY_BUTTON_DPAD_LEFT, true)
	await _frames(15)
	_button(JOY_BUTTON_DPAD_LEFT, false)
	_ok(p.global_position.x < x0 - 10.0, "the D-pad walks")
	await _frames(10)
	_button(JOY_BUTTON_A, true)
	await _frames(4)
	_button(JOY_BUTTON_A, false)
	_ok(not p.is_on_floor() and p.velocity.y < 0.0, "A jumps")
	await _frames(60)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	_axis(JOY_AXIS_RIGHT_Y, -1.0)
	await _frames(3)
	_ok(p.aim_frame(p.aim_dir) == 8, "the right stick aims (up = frame %d)" % p.aim_frame(p.aim_dir))
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	await _frames(3)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _frames(3)
	_ok(p.aim_frame(p.aim_dir) == 0, "the aim stays where the stick left it")
	var used: int = p.creates_used
	await _pad(JOY_BUTTON_X)
	_ok(p.creates_used == used + 1, "X creates a block")
	# A refused Create says why (MIN-3).
	p.create_budget = p.creates_used
	await _pad(JOY_BUTTON_X)
	_ok(p.last_refusal == "no blocks left" and p.create_denied(),
		"a Create over budget is refused with a reason (%s)" % p.last_refusal)
	p.create_budget = -1
	p.energy = 0.0
	await _frames(20)
	await _pad(JOY_BUTTON_X)
	_ok(p.last_refusal == "no energy", "a Create without energy says so (%s)" % p.last_refusal)
	p.energy = p.max_energy
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _frames(3)
	_ok(p.beam_firing(), "the right trigger fires the beam")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _frames(3)
	_button(JOY_BUTTON_B, true)
	await _frames(3)
	_ok(p.is_blocking(), "B raises the guard")
	_ok(GameFlow.last_go == "", "B in a level does not leave it")
	_button(JOY_BUTTON_B, false)
	await _frames(3)
	await _pad(JOY_BUTTON_BACK)
	_ok(GameFlow.last_go == GameFlow.PUZZLE_HOST, "Back restarts the level")
	GameFlow.last_go = ""
	await _pad(JOY_BUTTON_START)
	_ok(GameFlow.last_go == GameFlow.LEVEL_SELECT, "Start leaves for the level select")
	GameFlow.last_go = ""
	await _key(KEY_ESCAPE)
	_ok(GameFlow.last_go == GameFlow.LEVEL_SELECT, "Esc leaves for the level select (MIN-6)")
	# Moving the mouse hands aim back to it.
	var m := InputEventMouseMotion.new()
	m.position = Vector2(10, 10)
	_send(m)
	await _frames(2)
	_ok(not p._aim_from_pad, "the mouse takes the aim back")
	level.free()
	GameFlow.current = -1
