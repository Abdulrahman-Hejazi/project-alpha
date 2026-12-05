extends Control
## Level select: one tier at a time, five tiles, a details panel.
##
## Built to `blender/project-alpha/level-select/SPEC.md` (FX & UI Designer's
## redesign). Every number below is the spec's, on the 480x270 base canvas with
## top-left coordinates; the whole screen is one `Screen` control that draws
## itself and hit-tests its own rects, so the layout is the spec's table rather
## than a container tree that only approximates it.
##
## Focus is ours, not Godot's: four groups top to bottom (Back, Tabs, Tiles,
## the PLAY / GO TO button) moved by the `ui_*` actions in `_input`, before the
## GUI sees them. Mouse hover and clicks go through `Screen.gui_input`; touch is
## told apart from the mouse by the emulated-mouse device id, so a first tap
## focuses a tile and a second tap starts it.
##
## Everything it shows comes from GameFlow (catalogue, records, unlock rules),
## so a level added to `levels/catalogue.cfg` appears here with no wiring.

const TIER_NAMES: Array[String] = [
	"Tutorial", "Builder", "Make and Unmake", "Crates", "Weight",
	"Clockwork", "Return Fire", "Pressure", "Cut and Spark", "Mastery",
]

const C_TEXT := Color("#d9d5e7")
const C_WHITE := Color(1, 1, 1)
const C_GOLD := Color("#f5b43c")
const C_HINT := Color(0.604, 0.592, 0.722)
const C_DISABLED := Color(0.45, 0.44, 0.55)

const TEX_TILE := preload("res://assets/ui/level_tile.png")
const TEX_TILE_FOCUS := preload("res://assets/ui/level_tile_focus.png")
const TEX_STAR := preload("res://assets/ui/star.png")
const TEX_SHARD := preload("res://assets/ui/shard.png")
const TEX_LOCK := preload("res://assets/ui/lock.png")
const TEX_TAB := preload("res://assets/ui/tier_tab.png")
const TEX_PANEL := preload("res://assets/ui/panel_frame.png")
const TEX_PIP := preload("res://assets/ui/progress_pip.png")
const TEX_MARKER := preload("res://assets/ui/next_marker.png")

const BACK_RECT := Rect2(4, 5, 45, 16)
const ARROW_PREV := Vector2(130, 34)
const ARROW_NEXT := Vector2(345, 34)
const TAB_X := 142
const TAB_Y := 32
const HEADER := Rect2(64, 50, 352, 28)
const TILE_X := 64
const TILE_Y := 94
const TILE_STEP := 72
const TILE_SIZE := Vector2(64, 52)
const DETAILS := Rect2(64, 158, 352, 68)
const PLAY_RECT := Rect2(356, 206, 52, 14)
const GOTO_RECT := Rect2(324, 206, 84, 14)
const SWIPE_MIN := 24.0

const HINT_KEYBOARD := "Arrows choose    Q / E tier    Enter play    Esc back"
const HINT_GAMEPAD := "D-pad choose    LB / RB tier    A play    B back"

## Which focus group has the focus: "back", "tabs", "tiles" or "action".
var group := "tiles"
## The tier being shown, zero-based.
var tier := 0
## The focused column (0-4) in the tile row.
var column := 0
## The last input device: "keyboard", "gamepad" or "touch".
var device := "touch" if OS.has_feature("mobile") else "keyboard"

var _screen: Control
var _font: Font
var _panel_box: StyleBoxTexture
var _button_box: StyleBoxTexture
var _shake := 0.0
var _shake_column := -1
var _clock := 0.0
var _touch_start := Vector2.INF
var _swiped := false
var _tapped := -1


func _ready() -> void:
	_font = get_theme_font("font", "Label")
	_panel_box = StyleBoxTexture.new()
	_panel_box.texture = TEX_PANEL
	_panel_box.set_texture_margin_all(4)
	_button_box = StyleBoxTexture.new()
	var tab_open := AtlasTexture.new()
	tab_open.atlas = TEX_TAB
	tab_open.region = Rect2(16, 0, 16, 13)
	_button_box.texture = tab_open
	_button_box.set_texture_margin_all(3)

	_screen = Control.new()
	_screen.name = "Screen"
	_screen.set_anchors_preset(Control.PRESET_CENTER)
	_screen.offset_left = -240
	_screen.offset_top = -135
	_screen.offset_right = 240
	_screen.offset_bottom = 135
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.draw.connect(_draw_screen)
	_screen.gui_input.connect(_screen_input)
	add_child(_screen)

	var start := _start_level()
	tier = GameFlow.tier_of(start)
	column = start - tier * GameFlow.LEVELS_PER_TIER
	group = "action" if not GameFlow.is_tier_unlocked(tier) else "tiles"


