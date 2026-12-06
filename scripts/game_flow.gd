extends Node
## Autoload. Owns which level is current, what the player has finished, and what
## happens when they die.
##
## The levels are the 50-level puzzle chain in LEVEL_PLAN.md: ten tiers of five,
## each one a `.lvl` text file listed in `res://levels/catalogue.cfg` and built at
## runtime by `PuzzleLevel`. Reordering the game means editing the catalogue;
## nothing here, in the level select or in the save file is keyed by position.

const MENU := "res://scenes/main_menu.tscn"
const SANDBOX := "res://scenes/test_level.tscn"
const DEATH := "res://scenes/death_screen.tscn"
const LEVEL_SELECT := "res://scenes/level_select.tscn"
const VICTORY := "res://scenes/victory_screen.tscn"
## The one scene every catalogue level is built inside (see PuzzleLevel).
const PUZZLE_HOST := "res://scenes/puzzle_level.tscn"
const CATALOGUE := "res://levels/catalogue.cfg"
const LEVEL_DIR := "res://levels/data/"
const SAVE_PATH := "user://progress.cfg"
const SAVE_VERSION := 2
const LEVELS_PER_TIER := 5
## A tier opens once this many levels of the tier before it are done.
const TIER_UNLOCK_AT := 4

## `current` for the sandbox. It is a real place you can die in, but it is not a
## level, so it needs an identity of its own.
const SANDBOX_INDEX := -2

## The five hand-built scenes the game shipped with before the puzzle chain.
## They are no longer played - their ideas live on in tutorial levels 1-5 - but
## they stay on disk as fixtures: `test_gameplay`, `qa_tutorial` and `qa_probes`
## assert mechanics against their exact layouts, and those assertions are still
## worth having. (The old level 5 keeps BUG-01/02/03; it is a fixture, not a level.)
const LEGACY_LEVELS: Array[String] = [
	"res://scenes/levels/level_01.tscn",
	"res://scenes/levels/level_02.tscn",
	"res://scenes/levels/level_03.tscn",
	"res://scenes/levels/level_04.tscn",
	"res://scenes/levels/level_05.tscn",
]

## Filled from the catalogue at startup: `.lvl` paths, ids, titles and tiers,
## all in play order.
var LEVELS: Array[String] = []
var LEVEL_IDS: Array[String] = []
var LEVEL_TITLES: Array[String] = []
var LEVEL_TIERS: Array[int] = []
var LEVEL_PAR: Array[int] = []
## Blocks the level allows (`budget` in its header), -1 for no limit.
var LEVEL_BUDGET: Array[int] = []
var LEVEL_HAS_SHARD: Array[bool] = []

signal level_changed(index: int)
signal unlocked_changed(highest: int)
signal progress_changed

## Index of the current level, or -1 in the menu / sandbox / death screen.
var current := -1
## Highest level index the player may open. Kept for the menus and the suites;
## the real rule is `is_unlocked()`.
var unlocked := 0
## Which level the player just died on, for the death screen to name.
var died_on := 0
## How they died: "fall" or "damage". The death screen says which.
var died_cause := "fall"
var _leaving := false
## Health no longer carries between levels (D10: every puzzle starts full), so
## this is always negative now. Kept because Player still asks for it.
var carried_health := -1.0
## The shard of the level being played was picked up during this attempt.
var shard_taken := false
## Per-level records, keyed by level id:
## {"done": bool, "best_creates": int, "stars": int, "shard": bool}
var records := {}
## The last level finished, for the menus to show its result.
var last_result := {}
## False while a dev suite is running, so a headless test that walks through a
## door does not write into the player's real save file.
var persist := true


func _ready() -> void:
	persist = not _running_devtools()
	_load_catalogue()
	_load_progress()


func _running_devtools() -> bool:
	for a in OS.get_cmdline_args():
		if a.contains("devtools/") or a.contains("devtools\\"):
			return true
	return false


# -------------------------------------------------------------- catalogue ---

func _load_catalogue() -> void:
	LEVELS.clear()
	LEVEL_IDS.clear()
	LEVEL_TITLES.clear()
	LEVEL_TIERS.clear()
	LEVEL_PAR.clear()
	LEVEL_BUDGET.clear()
	LEVEL_HAS_SHARD.clear()
	var cfg := ConfigFile.new()
	if cfg.load(CATALOGUE) != OK:
		push_error("level catalogue missing: %s" % CATALOGUE)
		return
	for id: String in cfg.get_value("catalogue", "levels", []):
		var path := LEVEL_DIR + id + ".lvl"
		var data := LevelData.load_file(path)
		for e in data.errors:
			push_error("%s: %s" % [id, e])
		LEVELS.append(path)
		LEVEL_IDS.append(id)
		LEVEL_TITLES.append(data.title())
		LEVEL_TIERS.append(data.tier())
		LEVEL_PAR.append(data.get_int("par", -1))
		LEVEL_BUDGET.append(data.get_int("budget", -1))
		LEVEL_HAS_SHARD.append(data.has_shard())


