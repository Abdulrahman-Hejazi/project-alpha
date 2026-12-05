class_name PauseMenu
extends CanvasLayer
## The in-level pause menu: Resume, Restart, Leave. Opened by the HUD's pause
## button, by Android's Back gesture, and by the app going to the background
## (a phone call shouldn't kill a run). Built for touch, but it works with the
## mouse and, through focus, with the keyboard and pad as well.
## PLACEHOLDER ART: plain themed buttons on a dim panel.

var _resume: Button = null


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("pause_menu")
	visible = false

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var box := VBoxContainer.new()
	box.name = "Box"
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 6)
	add_child(box)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	_resume = _button(box, "Resume", close)
	_button(box, "Restart", _restart)
	_button(box, "Leave", _leave)


func _button(box: Control, text: String, call: Callable) -> Button:
	var b := Button.new()
	b.name = text
	b.text = text
	b.custom_minimum_size = Vector2(110, 24)
	b.pressed.connect(call)
	box.add_child(b)
	return b


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	visible = true
	get_tree().paused = true
	_resume.grab_focus()


func close() -> void:
	visible = false
	get_tree().paused = false


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("leave_level"):
		close()
		get_viewport().set_input_as_handled()


func _restart() -> void:
	close()
	GameFlow.restart_level()


## Leave the way Esc does: a puzzle level goes back to the picker, anything
## else to the main menu.
func _leave() -> void:
	close()
	var n: Node = get_parent()
	while n and not n.has_method("_leave"):
		n = n.get_parent()
	if n:
		n._leave()
	else:
		GameFlow.to_menu()