func _process(delta: float) -> void:
	_clock += delta
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta)
	_screen.queue_redraw()


# ------------------------------------------------------------------ model ---

## The level to show on open: the next one to play, else the last one played,
## else level 1.
func _start_level() -> int:
	var n := next_level()
	if n >= 0:
		return n
	if GameFlow.current >= 0 and GameFlow.current < GameFlow.LEVELS.size():
		return GameFlow.current
	return 0


## The first level that is open and not done (the marker's level), or -1.
func next_level() -> int:
	for i in GameFlow.LEVELS.size():
		if GameFlow.is_unlocked(i) and not GameFlow.is_done(i):
			return i
	return -1


func tier_count() -> int:
	return maxi(1, GameFlow.tier_count())


func tier_size(t: int) -> int:
	return clampi(GameFlow.LEVELS.size() - t * GameFlow.LEVELS_PER_TIER, 0, GameFlow.LEVELS_PER_TIER)


## The global index of a column in the shown tier, or -1 past the end.
func level_at(col: int) -> int:
	var i := tier * GameFlow.LEVELS_PER_TIER + col
	return i if col >= 0 and col < tier_size(tier) else -1


func focused_level() -> int:
	return level_at(column)


func tier_name(t: int) -> String:
	return TIER_NAMES[t] if t >= 0 and t < TIER_NAMES.size() else "Tier %d" % (t + 1)


func _tier_stars(t: int) -> Vector2i:
	var got := 0
	var most := 0
	for c in tier_size(t):
		var i := t * GameFlow.LEVELS_PER_TIER + c
		got += GameFlow.stars(i)
		most += GameFlow.max_stars(i)
	return Vector2i(got, most)


## The action button on screen now: "play", "goto" or "".
func action() -> String:
	if not GameFlow.is_tier_unlocked(tier):
		return "goto" if tier > 0 else ""
	var i := focused_level()
	return "play" if i >= 0 and GameFlow.is_unlocked(i) else ""


# ------------------------------------------------------------------ input ---

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_set_device("touch")
		_touch(event)
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if event is InputEventJoypadMotion and absf(event.axis_value) < 0.5:
			return
		_set_device("gamepad")
	elif event is InputEventKey and not TouchControls.is_system_key(event):
		_set_device("keyboard")
	# Android Back reaches here as a ui_cancel action (GameFlow.go_back).
	if event is InputEventAction and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		GameFlow.to_menu()
		return
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if not event.is_pressed():
		return
	var handled := true
	# A and B are in ui_accept / ui_cancel (project.godot), so the spec's
	# "A play, B back" needs nothing of its own here.
	if event.is_action_pressed("ui_cancel"):
		GameFlow.to_menu()
	elif event.is_action_pressed("ui_tier_prev"):
		change_tier(tier - 1)
	elif event.is_action_pressed("ui_tier_next"):
		change_tier(tier + 1)
	elif event.is_action_pressed("ui_left", true):
		_left_right(-1)
	elif event.is_action_pressed("ui_right", true):
		_left_right(1)
	elif event.is_action_pressed("ui_up", true):
		_up()
	elif event.is_action_pressed("ui_down", true):
		_down()
	elif event.is_action_pressed("ui_accept"):
		_accept()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _set_device(d: String) -> void:
	device = d


func _left_right(step: int) -> void:
	match group:
		"tiles":
			var c := column + step
			if c < 0:
				if tier > 0:
					change_tier(tier - 1)
					column = tier_size(tier) - 1
			elif c >= tier_size(tier):
				if tier < tier_count() - 1:
					change_tier(tier + 1)
					column = 0
			else:
				column = c
		"tabs":
			change_tier(tier + step)


func _up() -> void:
	match group:
		"tiles":
			group = "tabs"
		"tabs":
			group = "back"
		"action":
			group = "tiles"


