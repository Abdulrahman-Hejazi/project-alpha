extends Node
## On-screen wording that names a control follows the input in use (InputMode):
## every level hint, the main menu's control list, the sandbox's Reset button
## and the HUD's tooltips, in keyboard, gamepad and touch wording, and live
## when the player switches input with things already on screen.
##
##   godot --headless --fixed-fps 60 --path . res://devtools/qa_hints.tscn
##
## Progress is in memory only and scene changes are caught (see qa_touch).

const MODES: Array[String] = ["keyboard", "gamepad", "touch"]
## Control names that only make sense on one input. A hint that uses one
## outside a `{keyboard|gamepad|touch}` group would show it to everyone.
const KEYBOARD_WORDS := "\\b(LMB|RMB|Shift|Space|Esc|Enter|A / D|A/D)\\b"
const OTHER_WORDS := "\\b(LT|RT|RB|LB|MAKE|BEAM|GRD|JUMP|L-stick|R-stick)\\b"

var _fails := 0
var _passes := 0


func _ready() -> void:
	GameFlow.persist = false
	GameFlow._leaving = true
	var start := InputMode.mode
	_ok(start == "keyboard", "a desktop with no touch starts in keyboard wording (%s)" % start)
	_every_hint()
	await _live_level()
	await _menu_and_sandbox()
	InputMode.set_mode("keyboard")
	TouchControls.restore_mouse_buttons()
	TouchControls.active = false
	GameFlow.records = {}
	print("HINTS RESULT pass=%d fail=%d" % [_passes, _fails])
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


func _font() -> Font:
	return ThemeDB.fallback_font


## Width in pixels of the widest line of `text` at the hint size.
func _width(text: String) -> float:
	var w := 0.0
	for line in text.split("\n"):
		w = maxf(w, _font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x)
	return w


## Every hint of every level, in all three wordings: no group syntax left over,
## nothing empty, no control name for another input, and a group's wordings
## no wider than the keyboard one by more than a few letters (they share a spot).
func _every_hint() -> void:
	print("== every level hint in all three wordings")
	var kb := RegEx.create_from_string(KEYBOARD_WORDS)
	var other := RegEx.create_from_string(OTHER_WORDS)
	var grouped := 0
	var bad := []
	for path in GameFlow.LEVELS:
		var data := LevelData.load_file(path)
		for h: Dictionary in data.hints:
			var raw: String = h.text
			var texts := {}
			for m in MODES:
				texts[m] = InputMode.pick(raw, m)
			var has_group: bool = texts.keyboard != texts.touch
			if has_group:
				grouped += 1
			for m in MODES:
				var t: String = texts[m]
				if t.contains("{") or t.contains("}") or t.contains("|") or t.strip_edges() == "":
					bad.append("%s %s: leftover syntax or empty: %s" % [path.get_file(), m, t])
				if m != "keyboard" and kb.search(t):
					bad.append("%s %s: keyboard word: %s" % [path.get_file(), m, t])
				if m != "touch" and other.search(t) and not (m == "gamepad" and has_group):
					bad.append("%s %s: another input's word: %s" % [path.get_file(), m, t])
				if _width(t) > _width(texts.keyboard) + 24:
					bad.append("%s %s: %d px wider than keyboard" % [path.get_file(), m, _width(t) - _width(texts.keyboard)])
	for b in bad:
		print("    ", b)
	_ok(bad.is_empty(), "every hint reads right in every mode (%d problems)" % bad.size())
	_ok(grouped == 6, "the six hints that name a control change with the input (%d)" % grouped)


func _find(file: String) -> int:
	for i in GameFlow.LEVELS.size():
		if GameFlow.LEVELS[i].get_file() == file:
			return i
	return -1


func _hint(level: Node, n: int) -> Label:
	return level.get_node("Hints/Hint%d" % n)


