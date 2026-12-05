extends Node
## Level select suite: keyboard, gamepad, mouse and touch navigation, the
## header / details text, and the GameFlow helpers it reads.
##
##   godot --headless --path . res://devtools/qa_level_select.tscn
##
## Progress lives only in memory (`GameFlow.persist` is off under devtools and
## every case sets `GameFlow.records` itself), so the player's save is never
## read into a case or written. Starting a level or going back to the menu is
## caught, not followed: `GameFlow._leaving` is held true so `_go()` does
## nothing, and the case reads `GameFlow.current` instead.

const SCENE := "res://scenes/level_select.tscn"

var _fails := 0
var _passes := 0
var _ls: Control
var _started := -99


func _ready() -> void:
	GameFlow.persist = false
	GameFlow._leaving = true
	GameFlow.level_changed.connect(func(i: int) -> void: _started = i)
	await _helpers()
	await _keyboard()
	await _gamepad()
	await _mouse()
	await _touch()
	await _locked_tier()
	await _texts()
	GameFlow.records = {}
	print("LEVEL SELECT RESULT pass=%d fail=%d" % [_passes, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	if cond:
		_passes += 1
		print("  PASS  ", what)
	else:
		_fails += 1
		print("  FAIL  ", what)


# ------------------------------------------------------------- fixtures ---

## Mark levels done: `done` is a list of zero-based indices; `best` the blocks
## used for each (default: the level's par, so the par star is earned).
func _progress(done: Array, best := {}) -> void:
	var r := {}
	for i: int in done:
		var par: int = GameFlow.LEVEL_PAR[i]
		var b: int = best.get(i, maxi(par, 0))
		r[GameFlow.LEVEL_IDS[i]] = {"done": true, "best_creates": b,
			"stars": GameFlow.stars_for(i, b, false), "shard": false}
	GameFlow.records = r


func _open() -> void:
	if is_instance_valid(_ls):
		_ls.free()
	_started = -99
	GameFlow.current = -1
	_ls = load(SCENE).instantiate()
	add_child(_ls)
	await _frames(2)


func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = pressed
		get_viewport().push_input(e)
	await _frames(1)


func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = pressed
		get_viewport().push_input(e)
	await _frames(1)


func _stick(axis: JoyAxis, value: float) -> void:
	for v in [value, 0.0]:
		var e := InputEventJoypadMotion.new()
		e.axis = axis
		e.axis_value = v
		get_viewport().push_input(e)
	await _frames(1)


## A point on the 480x270 canvas, in the viewport's own coordinates.
func _at(p: Vector2) -> Vector2:
	return _ls.get_node("Screen").get_global_transform_with_canvas() * p


func _mouse_move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = _at(p)
	e.global_position = e.position
	get_viewport().push_input(e, true)
	await _frames(1)


func _mouse_button(p: Vector2, button := MOUSE_BUTTON_LEFT, device := 0) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.device = device
		e.position = _at(p)
		e.global_position = e.position
		get_viewport().push_input(e, true)
	await _frames(1)


func _tap(p: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventScreenTouch.new()
		e.pressed = pressed
		e.position = _at(p)
		get_viewport().push_input(e, true)
	await _frames(1)


func _swipe(from: Vector2, to: Vector2) -> void:
	var t := InputEventScreenTouch.new()
	t.pressed = true
	t.position = _at(from)
	get_viewport().push_input(t, true)
	for k in range(1, 5):
		var d := InputEventScreenDrag.new()
		d.position = _at(from.lerp(to, k / 4.0))
		get_viewport().push_input(d, true)
	var u := InputEventScreenTouch.new()
	u.pressed = false
	u.position = _at(to)
	get_viewport().push_input(u, true)
	await _frames(1)


func _tile_centre(col: int) -> Vector2:
	return _ls.tile_rect(col).get_center()


# ---------------------------------------------------------------- cases ---

func _helpers() -> void:
	print("helpers")
	_ok(GameFlow.LEVEL_BUDGET.size() == GameFlow.LEVELS.size(), "LEVEL_BUDGET has one entry per level")
	var b: int = GameFlow.LEVEL_BUDGET[GameFlow.LEVEL_IDS.find("48_no_hands")]
	_ok(b == 0, "level 48's block limit reads 0 (got %d)" % b)
	_ok(GameFlow.LEVEL_BUDGET[0] >= -1, "level 1's block limit reads")
	var i := GameFlow.LEVEL_IDS.find("16_crate_and_block")
	var par: int = GameFlow.LEVEL_PAR[i]
	_progress([i], {i: par})
	_ok(GameFlow.has_par_star(i), "par star from a best at par")
	_progress([i], {i: par + 1})
	_ok(not GameFlow.has_par_star(i), "no par star from a best above par")
	GameFlow.records[GameFlow.LEVEL_IDS[i]]["best_creates"] = -1
	_ok(not GameFlow.has_par_star(i), "no par star from an unknown best (v1 save)")
	GameFlow.records = {}
	_ok(not GameFlow.has_par_star(i), "no par star on an unplayed level")
	var s := GameFlow.LEVEL_HAS_SHARD.find(true)
	_progress([s])
	_ok(not GameFlow.has_shard_found(s), "shard not found by default")
	GameFlow.records[GameFlow.LEVEL_IDS[s]]["shard"] = true
	_ok(GameFlow.has_shard_found(s), "shard found reads the record")
	for a in ["ui_tier_prev", "ui_tier_next"]:
		_ok(InputMap.has_action(a), "input action %s exists" % a)
	GameFlow.records = {}


func _keyboard() -> void:
	print("keyboard")
	_progress([0, 1, 2, 3, 4, 5, 6])   # tier 1 done, 2 of tier 2
	await _open()
	_ok(_ls.tier == 1 and _ls.column == 2 and _ls.group == "tiles", "opens on the next level (8)")
	await _key(KEY_RIGHT)
	_ok(_ls.column == 3, "Right moves the focus")
	await _key(KEY_LEFT)
	await _key(KEY_LEFT)
	await _key(KEY_LEFT)
	_ok(_ls.column == 0, "Left moves back")
	await _key(KEY_LEFT)
	_ok(_ls.tier == 0 and _ls.column == 4, "Left from the first tile goes to the last tile of the tier before")
	await _key(KEY_RIGHT)
	_ok(_ls.tier == 1 and _ls.column == 0, "Right from the last tile goes on to the next tier")
	await _key(KEY_E)
	_ok(_ls.tier == 2, "E shows the next tier")
	await _key(KEY_PAGEUP)
	_ok(_ls.tier == 1, "PageUp shows the tier before")
	await _key(KEY_Q)
	await _key(KEY_Q)
	_ok(_ls.tier == 0, "Q stops at the first tier")
	await _key(KEY_PAGEDOWN)
	await _key(KEY_UP)
	_ok(_ls.group == "tabs", "Up from the tiles focuses the tabs")
	await _key(KEY_RIGHT)
	_ok(_ls.tier == 2 and _ls.group == "tabs", "Right on the tabs changes tier")
	await _key(KEY_LEFT)
	await _key(KEY_UP)
	_ok(_ls.group == "back", "Up from the tabs focuses Back")
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	_ok(_ls.group == "tiles" and _ls.column == 2, "Down from the tabs lands on the tier's next level")
	await _key(KEY_DOWN)
	_ok(_ls.group == "action" and _ls.action() == "play", "Down from the tiles focuses PLAY")
	await _key(KEY_ENTER)
	_ok(_started == 7, "Enter on PLAY starts level 8 (started %d)" % _started)
	await _open()
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	_ok(_ls.focused_level() == 9, "focus on locked level 10")
	await _key(KEY_ENTER)
	_ok(_started == -99 and _ls._shake > 0.0, "Enter on a locked tile shakes it and starts nothing")
	await _key(KEY_LEFT)
	await _key(KEY_ENTER)
	_ok(_started == 8, "Enter on an open tile starts it (level 9, skipping 8)")
	await _open()
	GameFlow.current = 5
	await _key(KEY_ESCAPE)
	_ok(GameFlow.current == -1 and _started == -99, "Esc goes back to the menu")


func _gamepad() -> void:
	print("gamepad")
	_progress([0, 1, 2, 3, 4, 5, 6])
	await _open()
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	_ok(_ls.column == 3 and _ls.device == "gamepad", "D-pad right moves the focus and switches the hint")
	await _stick(JOY_AXIS_LEFT_X, -1.0)
	_ok(_ls.column == 2, "left stick moves the focus")
	await _stick(JOY_AXIS_LEFT_X, 0.3)
	_ok(_ls.column == 2, "a small stick nudge does nothing")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	_ok(_ls.tier == 2, "RB shows the next tier")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	_ok(_ls.tier == 1, "LB shows the tier before")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	_ok(_ls.group == "action", "D-pad down focuses PLAY")
	await _pad(JOY_BUTTON_DPAD_UP)
	await _pad(JOY_BUTTON_A)
	_ok(_started == 7, "A starts the focused level (started %d)" % _started)
	await _open()
	GameFlow.current = 5
	await _pad(JOY_BUTTON_B)
	_ok(GameFlow.current == -1, "B goes back to the menu")
	await _open()
	await _key(KEY_RIGHT)
	_ok(_ls.device == "keyboard", "a key press switches the hint back to the keyboard")


func _mouse() -> void:
	print("mouse")
	_progress([0, 1, 2, 3, 4, 5, 6])
	await _open()
	await _mouse_move(_tile_centre(4))
	_ok(_ls.column == 4 and _ls.group == "tiles", "hover focuses a tile")
	await _mouse_button(_tile_centre(4))
	_ok(_started == -99 and _ls._shake > 0.0, "click on a locked tile shakes it")
	await _mouse_button(_tile_centre(1))
	_ok(_started == 6, "click on an open tile starts it at once (started %d)" % _started)
	await _open()
	await _mouse_button(_ls.tab_rect(3).get_center())
	_ok(_ls.tier == 3 and _ls.group == "tabs", "click on a tab shows that tier")
	await _mouse_button(_ls.ARROW_PREV + Vector2(2, 4))
	_ok(_ls.tier == 2, "click on < shows the tier before")
	await _mouse_button(_ls.ARROW_NEXT + Vector2(2, 4))
	_ok(_ls.tier == 3, "click on > shows the next tier")
	await _mouse_button(_tile_centre(2), MOUSE_BUTTON_WHEEL_UP)
	_ok(_ls.tier == 2, "wheel up over the tiles shows the tier before")
	await _mouse_button(_tile_centre(2), MOUSE_BUTTON_WHEEL_DOWN)
	_ok(_ls.tier == 3, "wheel down over the tiles shows the next tier")
	await _mouse_button(Vector2(240, 240), MOUSE_BUTTON_WHEEL_UP)
	_ok(_ls.tier == 3, "the wheel elsewhere does nothing")
	await _mouse_button(_ls.GOTO_RECT.get_center())
	_ok(_ls.tier == 2 and _ls.group == "tiles", "click on GO TO shows the tier before")
	await _mouse_button(_ls.tab_rect(1).get_center())
	await _mouse_move(_tile_centre(2))
	await _mouse_button(_ls.PLAY_RECT.get_center())
	_ok(_started == 7, "click on PLAY starts the focused level (started %d)" % _started)
	await _open()
	await _mouse_button(_tile_centre(1), MOUSE_BUTTON_LEFT, InputEvent.DEVICE_ID_EMULATION)
	_ok(_started == -99, "a mouse click emulated from touch is ignored")
	GameFlow.current = 5
	await _mouse_button(_ls.BACK_RECT.get_center())
	_ok(GameFlow.current == -1, "click on < Back goes to the menu")


func _touch() -> void:
	print("touch")
	_progress([0, 1, 2, 3, 4, 5, 6])
	await _open()
	await _tap(_tile_centre(0))
	_ok(_ls.column == 0 and _started == -99 and _ls.device == "touch", "first tap focuses a tile")
	await _tap(_tile_centre(0))
	_ok(_started == 5, "second tap on the same tile starts it (started %d)" % _started)
	await _open()
	await _tap(_tile_centre(0))
	await _tap(_tile_centre(1))
	_ok(_started == -99 and _ls.column == 1, "a tap on another tile moves the focus, starts nothing")
	await _swipe(_tile_centre(3), _tile_centre(1))
	_ok(_ls.tier == 2 and _started == -99, "swipe left over the tiles shows the next tier")
	await _swipe(_tile_centre(1), _tile_centre(3))
	_ok(_ls.tier == 1, "swipe right shows the tier before")
	await _swipe(_tile_centre(1), _tile_centre(1) + Vector2(10, 0))
	_ok(_ls.tier == 1, "a short drag is not a swipe")
	await _tap(_ls.tab_rect(0).get_center())
	_ok(_ls.tier == 0, "tap on a tab shows that tier")
	await _tap(_tile_centre(2))
	await _tap(_ls.PLAY_RECT.get_center())
	_ok(_started == 2, "tap on PLAY starts the focused level (started %d)" % _started)


func _locked_tier() -> void:
	print("locked tier")
	_progress([0, 1, 2, 3, 4, 5, 6])
	await _open()
	await _key(KEY_E)
	_ok(not GameFlow.is_tier_unlocked(2) and _ls.tier == 2, "tier 3 is locked with 2/5 of tier 2")
	_ok(_ls.action() == "goto", "a locked tier offers GO TO")
	await _key(KEY_DOWN)
	_ok(_ls.group == "action", "Down from a locked tier's tiles focuses GO TO")
	await _key(KEY_ENTER)
	_ok(_ls.tier == 1 and _ls.column == 2 and _ls.group == "tiles", "GO TO lands on the open tier's next level")
	await _key(KEY_E)
	await _key(KEY_RIGHT)
	await _key(KEY_ENTER)
	_ok(_started == -99, "Enter on a locked tier's tile starts nothing")
	_progress([])
	await _open()
	_ok(_ls.tier == 0 and _ls.column == 0, "a fresh save opens on level 1")
	_ok(_ls.action() == "play", "level 1 is playable on a fresh save")
	await _key(KEY_RIGHT)
	_ok(_ls.action() == "", "level 2 shows no PLAY on a fresh save")
	await _key(KEY_DOWN)
	_ok(_ls.group == "tiles", "Down does nothing when there is no button")


func _texts() -> void:
	print("text")
	_progress([0, 1, 2, 3, 4, 5, 6])
	await _open()
	var h: PackedStringArray = _ls.header_lines()
	_ok(h[0] == "2/5 done   4/10 stars", "part-done header: %s" % h[0])
	_ok(h[1] == "2 more to open %s" % _ls.tier_name(2), "part-done header: %s" % h[1])
	_ok(_ls.locked_reason(9) == "Finish 8 or 9 to open this one.", "two missing reads as 'or'")
	await _key(KEY_E)
	h = _ls.header_lines()
	_ok(h[1] == "opens at 4/5 in Builder", "locked header: %s" % h[1])
	_ok(_ls.level_status(0) == "All stars", "status of a done level")
	_progress([])
	_ok(_ls.level_status(0) == "Start here", "status of level 1 on a fresh save")
	if is_instance_valid(_ls):
		_ls.free()
