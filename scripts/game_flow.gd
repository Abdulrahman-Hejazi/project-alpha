extends Node
## Autoload. Owns which level is current, which levels the player has unlocked,
## and what happens when they die.
##
## The chain is five levels - a puzzle tutorial, one new idea each, no enemies -
## and finishing the last one shows the victory screen. They are also the levels
## that teach the two hands, so their order is the order the verbs arrive in.

const MENU := "res://scenes/main_menu.tscn"
const SANDBOX := "res://scenes/test_level.tscn"
const DEATH := "res://scenes/death_screen.tscn"
const LEVEL_SELECT := "res://scenes/level_select.tscn"
const VICTORY := "res://scenes/victory_screen.tscn"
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

## One per level, so the menu and the death screen name the room rather than
## just numbering it. The old titles named the encounter - "Gunners", "Mixed
## Squad", "Boss" - because the levels were a combat run. They are a puzzle
## tutorial now, with nothing in them to fight, so each is named for the thing
## it teaches.
const LEVEL_TITLES: Array[String] = [
	"First Steps",
	"The Ditch",
	"Unmake",
	"Down",
	"The Long Way",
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
## True while a scene change is queued but has not landed, so a second request
## in the same frame cannot overwrite the first one's bookkeeping.
var _leaving := false
## Health the player takes into the next level, or negative for "start full".
## Damage persists along the level chain: health belongs to the run, not to the
## level, so walking through an exit carries your wounds with you. Everything
## that is a fresh start - a new run, a retry, the sandbox, a level picked from
## the menu - clears it. Recovery is a planned pickup, not a free reset at the
## door (see TODO's health potions).
var carried_health := -1.0


func _ready() -> void:
	_load_progress()


# ------------------------------------------------------------- navigation ---

## Play from the furthest level reached.
func start_game() -> void:
	start_level(unlocked)


## `carry_health` is set only by next_level(). Every other way into a level is a
## fresh start and resets the player to full.
func start_level(index: int, carry_health := false) -> void:
	if index < 0 or index >= LEVELS.size():
		to_menu()
		return
	if not carry_health:
		carried_health = -1.0
	current = index
	_unlock(index)
	level_changed.emit(index)
	_go(LEVELS[index])


func next_level() -> void:
	# The sandbox is not on the level chain, so "the next one" is meaningless
	# there. Its exit is a way out rather than a way on: it returns to the menu.
	# Without this the index arithmetic below lands on -1 and reaches the menu
	# anyway, but by accident rather than on purpose.
	if current == SANDBOX_INDEX:
		to_menu()
		return
	if current + 1 >= LEVELS.size():
		# Out of levels: the run is finished. This used to go straight to the
		# menu, which made a full clear indistinguishable from pressing Esc.
		current = -1
		carried_health = -1.0
		_go(VICTORY)
		return
	# Walking through the exit is the one transition that keeps your health.
	# Read it off the player who is still standing in the doorway, before the
	# scene swap takes them with it.
	var player := get_tree().get_first_node_in_group("player")
	if player:
		carried_health = player.health
	start_level(current + 1, true)


func to_menu() -> void:
	current = -1
	carried_health = -1.0
	_go(MENU)


func to_level_select() -> void:
	current = -1
	carried_health = -1.0
	_go(LEVEL_SELECT)


func open_sandbox() -> void:
	current = SANDBOX_INDEX
	carried_health = -1.0
	_go(SANDBOX)


## Called by the player on death. The run ends here, but the level does not: the
## death screen offers a retry, so dying costs you the level rather than the
## session. There are no checkpoints - a level is the unit you replay.
func player_died(cause := "fall") -> void:
	# Already on the way somewhere. The only way to be mid-transition and dying
	# is to have reached the exit this same frame, and crossing it counts as
	# finishing the level - so the death that lands in the same breath does not
	# also take the run, and more importantly does not rewrite `current` and
	# `died_on` underneath the transition that is already queued.
	if _leaving:
		return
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


## Health for a Player entering a level: whatever survived the last one, or a
## negative number meaning "full". Reading it clears it, so a value left over
## from an abandoned transition cannot leak into some later level.
func take_carried_health() -> float:
	var carried := carried_health
	carried_health = -1.0
	return carried


func level_name(index: int) -> String:
	if index == SANDBOX_INDEX:
		return "the Sandbox"
	if index < 0 or index >= LEVEL_TITLES.size():
		return "Level %d" % (index + 1)
	return "Level %d - %s" % [index + 1, LEVEL_TITLES[index]]


## Queue a scene change, and refuse to queue a second one on top of it.
##
## `change_scene_to_file` is deferred, so between asking and arriving there is a
## window in which something else can ask too - and the loser of that race still
## mutates `current`, `died_on` and the save file on its way past. Dying in the
## same frame as reaching an exit did exactly that. The first request through
## wins; the latch lifts when the new scene is actually in place.
func _go(path: String) -> void:
	if _leaving:
		return
	_leaving = true
	get_tree().change_scene_to_file.call_deferred(path)
	_clear_leaving.call_deferred()


func _clear_leaving() -> void:
	# One more deferred hop: change_scene_to_file is itself deferred, so clearing
	# the latch in the same batch would lift it before the swap has happened.
	await get_tree().process_frame
	_leaving = false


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
		# A file that will not parse used to leave `unlocked` at whatever it
		# already was, which is an accident rather than a policy: the value it
		# kept was simply the default this autoload happened to start with.
		# Say it out loud instead - a save we cannot read is no save.
		unlocked = 0
		return
	unlocked = clampi(int(cfg.get_value("progress", "unlocked", 0)), 0, LEVELS.size() - 1)


## For testing and for a "reset progress" option later.
func reset_progress() -> void:
	unlocked = 0
	unlocked_changed.emit(unlocked)
	_save_progress()