func tier_count() -> int:
	return int(ceil(float(LEVELS.size()) / LEVELS_PER_TIER))


## Zero-based tier of a level, by position in the chain.
func tier_of(index: int) -> int:
	return index / LEVELS_PER_TIER


# ------------------------------------------------------------- navigation ---

## Play the first open level that is not done yet (or the last one).
func start_game() -> void:
	start_level(next_to_play())


## The level Start / Continue opens: the first open level not yet done, or the
## highest open one when everything open is done. The menu's label names this
## same level (tester MIN-5: it used to name the highest open one).
func next_to_play() -> int:
	for i in LEVELS.size():
		if is_unlocked(i) and not is_done(i):
			return i
	return maxi(0, unlocked)


## How many levels the player has finished, from their records.
func done_count() -> int:
	var n := 0
	for i in LEVELS.size():
		if is_done(i):
			n += 1
	return n


func start_level(index: int, _carry_health := false) -> void:
	if index < 0 or index >= LEVELS.size():
		to_menu()
		return
	carried_health = -1.0
	shard_taken = false
	current = index
	PuzzleLevel.pending = LEVELS[index]
	level_changed.emit(index)
	_go(PUZZLE_HOST)


## The exit. Records the result, then moves on.
func next_level() -> void:
	if current == SANDBOX_INDEX:
		to_menu()
		return
	if current >= 0 and current < LEVELS.size():
		var player := get_tree().get_first_node_in_group("player")
		var used: int = player.creates_used if player and "creates_used" in player else 0
		_record(current, used, shard_taken)
	if current + 1 >= LEVELS.size():
		current = -1
		_go(VICTORY)
		return
	if not is_unlocked(current + 1):
		# Finished the last open level of a tier that is not yet passed: back to
		# the picker, which shows what is still to do.
		to_level_select()
		return
	start_level(current + 1)


## Instant restart of the level being played (D5). Puzzles fail often and
## blocks are permanent, so failure has to cost one key press.
func restart_level() -> void:
	if current == SANDBOX_INDEX:
		open_sandbox()
	elif current >= 0:
		start_level(current)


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


func player_died(cause := "fall") -> void:
	if _leaving:
		return
	died_on = current if current == SANDBOX_INDEX else maxi(current, 0)
	died_cause = cause
	current = -1
	_go(DEATH)


func retry_level() -> void:
	if died_on == SANDBOX_INDEX:
		open_sandbox()
		return
	start_level(died_on)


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


## The last screen `_go()` was asked for, even while a change is held off by
## `_leaving`; the devtools suites read it to see where an input would lead.
var last_go := ""


func _go(path: String) -> void:
	last_go = path
	if _leaving:
		return
	get_tree().paused = false
	_leaving = true
	get_tree().change_scene_to_file.call_deferred(path)
	_clear_leaving.call_deferred()


func _clear_leaving() -> void:
	await get_tree().process_frame
	_leaving = false


# ---------------------------------------------------------------- unlocks ---

## Unlock rule (D7, as built - see LEVEL_PLAN.md §5):
## - tier 1 (the tutorial) opens one level at a time, in teaching order;
## - from tier 2 on, levels open one at a time but one may be skipped: a level
##   is open once every level before it in its tier, bar at most one, is done;
## - a tier opens when TIER_UNLOCK_AT of the tier before it are done.
func is_unlocked(index: int) -> bool:
	if index < 0 or index >= LEVELS.size():
		return false
	var tier := tier_of(index)
	var first := tier * LEVELS_PER_TIER
	if tier > 0 and done_in_tier(tier - 1) < mini(TIER_UNLOCK_AT, _tier_size(tier - 1)):
		return false
	var missing := 0
	for i in range(first, index):
		if not is_done(i):
			missing += 1
	return missing == 0 if tier == 0 else missing <= 1


func is_tier_unlocked(tier: int) -> bool:
	return is_unlocked(tier * LEVELS_PER_TIER)


func done_in_tier(tier: int) -> int:
	var n := 0
	for i in range(tier * LEVELS_PER_TIER, mini((tier + 1) * LEVELS_PER_TIER, LEVELS.size())):
		if is_done(i):
			n += 1
	return n


func _tier_size(tier: int) -> int:
	return mini(LEVELS_PER_TIER, LEVELS.size() - tier * LEVELS_PER_TIER)