## Level 1 on screen: its hints render in each mode, and real input switches
## them while they are showing.
func _live_level() -> void:
	print("== level 1, switching input with the hints on screen")
	var index := _find("01_first_steps.lvl")
	GameFlow.current = index
	var level: Node = PuzzleLevel.make(GameFlow.LEVELS[index])
	add_child(level)
	await _frames(10)
	var walk := _hint(level, 1)
	var make := _hint(level, 4)
	var plain := _hint(level, 2)
	_ok(walk.text == "A / D  walk.  Space  jumps", "keyboard: '%s'" % walk.text)
	_ok(make.text.contains("LMB makes a block"), "keyboard: LMB makes a block")

	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_A
	b.pressed = true
	_send(b)
	await _frames(2)
	b = b.duplicate()
	b.pressed = false
	_send(b)
	await _frames(2)
	_ok(InputMode.mode == "gamepad", "a pad button switches to gamepad")
	_ok(walk.text == "left stick  walks.  A  jumps", "gamepad: '%s'" % walk.text)
	_ok(make.text.contains("LT makes a block"), "gamepad: LT makes a block")

	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = get_viewport().get_final_transform() * Vector2(240, 60)
	t.pressed = true
	_send(t)
	await _frames(2)
	t = t.duplicate()
	t.pressed = false
	_send(t)
	await _frames(2)
	_ok(InputMode.mode == "touch" and TouchControls.active, "a touch switches to touch, with the controls")
	_ok(walk.text == "the stick  walks.  JUMP  jumps", "touch: '%s'" % walk.text)
	_ok(make.text.contains("MAKE makes a block"), "touch: MAKE makes a block")
	var hud: Node = level.get_node("Player/HUD")
	_ok(hud.restart_button.tooltip_text == "", "no R tooltip to pop up under a finger")

	var back := InputEventKey.new()
	back.keycode = KEY_BACK
	back.pressed = true
	_send(back)
	await _frames(2)
	_ok(InputMode.mode == "touch", "Android Back is not a keyboard")

	var k := InputEventKey.new()
	k.keycode = KEY_D
	k.physical_keycode = KEY_D
	k.pressed = true
	_send(k)
	await _frames(2)
	k = k.duplicate()
	k.pressed = false
	_send(k)
	await _frames(2)
	_ok(InputMode.mode == "keyboard" and not TouchControls.active, "a key switches back to keyboard and hides the controls")
	_ok(walk.text == "A / D  walk.  Space  jumps", "keyboard again: '%s'" % walk.text)
	_ok(hud.restart_button.tooltip_text == "Restart the level (R)", "the R tooltip is back")
	_ok(plain.text == "two tiles up is a jump", "a hint with no control name never changes")
	level.queue_free()
	await _frames(2)

	# A level loaded while in touch wording starts in it.
	InputMode.set_mode("touch")
	var l3: Node = PuzzleLevel.make(GameFlow.LEVELS[_find("03_unmake.lvl")])
	add_child(l3)
	await _frames(5)
	_ok(_hint(l3, 1).text.begins_with("BEAM  unmakes."), "level 3 opens in touch wording: '%s'" % _hint(l3, 1).text.get_slice("\n", 0))
	l3.queue_free()
	await _frames(2)
	InputMode.set_mode("keyboard")


func _menu_and_sandbox() -> void:
	print("== main menu and sandbox")
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	await _frames(2)
	var hint: Label = menu.get_node("Hint")
	_ok(hint.visible and hint.text.begins_with("A/D move"), "menu, keyboard: '%s'" % hint.text)
	InputMode.set_mode("gamepad")
	_ok(hint.text.begins_with("L-stick move"), "menu, gamepad: '%s'" % hint.text)
	InputMode.set_mode("touch")
	_ok(hint.text.begins_with("stick move") and hint.text.contains("MAKE"), "menu, touch: '%s'" % hint.text)
	for m in MODES:
		InputMode.set_mode(m)
		var w := _font().get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			hint.get_theme_font_size("font_size")).x
		_ok(w <= 480.0, "menu hint fits a 16:9 screen in %s (%d px)" % [m, w])
	menu.queue_free()
	await _frames(2)

	InputMode.set_mode("keyboard")
	var sb: Node = load("res://scenes/test_level.tscn").instantiate()
	add_child(sb)
	await _frames(5)
	var reset: Button = sb.get_node("Controls/Reset")
	_ok(reset.text == "Reset (R)", "sandbox, keyboard: '%s'" % reset.text)
	InputMode.set_mode("touch")
	_ok(reset.text == "Reset", "sandbox, touch: '%s'" % reset.text)
	InputMode.set_mode("gamepad")
	_ok(reset.text == "Reset", "sandbox, gamepad: '%s' (no pad button for it)" % reset.text)
	sb.queue_free()
	await _frames(2)
