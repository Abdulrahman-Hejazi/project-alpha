extends Node
## Autoload. Owns which level is current and how the player moves between them.
##
## The POC is 5 levels (see game_design_doc.md); only the first two exist so far,
## so `LEVELS` is deliberately short and finishing the last one returns to the menu.

const MENU := "res://scenes/main_menu.tscn"
const SANDBOX := "res://scenes/test_level.tscn"

const LEVELS: Array[String] = [
	"res://scenes/levels/level_01.tscn",
	"res://scenes/levels/level_02.tscn",
]

signal level_changed(index: int)

var current := -1


func start_game() -> void:
	current = -1
	next_level()


func next_level() -> void:
	current += 1
	if current >= LEVELS.size():
		# Out of levels: the POC is over, so hand the player back to the menu
		# rather than dead-ending on a black screen.
		to_menu()
		return
	level_changed.emit(current)
	_go(LEVELS[current])


func to_menu() -> void:
	current = -1
	_go(MENU)


func open_sandbox() -> void:
	current = -1
	_go(SANDBOX)


func _go(path: String) -> void:
	# Deferred: a scene swap can't happen while the tree is busy processing the
	# very node that asked for it (a door's Area2D callback, say).
	get_tree().change_scene_to_file.call_deferred(path)