func _refresh_unlocked() -> void:
	var highest := 0
	for i in LEVELS.size():
		if is_unlocked(i):
			highest = i
	if highest != unlocked:
		unlocked = highest
		unlocked_changed.emit(unlocked)


# ---------------------------------------------------------------- records ---

func record(index: int) -> Dictionary:
	if index < 0 or index >= LEVEL_IDS.size():
		return {}
	return records.get(LEVEL_IDS[index], {})


func is_done(index: int) -> bool:
	return bool(record(index).get("done", false))


func stars(index: int) -> int:
	return int(record(index).get("stars", 0))


## 2 for most levels (finish, par); 3 where the level hides a shard.
func max_stars(index: int) -> int:
	if index < 0 or index >= LEVELS.size():
		return 0
	return 3 if LEVEL_HAS_SHARD[index] else 2


## The par star, from the best result: done in par blocks or fewer. A level
## with no par gives it for finishing. A best of -1 (a v1 save, where the count
## was never kept) does not earn it.
func has_par_star(index: int) -> bool:
	if not is_done(index):
		return false
	var par: int = LEVEL_PAR[index]
	if par < 0:
		return true
	var best := int(record(index).get("best_creates", -1))
	return best >= 0 and best <= par


func has_shard_found(index: int) -> bool:
	return bool(record(index).get("shard", false))


func stars_for(index: int, creates: int, shard: bool) -> int:
	var s := 1
	var par: int = LEVEL_PAR[index] if index < LEVEL_PAR.size() else -1
	if par < 0 or creates <= par:
		s += 1
	if shard and LEVEL_HAS_SHARD[index]:
		s += 1
	return s


func _record(index: int, creates: int, shard: bool) -> void:
	var id := LEVEL_IDS[index]
	var r: Dictionary = records.get(id, {})
	var s := stars_for(index, creates, shard)
	var best: int = r.get("best_creates", -1)
	r["done"] = true
	r["best_creates"] = creates if best < 0 else mini(best, creates)
	r["stars"] = maxi(int(r.get("stars", 0)), s)
	r["shard"] = bool(r.get("shard", false)) or shard
	records[id] = r
	last_result = {"index": index, "creates": creates, "stars": s, "shard": shard}
	_refresh_unlocked()
	progress_changed.emit()
	_save_progress()


# --------------------------------------------------------------- progress ---

func _save_progress() -> void:
	if not persist:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "save_version", SAVE_VERSION)
	for id: String in records:
		var r: Dictionary = records[id]
		for key: String in r:
			cfg.set_value("level." + id, key, r[key])
	cfg.save(SAVE_PATH)


func _load_progress() -> void:
	records.clear()
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		if int(cfg.get_value("meta", "save_version", 1)) >= 2:
			for section in cfg.get_sections():
				if not section.begins_with("level."):
					continue
				var r := {}
				for key in cfg.get_section_keys(section):
					r[key] = cfg.get_value(section, key)
				records[section.substr(6)] = r
		else:
			_migrate_v1(cfg)
	_refresh_unlocked()


## Save v1 held one number: the highest of the five old levels reached. Those
## five became the tutorial, so having reached old level N+1 means tutorial
## levels 1..N are done. Stars are not known, so they count as a plain finish.
func _migrate_v1(cfg: ConfigFile) -> void:
	var reached := clampi(int(cfg.get_value("progress", "unlocked", 0)), 0, LEVELS_PER_TIER - 1)
	for i in mini(reached, LEVEL_IDS.size()):
		records[LEVEL_IDS[i]] = {"done": true, "best_creates": -1, "stars": 1, "shard": false}
	# Not written back here: loading never touches the disk. The v2 file is
	# written the first time something is recorded.


## For testing and for a "reset progress" option later.
func reset_progress() -> void:
	records.clear()
	_refresh_unlocked()
	unlocked_changed.emit(unlocked)
	progress_changed.emit()
	_save_progress()


# ---------------------------------------------------------------- android ---

## Android's Back gesture (project setting quit_on_go_back is off, so it no
## longer kills the app): in a level it toggles the pause menu, on the main
## menu it quits, and on every other screen it acts as Cancel, which is "back"
## there. Going to the background pauses a level.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			go_back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if OS.has_feature("mobile"):
				var menu := get_tree().get_first_node_in_group("pause_menu")
				if menu:
					menu.open()


func go_back() -> void:
	var menu := get_tree().get_first_node_in_group("pause_menu")
	if menu:
		menu.toggle()
		return
	var scene := get_tree().current_scene
	if scene and scene.scene_file_path == MENU:
		get_tree().quit()
		return
	for pressed in [true, false]:
		var e := InputEventAction.new()
		e.action = "ui_cancel"
		e.pressed = pressed
		Input.parse_input_event(e)