func _down() -> void:
	match group:
		"back":
			group = "tabs"
		"tabs":
			group = "tiles"
			var n := next_level()
			column = n - tier * GameFlow.LEVELS_PER_TIER if n >= 0 and GameFlow.tier_of(n) == tier else 0
		"tiles":
			if action() != "":
				group = "action"


func _accept() -> void:
	match group:
		"back":
			GameFlow.to_menu()
		"tiles":
			start_focused()
		"action":
			_press_action()


func _press_action() -> void:
	match action():
		"play":
			start_focused()
		"goto":
			go_to_previous_tier()


## Start the focused level, or shake the tile if it is locked.
func start_focused() -> void:
	var i := focused_level()
	if i < 0:
		return
	if GameFlow.is_unlocked(i):
		GameFlow.start_level(i)
	else:
		_shake = 0.25
		_shake_column = column


## Show tier `t` (clamped), keeping the column. A locked tier hands the focus
## to its GO TO button if the tiles had it, as the spec's default.
func change_tier(t: int) -> void:
	t = clampi(t, 0, tier_count() - 1)
	if t == tier:
		return
	tier = t
	column = mini(column, tier_size(tier) - 1)
	if group == "action" and action() == "":
		group = "tiles"


## The spec's 84x14 GO TO button, grown to the left when the tier name needs
## more room; its right edge stays at x 408.
func goto_rect() -> Rect2:
	var w := maxf(GOTO_RECT.size.x, _width("GO TO %s" % tier_name(tier - 1).to_upper(), 8) + 12)
	return Rect2(GOTO_RECT.end.x - w, GOTO_RECT.position.y, w, GOTO_RECT.size.y)


func go_to_previous_tier() -> void:
	if tier <= 0:
		return
	change_tier(tier - 1)
	group = "tiles"
	var n := next_level()
	column = n - tier * GameFlow.LEVELS_PER_TIER if n >= 0 and GameFlow.tier_of(n) == tier else 0


# ---------------------------------------------------------- mouse / touch ---

func tile_rect(col: int) -> Rect2:
	return Rect2(Vector2(TILE_X + col * TILE_STEP, TILE_Y), TILE_SIZE)


## Tabs take a 20x20 hit area centred on the 16x13 art.
func tab_rect(t: int) -> Rect2:
	return Rect2(TAB_X + t * 20 - 2, TAB_Y - 4, 20, 20)


func _hit_tile(p: Vector2) -> int:
	for c in tier_size(tier):
		if tile_rect(c).has_point(p):
			return c
	return -1


func _hit_tab(p: Vector2) -> int:
	for t in tier_count():
		if tab_rect(t).has_point(p):
			return t
	return -1


func _screen_input(event: InputEvent) -> void:
	var emulated: bool = event.device == InputEvent.DEVICE_ID_EMULATION
	if event is InputEventMouseMotion:
		if emulated:
			return
		var c := _hit_tile(event.position)
		if c >= 0:
			group = "tiles"
			column = c
	elif event is InputEventMouseButton and event.pressed:
		if emulated:
			return   # touch is handled from the touch events themselves
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT:
				if _row_rect().has_point(event.position):
					change_tier(tier - 1)
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT:
				if _row_rect().has_point(event.position):
					change_tier(tier + 1)
			MOUSE_BUTTON_LEFT:
				_click(event.position, false)


func _row_rect() -> Rect2:
	return Rect2(TILE_X - 4, TILE_Y - 8, 5 * TILE_STEP, TILE_SIZE.y + 12)


## A click (or a tap, when `tap` is set) at a point on the 480x270 canvas.
func _click(p: Vector2, tap: bool) -> void:
	if BACK_RECT.has_point(p):
		GameFlow.to_menu()
		return
	if Rect2(ARROW_PREV - Vector2(4, 4), Vector2(14, 16)).has_point(p):
		change_tier(tier - 1)
		return
	if Rect2(ARROW_NEXT - Vector2(4, 4), Vector2(14, 16)).has_point(p):
		change_tier(tier + 1)
		return
	var t := _hit_tab(p)
	if t >= 0:
		change_tier(t)
		group = "tabs"
		return
	var c := _hit_tile(p)
	if c >= 0:
		var again := c == column and group == "tiles"
		group = "tiles"
		column = c
		# A click starts it (or shakes it, if locked); a tap only focuses, and
		# a second tap on the same tile does what the click does.
		if not tap or (again and _tapped == c):
			start_focused()
		_tapped = c
		return
	var a := action()
	if a == "play" and PLAY_RECT.has_point(p) or a == "goto" and goto_rect().has_point(p):
		group = "action"
		_press_action()


