extends Node
## Android touch controls (D1): the joystick, aim pad and buttons, the pause
## menu, Back, and handing control back to a keyboard.
##
##   godot --headless --fixed-fps 60 --path . res://devtools/qa_touch.tscn
##
## Touches go through `Input.parse_input_event`, so the engine also turns them
## into emulated mouse events, the way it does on a phone. Progress is in
## memory only and scene changes are caught, not followed (see qa_controls).

var _fails := 0
var _passes := 0
var _down := {}


func _ready() -> void:
	GameFlow.persist = false
	GameFlow._leaving = true
	await _in_level()
	await _pause()
	await _hand_back()
	GameFlow.records = {}
	TouchControls.restore_mouse_buttons()
	TouchControls.touchscreen = false
	TouchControls.active = false
	print("TOUCH RESULT pass=%d fail=%d" % [_passes, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	if cond:
		_passes += 1
		print("  PASS  ", what)
	else:
		_fails += 1
		print("  FAIL  ", what)


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## Canvas pixels to window pixels, which is what a real touch reports; the
## root viewport maps them back through its stretch transform.
func _win(at: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * at


func _touch(index: int, p: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = _win(p)
	e.pressed = pressed
	_down[index] = p
	_send(e)


func _drag(index: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = _win(p)
	e.relative = _win(p) - _win(_down.get(index, p))
	_down[index] = p
	_send(e)


func _tap(p: Vector2, hold := 3) -> void:
	_touch(0, p, true)
	await _frames(hold)
	_touch(0, p, false)
	await _frames(3)


var level: PuzzleLevel
var p: CharacterBody2D
var hud: Node
var touch: TouchControls


func _load(index: int) -> void:
	if level:
		level.queue_free()
		await _frames(2)
	GameFlow.current = index
	level = PuzzleLevel.make(GameFlow.LEVELS[index])
	add_child(level)
	await _frames(20)
	p = level.get_node("Player")
	hud = p.get_node("HUD")
	touch = hud.touch


func _in_level() -> void:
	print("== in a level, by touch")
	# As on a touch-screen laptop: the mouse buttons come out of the map at load,
	# but the controls only show once the screen is touched.
	TouchControls.touchscreen = true
	await _load(4)
	_ok(not TouchControls.active and not touch.visible,
		"the controls stay hidden on a desktop until the screen is touched")
	# A first touch on empty sky wakes them.
	var first: int = p.creates_used
	await _tap(Vector2(240, 60))
	_ok(p.creates_used == first, "the touch that wakes them is not a Create either")
	_ok(TouchControls.active and touch.visible, "a touch shows the controls")
	var mouse_left := false
	for e in InputMap.action_get_events("create"):
		mouse_left = mouse_left or e is InputEventMouseButton
	_ok(not mouse_left, "the mouse buttons are out of the input map while touch is on")
	var used: int = p.creates_used
	await _tap(Vector2(240, 80))
	_ok(p.creates_used == used, "a tap on the level is not a Create")

	var x0 := p.global_position.x
	var home: Vector2 = touch._stick_home
	_touch(1, home, true)
	for k in 6:
		_drag(1, home + Vector2(5 * (k + 1), 0))
		await _frames(1)
	await _frames(20)
	_ok(p.global_position.x > x0 + 20.0, "the stick walks right (%.0f -> %.0f)" % [x0, p.global_position.x])
	_touch(1, home + Vector2(30, 0), false)
	await _frames(3)
	x0 = p.global_position.x
	await _frames(10)
	_ok(absf(p.global_position.x - x0) < 0.5, "letting go of the stick stops")
	_touch(1, home, true)
	_drag(1, home + Vector2(-28, 2))
	await _frames(15)
	_touch(1, home + Vector2(-28, 2), false)
	_ok(p.global_position.x < x0 - 10.0, "the stick walks left")
	await _frames(20)

	_touch(2, touch.buttons.jump.centre, true)
	await _frames(3)
	_touch(2, touch.buttons.jump.centre, false)
	_ok(not p.is_on_floor() and p.velocity.y < 0.0, "JUMP jumps")
	await _frames(60)

	var c: Vector2 = touch.aim_centre()
	_touch(3, c, true)
	_drag(3, c + Vector2(0, -25))
	await _frames(3)
	_ok(p.aim_frame(p.aim_dir) == 8, "the aim pad aims (up = frame %d)" % p.aim_frame(p.aim_dir))
	_drag(3, c + Vector2(25, 0))
	await _frames(3)
	_touch(3, c + Vector2(25, 0), false)
	await _frames(3)
	_ok(p.aim_frame(p.aim_dir) == 0, "the aim stays where the pad left it")
	# Emulated mouse motion from another finger must not pull aim to the mouse.
	await _tap(Vector2(20, 60))
	await _frames(3)
	_ok(p.aim_frame(p.aim_dir) == 0, "a touch elsewhere doesn't steal the aim")

	used = p.creates_used
	await _tap(touch.buttons.create.centre)
	_ok(p.creates_used == used + 1, "MAKE creates a block (%s)" % p.last_refusal)

	_touch(4, touch.buttons.guard.centre, true)
	await _frames(4)
	_ok(p.is_blocking(), "GRD guards while held")
	_touch(4, touch.buttons.guard.centre, false)
	await _frames(4)
	_ok(not p.is_blocking(), "letting go of GRD drops the guard")

	_touch(5, touch.buttons.beam.centre, true)
	await _frames(4)
	_ok(p.beam_firing() or not p.beam_enabled, "BEAM fires while held")
	_touch(5, touch.buttons.beam.centre, false)
	await _frames(4)
	_ok(not p.beam_firing(), "letting go of BEAM stops it")

	# Two thumbs: walk and jump at once.
	x0 = p.global_position.x
	_touch(1, home, true)
	_drag(1, home + Vector2(28, 0))
	await _frames(5)
	_touch(2, touch.buttons.jump.centre, true)
	await _frames(3)
	_touch(2, touch.buttons.jump.centre, false)
	_ok(not p.is_on_floor(), "jumping while the other thumb walks")
	await _frames(10)
	_touch(1, home + Vector2(28, 0), false)
	_ok(p.global_position.x > x0 + 5.0, "... and the walk carries on through the jump")
	await _frames(60)


func _pause() -> void:
	print("== pause, restart, leave, Back")
	var menu: PauseMenu = hud.pause_menu
	var btn: Button = hud.pause_button
	await _tap(btn.get_global_rect().get_center())
	_ok(menu.is_open() and get_tree().paused, "the pause button pauses")
	var y0 := p.global_position.y
	await _frames(5)
	_ok(p.global_position.y == y0, "nothing moves while paused")
	var resume: Button = menu.get_node("Box/Resume")
	await _tap(resume.get_global_rect().get_center())
	_ok(not menu.is_open() and not get_tree().paused, "Resume carries on")

	GameFlow.go_back()
	await _frames(2)
	_ok(menu.is_open(), "Back in a level opens the pause menu")
	GameFlow.go_back()
	await _frames(2)
	_ok(not menu.is_open() and not get_tree().paused, "Back again closes it")

	menu.open()
	GameFlow.last_go = ""
	await _tap(menu.get_node("Box/Restart").get_global_rect().get_center())
	_ok(GameFlow.last_go == GameFlow.PUZZLE_HOST and not get_tree().paused,
		"Restart reloads the level (%s)" % GameFlow.last_go)
	menu.open()
	GameFlow.current = 4
	GameFlow.last_go = ""
	await _tap(menu.get_node("Box/Leave").get_global_rect().get_center())
	_ok(GameFlow.last_go == GameFlow.LEVEL_SELECT and not get_tree().paused,
		"Leave goes to the level select (%s)" % GameFlow.last_go)
	GameFlow.current = 4
	GameFlow.last_go = ""
	await _tap(hud.restart_button.get_global_rect().get_center())
	_ok(GameFlow.last_go == GameFlow.PUZZLE_HOST, "the R button restarts by touch")


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	_send(e)
	await _frames(2)
	e = e.duplicate()
	e.pressed = false
	_send(e)
	await _frames(2)


func _hand_back() -> void:
	print("== the phone's Back and volume keys are not a keyboard")
	await _key(KEY_BACK)
	await _key(KEY_VOLUMEDOWN)
	_ok(TouchControls.active and touch.visible, "Back and volume keys keep the controls")
	var sel: Node = load(GameFlow.LEVEL_SELECT).instantiate()
	add_child(sel)
	sel.device = "touch"
	await _frames(2)
	await _key(KEY_BACK)
	_ok(sel.device == "touch", "Back keeps the level select in touch mode (%s)" % sel.device)
	GameFlow.last_go = ""
	# What GameFlow.go_back sends off a level (a level is loaded here, so
	# calling it would open the pause menu instead).
	for pressed in [true, false]:
		var a := InputEventAction.new()
		a.action = "ui_cancel"
		a.pressed = pressed
		_send(a)
	await _frames(2)
	_ok(GameFlow.last_go == GameFlow.MENU, "Back on the level select goes to the menu (%s)" % GameFlow.last_go)
	sel.queue_free()
	await _frames(1)

	print("== a keyboard takes over")
	var e := InputEventKey.new()
	e.physical_keycode = KEY_D
	e.keycode = KEY_D
	e.pressed = true
	_send(e)
	await _frames(2)
	e = e.duplicate()
	e.pressed = false
	_send(e)
	await _frames(2)
	_ok(not TouchControls.active and not touch.visible, "a key hides the controls")
	var m := InputEventMouseMotion.new()
	m.position = Vector2(100, 100)
	m.relative = Vector2(20, 5)
	_send(m)
	await _frames(2)
	var mouse_left := false
	for ev in InputMap.action_get_events("create"):
		mouse_left = mouse_left or ev is InputEventMouseButton
	_ok(mouse_left, "a real mouse gets its buttons back")
	# Restarting keeps the choice: the next level starts with them still hidden.
	await _load(0)
	_ok(not touch.visible, "a new level remembers the controls were put away")
	await _tap(Vector2(240, 60))
	await _load(1)
	_ok(touch.visible, "... and that they were in use")
