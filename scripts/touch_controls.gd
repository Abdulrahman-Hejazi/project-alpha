class_name TouchControls
extends CanvasLayer
## On-screen controls for phones and tablets (Android D1: "on-screen buttons").
##
## Left thumb: a floating joystick that walks. Right thumb: an aim pad, Create
## (tap), Beam (hold), Jump and Guard. Every control drives the same input
## actions the keyboard and pad drive, so levels play exactly as on PC and no
## gameplay code knows touch exists. The aim pad feeds `aim_*` like the right
## stick does, and the player keeps the last aimed direction when it is let
## go, so a throw is lined up with the thumb and then fired with a tap.
##
## Shown once the screen is touched (or on a touchscreen device from the
## start); hidden again by any key, pad button or real mouse movement.
## PLACEHOLDER ART: circles and letters drawn in code.

## Shared across levels so a restart doesn't flash the controls off and on.
static var active := false
## The device has a touch screen. On one, the mouse buttons are out of the
## input map (see `_stripped`) except while a real mouse is in use.
static var touchscreen := DisplayServer.is_touchscreen_available()
## Mouse-button events taken out of the input map. Touch is turned into
## emulated mouse clicks for the GUI's sake, and the left and right buttons are
## Create and Beam, so without this every tap anywhere would throw a block.
## It has to happen before the tap: Godot counts a press as "just pressed" for
## that tick even if it is let go again in the same frame.
static var _stripped: Dictionary = {}

const STICK_R := 26.0
const AIM_R := 30.0
const DEAD := 0.22
const AIM_DEAD := 0.3
const FILL := Color(1, 1, 1, 0.16)
const RING := Color(1, 1, 1, 0.45)
const LIT := Color(1, 1, 1, 0.42)
const TEXT := Color(1, 1, 1, 0.8)

## name -> {"centre": Vector2, "r": float, "action": String, "label": String}
var buttons: Dictionary = {}
## finger index -> what it holds: "stick", "aim" or a button name.
var _fingers: Dictionary = {}
var _stick_base := Vector2.ZERO
var _stick_knob := Vector2.ZERO
var _aim_knob := Vector2.ZERO
var _player: Node = null
var _canvas: Control = null


func _ready() -> void:
	layer = 5
	_player = get_parent().get_parent() if get_parent() is CanvasLayer else get_parent()
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_controls)
	add_child(_canvas)
	if touchscreen and not _mouse_in_use:
		_strip_mouse_buttons()
	if not active and touchscreen and _is_mobile():
		_set_active(true)
	elif active:
		if _player and _player.has_method("use_stick_aim"):
			_player.use_stick_aim.call_deferred()
	_layout()
	visible = active


static func _is_mobile() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("web_android")


func _exit_tree() -> void:
	_release_all()


# ----------------------------------------------------------------- layout ---

## The usable rectangle in canvas pixels: the viewport minus the display's safe
## area (notches, rounded corners, gesture bars).
func safe_rect() -> Rect2:
	var view := get_viewport().get_visible_rect()
	var win := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if win.x <= 0.0 or win.y <= 0.0 or safe.size.x <= 0.0 or safe.size.y <= 0.0:
		return view
	var k := view.size / win
	var pos := safe.position - Vector2(DisplayServer.window_get_position())
	var r := Rect2(pos * k, safe.size * k).intersection(view)
	return r if r.size.x > view.size.x * 0.5 else view


func _layout() -> void:
	var s := safe_rect()
	var br := s.end
	buttons = {
		"jump": {"centre": br + Vector2(-122, -36), "r": 19.0, "action": "jump", "label": "JUMP"},
		"guard": {"centre": br + Vector2(-166, -70), "r": 15.0, "action": "block", "label": "GRD"},
		"create": {"centre": br + Vector2(-112, -100), "r": 16.0, "action": "create", "label": "MAKE"},
		"beam": {"centre": br + Vector2(-60, -122), "r": 16.0, "action": "disintegrate", "label": "BEAM"},
	}
	_aim_centre_cache = br + Vector2(-58, -58)
	_stick_home = Vector2(s.position.x + 52, s.end.y - 50)
	if not _fingers.values().has("stick"):
		_stick_base = _stick_home
		_stick_knob = _stick_home


