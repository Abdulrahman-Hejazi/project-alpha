extends Node
## The input the player last used: "keyboard" (keyboard and mouse), "gamepad"
## or "touch". On-screen wording that names a control follows it, and changes
## live when the player picks up a different one.
##
## The rules are the touch controls' own (TouchControls._hands_back): a touch
## means touch; a key, a real mouse, a pad button or a stick pushed past half
## means one of the others. The phone's Back and volume keys and the mouse
## events Godot makes up from fingers count as nothing. A touch device starts
## in touch, as its controls do.
##
## Text picks its wording with `{keyboard|gamepad|touch}` groups, for example
## "{Shift|RB|GRD}  guards" - see `pick()`. Level hints use them in the
## .lvl files.

signal changed(mode: String)

const MODES: Array[String] = ["keyboard", "gamepad", "touch"]

var mode := "keyboard"

var _group := RegEx.create_from_string("\\{([^{}|]*)\\|([^{}|]*)\\|([^{}|]*)\\}")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if TouchControls.active or (OS.has_feature("mobile") and TouchControls.touchscreen):
		mode = "touch"


func _input(event: InputEvent) -> void:
	var to := ""
	if event is InputEventScreenTouch:
		if event.pressed:
			to = "touch"
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if TouchControls._hands_back(event):
			to = "gamepad"
	elif TouchControls._hands_back(event):
		to = "keyboard"
	if to != "":
		set_mode(to)


func set_mode(to: String) -> void:
	if to == mode or not MODES.has(to):
		return
	mode = to
	changed.emit(mode)


## `text` with each `{keyboard|gamepad|touch}` group replaced by the part for
## `for_mode` (the current mode when left empty). Text without groups is
## returned as it is.
func pick(text: String, for_mode := "") -> String:
	var m := mode if for_mode == "" else for_mode
	var k := MODES.find(m) + 1
	if k <= 0:
		k = 1
	var out := text
	for r in _group.search_all(text):
		out = out.replace(r.get_string(), r.get_string(k))
	return out


## Sets `node.text` (or another property) from `raw` now and again whenever
## the mode changes, for as long as the node lives.
func bind(node: Object, raw: String, property := "text") -> void:
	node.set(property, pick(raw))
	node.set_meta("input_mode_raw_" + property, raw)
	var cb := func(m: String) -> void:
		if is_instance_valid(node):
			node.set(property, pick(raw, m))
	changed.connect(cb)
	if node is Node:
		node.tree_exiting.connect(func() -> void:
			if changed.is_connected(cb):
				changed.disconnect(cb), CONNECT_ONE_SHOT)