func _to_canvas(p: Vector2) -> Vector2:
	return _screen.get_global_transform_with_canvas().affine_inverse() * p


func _touch(event: InputEvent) -> void:
	var p := _to_canvas(event.position)
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_start = p
			_swiped = false
		else:
			if not _swiped and _touch_start != Vector2.INF:
				_click(p, true)
			_touch_start = Vector2.INF
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and _touch_start != Vector2.INF and not _swiped:
		var dx := p.x - _touch_start.x
		if absf(dx) > SWIPE_MIN and _row_rect().has_point(_touch_start):
			_swiped = true
			change_tier(tier + (1 if dx < 0 else -1))
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------- draw ---

func _text(s: String, x: float, y: float, col: Color, size := 8, align := HORIZONTAL_ALIGNMENT_LEFT) -> float:
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var left := x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		left = x - floorf(w / 2.0)
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		left = x - w
	_screen.draw_string(_font, Vector2(left, y + _font.get_ascent(size)), s,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	return w


func _width(s: String, size := 8) -> float:
	return _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _frame(tex: Texture2D, index: int, w: int, at: Vector2) -> void:
	_screen.draw_texture_rect_region(tex, Rect2(at, Vector2(w, tex.get_height())),
		Rect2(index * w, 0, w, tex.get_height()))


func _draw_screen() -> void:
	# Top bar.
	_text("< Back", 8, 9, C_GOLD if group == "back" else C_TEXT)
	_text("SELECT LEVEL", 240, 6, C_GOLD, 16, HORIZONTAL_ALIGNMENT_CENTER)
	var total := "%d/%d" % [_total_stars().x, _total_stars().y]
	var tw := _text(total, 472, 9, C_TEXT, 8, HORIZONTAL_ALIGNMENT_RIGHT)
	_frame(TEX_STAR, 1, 9, Vector2(472 - tw - 11, 8))

	# Tier arrows and tabs.
	_text("<", ARROW_PREV.x, ARROW_PREV.y, C_DISABLED if tier <= 0 else C_TEXT)
	_text(">", ARROW_NEXT.x, ARROW_NEXT.y, C_DISABLED if tier >= tier_count() - 1 else C_TEXT)
	for t in tier_count():
		var x := TAB_X + t * 20
		var open := GameFlow.is_tier_unlocked(t)
		var complete := open and GameFlow.done_in_tier(t) == tier_size(t)
		var f := 3 if t == tier else (2 if complete else (1 if open else 0))
		_frame(TEX_TAB, f, 16, Vector2(x, TAB_Y))
		var col := C_DISABLED if not open else (C_GOLD if t == tier or complete else C_TEXT)
		_text(str(t + 1), x + 8 + (1 if t == 9 else 0), TAB_Y + 3, col, 8, HORIZONTAL_ALIGNMENT_CENTER)
		if group == "tabs" and t == tier:
			_screen.draw_rect(Rect2(x - 1.5, TAB_Y - 1.5, 19, 16), C_GOLD, false, 1.0)

	_draw_header()
	_draw_tiles()
	_draw_details()

	if device != "touch":
		_text(HINT_GAMEPAD if device == "gamepad" else HINT_KEYBOARD, 240, 254, C_HINT,
			8, HORIZONTAL_ALIGNMENT_CENTER)


func _total_stars() -> Vector2i:
	var got := 0
	var most := 0
	for i in GameFlow.LEVELS.size():
		got += GameFlow.stars(i)
		most += GameFlow.max_stars(i)
	return Vector2i(got, most)


func header_lines() -> PackedStringArray:
	var size := tier_size(tier)
	var done := GameFlow.done_in_tier(tier)
	var st := _tier_stars(tier)
	var line1 := "%d/%d done   %d/%d stars" % [done, size, st.x, st.y]
	var line2: String
	if not GameFlow.is_tier_unlocked(tier):
		line2 = "opens at %d/%d in %s" % [GameFlow.TIER_UNLOCK_AT, tier_size(tier - 1), tier_name(tier - 1)]
	elif done == size:
		line2 = "all done"
	elif tier == 0:
		line2 = "play them in order"
	elif tier >= tier_count() - 1:
		line2 = "final tier"
	elif GameFlow.is_tier_unlocked(tier + 1):
		line2 = "%s is open" % tier_name(tier + 1)
	else:
		line2 = "%d more to open %s" % [GameFlow.TIER_UNLOCK_AT - done, tier_name(tier + 1)]
	return PackedStringArray([line1, line2])


func _draw_header() -> void:
	_panel_box.draw(_screen.get_canvas_item(), HEADER)
	var locked := not GameFlow.is_tier_unlocked(tier)
	var x := HEADER.position.x + 8
	if locked:
		_screen.draw_texture(TEX_LOCK, Vector2(x, 59))
		x += 13
	x += _text("TIER %d" % (tier + 1), x, 60, C_HINT) + 6
	var lines := header_lines()
	var right := 408.0 - maxf(_width(lines[0], 8), _width(lines[1], 8)) - 6
	# The spec's 16 px, unless the name would run into the lines on the right
	# ("MAKE AND UNMAKE" on a locked tier does): then 8 px, centred on its row.
	var name := tier_name(tier).to_upper()
	var col := C_DISABLED if locked else C_GOLD
	if x + _width(name, 16) <= right:
		_text(name, x, 55, col, 16)
	else:
		_text(name, x, 60, col)
	_text(lines[0], 408, 55, C_TEXT, 8, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(lines[1], 408, 65, C_HINT, 8, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_tiles() -> void:
	var next := next_level()
	for c in tier_size(tier):
		var i := tier * GameFlow.LEVELS_PER_TIER + c
		var r := tile_rect(c)
		if c == _shake_column and _shake > 0.0:
			r.position.x += roundf(sin(_shake * 60.0) * 2.0)
		var open := GameFlow.is_unlocked(i)
		var done := GameFlow.is_done(i)
		_frame(TEX_TILE, 1 if done else (0 if open else 2), 64, r.position)
		var cx := r.position.x + 32
		var num_col := C_WHITE if open and not done else (C_TEXT if done else C_DISABLED)
		_text(str(i + 1), cx, r.position.y + 10, num_col, 16, HORIZONTAL_ALIGNMENT_CENTER)
		if not open:
			_screen.draw_texture(TEX_LOCK, Vector2(cx - 4, r.position.y + 35))
		else:
			_draw_star_row(i, cx, r.position.y + 36)
		if group == "tiles" and c == column:
			_screen.draw_texture(TEX_TILE_FOCUS, r.position)
		if i == next:
			var bob := 1.0 if fmod(_clock, 0.5) < 0.25 else 0.0
			_screen.draw_texture(TEX_MARKER, Vector2(cx - 4, 87 - bob))


func _draw_star_row(i: int, cx: float, y: float) -> void:
	var shard := GameFlow.LEVEL_HAS_SHARD[i]
	var n := 3 if shard else 2
	var x := cx - floorf((n * 9 + (n - 1) * 2) / 2.0)
	_frame(TEX_STAR, 1 if GameFlow.is_done(i) else 0, 9, Vector2(x, y))
	_frame(TEX_STAR, 1 if GameFlow.has_par_star(i) else 0, 9, Vector2(x + 11, y))
	if shard:
		_frame(TEX_SHARD, 1 if GameFlow.has_shard_found(i) else 0, 9, Vector2(x + 22, y))


func _button(r: Rect2, label: String, focused: bool) -> void:
	_button_box.draw(_screen.get_canvas_item(), r)
	if focused:
		var fb := get_theme_stylebox("focus", "Button")
		if fb:
			fb.draw(_screen.get_canvas_item(), r)
	_text(label, r.position.x + r.size.x / 2.0, r.position.y + 2, C_GOLD, 8, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_details() -> void:
	_panel_box.draw(_screen.get_canvas_item(), DETAILS)
	if not GameFlow.is_tier_unlocked(tier):
		_draw_locked_tier()
		return
	var i := focused_level()
	if i < 0:
		return
	var open := GameFlow.is_unlocked(i)
	_text("LEVEL %d" % (i + 1), 72, 165, C_HINT)
	# The title alone ("LEVEL n" is the line above), at 16 px if it fits before
	# the goals column, else 8 px.
	var title: String = GameFlow.LEVEL_TITLES[i]
	var name_col := C_WHITE if open else C_DISABLED
	if _width(title, 16) <= 260 - 72 - 8:
		_text(title, 72, 175, name_col, 16)
	else:
		_text(title, 72, 180, name_col)
	var budget: int = GameFlow.LEVEL_BUDGET[i]
	_text("Blocks  %s" % (str(budget) if budget >= 0 else "no limit"), 72, 199, C_TEXT)
	var best: int = int(GameFlow.record(i).get("best_creates", -1))
	_text("Best  %s" % (str(best) if GameFlow.is_done(i) and best >= 0 else "-"), 72, 209, C_TEXT)
	if not open:
		_screen.draw_texture(TEX_LOCK, Vector2(260, 165))
		_text("Locked", 273, 165, C_TEXT)
		var y := 177.0
		for line in _wrap(locked_reason(i), 148):
			_text(line, 260, y, C_HINT)
			y += 10
		return
	_goal(165, TEX_STAR, GameFlow.is_done(i), "Finish")
	var par: int = GameFlow.LEVEL_PAR[i]
	var par_text := "No blocks" if par == 0 else ("%d block%s or fewer" % [par, "" if par == 1 else "s"])
	if par < 0:
		par_text = "Any number of blocks"
	_goal(177, TEX_STAR, GameFlow.has_par_star(i), par_text)
	if GameFlow.LEVEL_HAS_SHARD[i]:
		_goal(189, TEX_SHARD, GameFlow.has_shard_found(i), "Find the shard")
	else:
		_text("No shard here", 273, 189, C_DISABLED)
	_text(level_status(i), 260, 209, C_HINT)
	_button(PLAY_RECT, "PLAY", group == "action")


func _goal(y: float, tex: Texture2D, earned: bool, label: String) -> void:
	_frame(tex, 1 if earned else 0, 9, Vector2(260, y - 1))
	_text(label, 273, y, C_TEXT if earned else C_HINT)


func level_status(i: int) -> String:
	if not GameFlow.is_done(i):
		return "Start here" if i == 0 else "Not finished yet"
	return "All stars" if GameFlow.stars(i) >= GameFlow.max_stars(i) else "Finished"


## Why a level in an open tier is still locked.
func locked_reason(i: int) -> String:
	if tier == 0:
		return "Finish level %d first." % i
	var missing: Array[String] = []
	for j in range(tier * GameFlow.LEVELS_PER_TIER, i):
		if not GameFlow.is_done(j):
			missing.append(str(j + 1))
	if missing.size() == 2:
		return "Finish %s or %s to open this one." % [missing[0], missing[1]]
	return "Finish %d of %s to open this one." % [missing.size() - 1, ", ".join(missing)]


func _draw_locked_tier() -> void:
	var prev := tier_name(tier - 1)
	_screen.draw_texture(TEX_LOCK, Vector2(72, 166))
	_text("Locked", 86, 163, C_TEXT, 16)
	_text("Finish %d of the %d levels in %s to open this tier." % [GameFlow.TIER_UNLOCK_AT,
		tier_size(tier - 1), prev], 72, 185, C_TEXT)
	var x := 72.0
	x += _text("%s:" % prev, x, 199, C_HINT) + 5
	var done := GameFlow.done_in_tier(tier - 1)
	for k in tier_size(tier - 1):
		_frame(TEX_PIP, 1 if GameFlow.is_done((tier - 1) * GameFlow.LEVELS_PER_TIER + k) else 0, 7,
			Vector2(x, 199))
		x += 9
	_text("%d/%d done  -  %d more" % [done, tier_size(tier - 1), maxi(0, GameFlow.TIER_UNLOCK_AT - done)],
		x + 2, 199, C_HINT)
	_button(goto_rect(), "GO TO %s" % prev.to_upper(), group == "action")


func _wrap(s: String, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in s.split(" "):
		var t := word if line == "" else line + " " + word
		if _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x > width and line != "":
			out.append(line)
			line = word
		else:
			line = t
	if line != "":
		out.append(line)
	return out
