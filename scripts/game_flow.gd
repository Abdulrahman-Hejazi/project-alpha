extends Node
## Autoload. Owns which level is current, which levels the player has unlocked,
## and what happens when they die.
##
## The POC is the 5 levels of game_design_doc.md's level structure. Finishing the
## last one returns to the menu - there is no ending screen yet.

const MENU := "res://scenes/main_menu.tscn"
const SANDBOX := "res://scenes/test_level.tscn"
const DEATH := "res://scenes/death_screen.tscn"
const LEVEL_SELECT := "res://scenes/level_select.tscn"
const SAVE_PATH := "user://progress.cfg"

## `current` for the sandbox. It is a real place you can die in, but it is not a
## level, so it needs an identity of its own: clamping it to 0 made the death
## screen call it level 1 and sent Retry into the tutorial.
const SANDBOX_INDEX := -2

const LEVELS: Array[String] = [
	"res://scenes/levels/level_01.tscn",
	"res://scenes/levels/level_02.tscn",
	"res://scenes/levels/level_03.tscn",
	"res://scenes/levels/level_04.tscn",
	"res://scenes/levels/level_05.tscn",
]

## Titles from the doc's level structure, so the menu and the death screen name
## the fight rather than just numbering it.
const LEVEL_TITLES: Array[String] = [
	"Tutorial",
	"Gunners",
	"Mixed Squad",
	"First Mage",
	"Boss",
]

signal level_changed(index: int)
signal unlocked_changed(highest: int)

## Index of the current level, or -1 in the menu / sandbox / death screen.
var current := -1
## Highest level index the player has reached. 0 means only level 1 is playable.
var unlocked := 0
## Which level the player just died on, for the death screen to name.
var died_on := 0
## How they died: "fall" or "damage". The death screen says which.
var died_cause := "fall"


func _ready() -> void:
	_load_progress()


# ------------------------------------------------------------- navigation ---

## Play from the furthest level reached.
func start_game() -> void:
	start_level(unlocked)


func start_level(index: int) -> void:
	if index < 0 or index >= LEVELS.size():
		to_menu()
		return
	current = index
	_unlock(index)
	level_changed.emit(index)
	_go(LEVELS[index])


func next_level() -> void:
	if current + 1 >= LEVELS.size():
		# Out of levels: the POC is over, so hand the player back to the menu
		# rather than dead-ending on a black screen.
		to_menu()
		return
	start_level(current + 1)


func to_menu() -> void:
	current = -1
	_go(MENU)


func to_level_select() -> void:
	current = -1
	_go(LEVEL_SELECT)


func open_sandbox() -> void:
	current = SANDBOX_INDEX
	_go(SANDBOX)


## Called by the player on death. The run ends here, but the level does not: the
## death screen offers a retry, so dying costs you the level rather than the
## session. There are no checkpoints - a level is the unit you replay.
func player_died(cause := "fall") -> void:
	died_on = current if current == SANDBOX_INDEX else maxi(current, 0)
	died_cause = cause
	current = -1
	_go(DEATH)


## Replay the level that just killed the player.
func retry_level() -> void:
	if died_on == SANDBOX_INDEX:
		open_sandbox()
		return
	start_level(died_on)


func level_name(index: int) -> String:
	if index == SANDBOX_INDEX:
		return "the Sandbox"
	if index < 0 or index >= LEVEL_TITLES.size():
		return "Level %d" % (index + 1)
	return "Level %d - %s" % [index + 1, LEVEL_TITLES[index]]


func _go(path: String) -> void:
	# Deferred: a scene swap can't happen while the tree is busy processing the
	# very node that asked for it (a door's Area2D callback, say).
	get_tree().change_scene_to_file.call_deferred(path)


# --------------------------------------------------------------- progress ---

func _unlock(index: int) -> void:
	if index <= unlocked:
		return
	unlocked = index
	unlocked_changed.emit(unlocked)
	_save_progress()


func _save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "unlocked", unlocked)
	cfg.save(SAVE_PATH)


func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	unlocked = clampi(int(cfg.get_value("progress", "unlocked", 0)), 0, LEVELS.size() - 1)


## For testing and for a "reset progress" option later.
func reset_progress() -> void:
	unlocked = 0
	unlocked_changed.emit(unlocked)
	_save_progress()