var _aim_centre_cache := Vector2.ZERO
var _stick_home := Vector2.ZERO


func aim_centre() -> Vector2:
	return _aim_centre_cache


# ------------------------------------------------------------------ input ---

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and not active:
			_set_active(true)
		if not active:
			return
		if event.pressed:
			if _touch_down(event.index, event.position):
				get_viewport().set_input_as_handled()
		elif _fingers.has(event.index):
			_touch_up(event.index)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if active and _fingers.has(event.index):
			_touch_move(event.index, event.position)
			get_viewport().set_input_as_handled()
	else:
		if active and _hands_back(event):
			_set_active(false)
		if _real_mouse(event):
			_mouse_in_use = true
			restore_mouse_buttons()


## A real mouse is moving or clicking (not one made up from a finger).
## Its buttons stay mapped until the screen is touched again.
static var _mouse_in_use := false


## A key, a pad or a real mouse: the touch controls step aside.
static func _hands_back(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo and not is_system_key(event)
	if event is InputEventJoypadButton:
		return event.pressed
	if event is InputEventJoypadMotion:
		return absf(event.axis_value) > 0.5
	return _real_mouse(event)


## The phone's own keys (Back gesture, volume rocker) arrive as key events, but
## they don't mean a keyboard is in use.
static func is_system_key(event: InputEvent) -> bool:
	return event is InputEventKey and event.keycode in [KEY_BACK, KEY_VOLUMEUP, KEY_VOLUMEDOWN, KEY_VOLUMEMUTE]


static func _real_mouse(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		return event.device != InputEvent.DEVICE_ID_EMULATION \
				and event.relative.length() > 2.0
	if event is InputEventMouseButton:
		return event.device != InputEvent.DEVICE_ID_EMULATION and event.pressed
	return false


## Returns true when the touch landed on a control (and is now held by it).
## A touch on nothing is left alone, so the HUD's buttons still get it.
func _touch_down(index: int, p: Vector2) -> bool:
	if get_tree().paused:
		return false
	_layout()
	for n: String in buttons:
		var b: Dictionary = buttons[n]
		if p.distance_to(b.centre) <= b.r + 6.0:
			_fingers[index] = n
			Input.action_press(b.action)
			_canvas.queue_redraw()
			return true
	if p.distance_to(aim_centre()) <= AIM_R + 10.0:
		_fingers[index] = "aim"
		_aim_to(p)
		return true
	var s := safe_rect()
	if p.x < s.position.x + s.size.x * 0.42 and p.y > s.position.y + 40.0:
		_fingers[index] = "stick"
		_stick_base = p
		_stick_knob = p
		_canvas.queue_redraw()
		return true
	return false


func _touch_move(index: int, p: Vector2) -> void:
	match _fingers[index]:
		"stick":
			var d := p - _stick_base
			if d.length() > STICK_R:
				# The base trails the thumb, so sliding back the other way
				# reverses at once instead of first crossing the whole ring.
				_stick_base = p - d.limit_length(STICK_R)
				d = p - _stick_base
			_stick_knob = _stick_base + d
			var x := clampf(d.x / STICK_R, -1.0, 1.0)
			_axis("move_left", "move_right", 0.0 if absf(x) < DEAD else x)
		"aim":
			_aim_to(p)
	_canvas.queue_redraw()


func _touch_up(index: int) -> void:
	var held: String = _fingers[index]
	_fingers.erase(index)
	match held:
		"stick":
			_axis("move_left", "move_right", 0.0)
			_stick_base = _stick_home
			_stick_knob = _stick_home
		"aim":
			_axis("aim_left", "aim_right", 0.0)
			_axis("aim_up", "aim_down", 0.0)
			_aim_knob = Vector2.ZERO
		_:
			if not _fingers.values().has(held):
				Input.action_release(buttons[held].action)
	_canvas.queue_redraw()


func _aim_to(p: Vector2) -> void:
	var v := (p - aim_centre()) / AIM_R
	v = v.limit_length(1.0)
	_aim_knob = v
	if v.length() < AIM_DEAD:
		_axis("aim_left", "aim_right", 0.0)
		_axis("aim_up", "aim_down", 0.0)
		return
	var n := v.normalized()
	_axis("aim_left", "aim_right", n.x)
	_axis("aim_up", "aim_down", n.y)
	if _player and _player.has_method("use_stick_aim"):
		_player.use_stick_aim()
	_canvas.queue_redraw()


static func _axis(neg: String, pos: String, value: float) -> void:
	if value > 0.0:
		Input.action_release(neg)
		Input.action_press(pos, value)
	elif value < 0.0:
		Input.action_release(pos)
		Input.action_press(neg, -value)
	else:
		Input.action_release(neg)
		Input.action_release(pos)


func _release_all() -> void:
	for i in _fingers.keys():
		_touch_up(i)
	_fingers.clear()


func _set_active(on: bool) -> void:
	active = on
	if on:
		_mouse_in_use = false
		_strip_mouse_buttons()
	else:
		_release_all()
	visible = on
	if on and _player and _player.has_method("use_stick_aim"):
		_player.use_stick_aim()


static func _strip_mouse_buttons() -> void:
	if not _stripped.is_empty():
		return
	var buttons_seen := {}
	for a: StringName in InputMap.get_actions():
		for e in InputMap.action_get_events(a):
			if e is InputEventMouseButton:
				if not _stripped.has(a):
					_stripped[a] = []
				_stripped[a].append(e)
				buttons_seen[e.button_index] = true
	# If a touch is what switched touch on (a device not known to have a touch
	# screen), it has already been turned into a mouse click and will throw one
	# block. Let go of it while the buttons are still mapped, so Create isn't
	# left held, and unmap them a frame later, once the releases are through.
	for b: int in buttons_seen:
		var up := InputEventMouseButton.new()
		up.button_index = b as MouseButton
		up.pressed = false
		up.device = InputEvent.DEVICE_ID_EMULATION
		Input.parse_input_event(up)
	_erase_stripped.call_deferred()


static func _erase_stripped() -> void:
	if _mouse_in_use:
		return
	for a: StringName in _stripped:
		for e in _stripped[a]:
			if InputMap.action_has_event(a, e):
				InputMap.action_erase_event(a, e)


static func restore_mouse_buttons() -> void:
	for a: StringName in _stripped:
		for e in _stripped[a]:
			if not InputMap.action_has_event(a, e):
				InputMap.action_add_event(a, e)
	_stripped.clear()


func _process(_delta: float) -> void:
	if visible != active:
		visible = active
	if active:
		_layout()
		_canvas.queue_redraw()


# ------------------------------------------------------------------- draw ---

func _draw_controls() -> void:
	var font := ThemeDB.fallback_font
	# Stick
	var stick_held := _fingers.values().has("stick")
	_canvas.draw_circle(_stick_base, STICK_R + 6.0, FILL)
	_canvas.draw_arc(_stick_base, STICK_R + 6.0, 0, TAU, 32, RING, 1.0)
	_canvas.draw_circle(_stick_knob, 11.0, LIT if stick_held else RING)
	# Aim pad, with the player's current aim shown on it
	var c := aim_centre()
	_canvas.draw_circle(c, AIM_R, FILL)
	_canvas.draw_arc(c, AIM_R, 0, TAU, 40, RING, 1.0)
	_canvas.draw_arc(c, AIM_R * AIM_DEAD, 0, TAU, 16, Color(1, 1, 1, 0.2), 1.0)
	if _player and "aim_dir" in _player:
		var tip := c + (_player.aim_dir as Vector2) * (AIM_R - 7.0)
		_canvas.draw_line(c, tip, Color(1, 0.85, 0.4, 0.75), 2.0)
		_canvas.draw_circle(tip, 4.0, Color(1, 0.85, 0.4, 0.85))
	if _fingers.values().has("aim"):
		_canvas.draw_circle(c + _aim_knob * AIM_R, 8.0, LIT)
	_label(font, c + Vector2(0, AIM_R + 9.0), "AIM")
	# Buttons
	for n: String in buttons:
		var b: Dictionary = buttons[n]
		var held := _fingers.values().has(n)
		_canvas.draw_circle(b.centre, b.r, LIT if held else FILL)
		_canvas.draw_arc(b.centre, b.r, 0, TAU, 32, RING, 1.0)
		_label(font, b.centre + Vector2(0, 3), b.label)


func _label(font: Font, at: Vector2, s: String) -> void:
	var size := 8
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_canvas.draw_string(font, at - Vector2(w * 0.5, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, TEXT)
