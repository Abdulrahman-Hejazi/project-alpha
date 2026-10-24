extends Node
## Dev-only QA runner. Registered as an autoload for the run, so it sits under the
## root rather than being the current scene — which means it survives the scene
## changes it triggers, and can therefore drive the game's real navigation
## (start_level, next_level, death, retry) end to end.
##
##   add QARunner="*res://devtools/qa_runner.gd" to [autoload], then
##   godot --headless --path . devtools/qa_runner.tscn
##
## PASS/FAIL are rules. NOTE is behaviour that works as coded but wants a human's
## judgement.

var _fail := 0
var _notes := 0
var _saved_unlocked := 0


func _ready() -> void:
	await get_tree().process_frame
	_saved_unlocked = GameFlow.unlocked
	await _navigation()
	await _death_and_retry()
	await _exploits()
	GameFlow.unlocked = _saved_unlocked
	GameFlow._save_progress()
	print("\nQA RESULT failures=%d notes=%d" % [_fail, _notes])
	get_tree().quit(1 if _fail > 0 else 0)


# ------------------------------------------------------------- reporting ---

func _ok(cond: bool, what: String) -> void:
	if cond:
		print("  PASS  ", what)
	else:
		_fail += 1
		printerr("  FAIL  ", what)


func _note(what: String) -> void:
	_notes += 1
	print("  NOTE  ", what)


func _head(what: String) -> void:
	print("\n== ", what)


## Wait for a deferred scene change to actually land.
func _settle(frames := 6) -> void:
	for i in frames:
		await get_tree().process_frame
	for i in 4:
		await get_tree().physics_frame


func _scene_name() -> String:
	var s := get_tree().current_scene
	return s.name if s else "<none>"


# ------------------------------------------------------------ navigation ---

func _navigation() -> void:
	_head("navigation: the real scene chain, driven through GameFlow")
	GameFlow.reset_progress()

	GameFlow.to_menu()
	await _settle()
	_ok(_scene_name() == "MainMenu", "to_menu loads the main menu (%s)" % _scene_name())

	GameFlow.to_level_select()
	await _settle()
	_ok(_scene_name() == "LevelSelect", "level select loads (%s)" % _scene_name())
	var list: VBoxContainer = get_tree().current_scene.get_node("Menu/Levels")
	_ok(list.get_child_count() == GameFlow.LEVELS.size(),
		"level select lists every level (%d)" % list.get_child_count())
	var locked := 0
	for b in list.get_children():
		if b.disabled:
			locked += 1
	_ok(locked == GameFlow.LEVELS.size() - 1,
		"with fresh progress only level 1 is playable (%d locked)" % locked)

	GameFlow.open_sandbox()
	await _settle()
	_ok(_scene_name() == "Sandbox", "sandbox loads (%s)" % _scene_name())
	var sandbox_door: Door = get_tree().current_scene.get_node_or_null("Door")
	if sandbox_door == null:
		_note("the sandbox has no exit door at all, so `door_needs_clear = false` "
			+ "on it is dead configuration")

	# Walk the whole chain by touching each exit for real.
	#
	# This loop used to clear each room first, because every level was an
	# encounter behind a sealed door. The five are a puzzle tutorial now: there
	# is nothing to kill, and what holds the player back is the route rather than
	# a counter, so the door being *open* from the first frame is the rule to
	# check. The level chain itself - load, carry health, advance, unlock - is
	# unchanged and is what this is really walking.
	GameFlow.start_game()
	await _settle()
	# Carried across the whole chain by the checks below.
	var expected_health := 100.0
	for i in GameFlow.LEVELS.size():
		var scene := get_tree().current_scene
		_ok(scene.name == "Level0%d" % (i + 1),
			"level %d loaded (%s)" % [i + 1, scene.name])
		var door: Door = scene.get_node("Door")
		var player: CharacterBody2D = scene.get_node("Player")
		_ok(not door.locked,
			"level %d's exit is open from the start - the route is the lock" % (i + 1))
		_ok(get_tree().get_nodes_in_group("enemy").is_empty(),
			"level %d has nothing to fight" % (i + 1))

		# Health is the run's, not the level's, so a wound taken here has to
		# still be there on the other side of the door. Take one on every level
		# and the total should accumulate all the way to the end.
		if i < GameFlow.LEVELS.size() - 1:
			_ok(is_equal_approx(player.health, expected_health),
				"level %d starts on the health level %d ended with (%.0f)"
					% [i + 1, i, player.health])
			player.take_damage(7.0)
			expected_health = player.health

		# Walk into the door for real, rather than calling next_level().
		player.global_position = door.global_position + Vector2(-40, 0)
		await _settle(2)
		player.global_position = door.global_position
		await _settle()

	# Used to land on the main menu, which made finishing the run
	# indistinguishable from backing out of a level with Esc.
	_ok(_scene_name() == "VictoryScreen",
		"finishing the last level shows the completion screen (%s)" % _scene_name())
	_ok(GameFlow.unlocked == GameFlow.LEVELS.size() - 1,
		"the whole run unlocked every level")

	GameFlow.to_level_select()
	await _settle()
	var list2: VBoxContainer = get_tree().current_scene.get_node("Menu/Levels")
	var still_locked := 0
	for b in list2.get_children():
		if b.disabled:
			still_locked += 1
	_ok(still_locked == 0, "level select shows everything unlocked after a clear")


# -------------------------------------------------------- death / retry ---

func _death_and_retry() -> void:
	_head("death, retry and progress")

	GameFlow.start_level(2)
	await _settle()
	var player: CharacterBody2D = get_tree().current_scene.get_node("Player")
	player.die("damage")
	await _settle()
	_ok(_scene_name() == "DeathScreen", "dying shows the death screen (%s)"
		% _scene_name())
	var where: Label = get_tree().current_scene.get_node("Panel/Where")
	_ok(where.text.contains("unmake"),
		"death screen names the level: '%s'" % where.text)

	get_tree().current_scene.get_node("Panel/Buttons/Retry").pressed.emit()
	await _settle()
	_ok(_scene_name() == "Level03", "Retry reloads the same level (%s)"
		% _scene_name())
	var p2: CharacterBody2D = get_tree().current_scene.get_node("Player")
	_ok(p2.health == p2.max_health,
		"retry restores full health - a death is a fresh start, so the carried "
		+ "health from the level chain must not follow you into it")
	_ok(p2.energy == p2.max_energy, "retry restores full transmute energy")
	# There is no encounter to restore any more, so the question is whether the
	# puzzle is back: level 3 is two loose blocks, two breakable walls across the
	# corridor and two more sealing the hidden room. A retry that handed the
	# player a room they had already cleared would be a free pass through it -
	# and a secret they had already opened would stay open.
	_ok(get_tree().get_nodes_in_group("destructible").size() == 6,
		"retry restores the room's six destructibles (%d)"
			% get_tree().get_nodes_in_group("destructible").size())

	# Dying outside a numbered level. This was a NOTE while player_died clamped
	# `current` to 0 and the sandbox was reported and retried as level 1. The
	# sandbox owns its identity now, so both halves are rules.
	GameFlow.open_sandbox()
	await _settle()
	var p3: CharacterBody2D = get_tree().current_scene.get_node("Player")
	p3.die("fall")
	await _settle()
	var where2: Label = get_tree().current_scene.get_node("Panel/Where")
	_ok(where2.text.to_lower().contains("sandbox"),
		"a sandbox death names the sandbox, not level 1: '%s'" % where2.text)

	get_tree().current_scene.get_node("Panel/Buttons/Retry").pressed.emit()
	await _settle()
	_ok(_scene_name() == "Sandbox",
		"Retry after a sandbox death returns to the sandbox (%s)" % _scene_name())
	var p4: CharacterBody2D = get_tree().current_scene.get_node("Player")
	p4.die("fall")
	await _settle()

	get_tree().current_scene.get_node("Panel/Buttons/Menu").pressed.emit()
	await _settle()
	_ok(_scene_name() == "MainMenu", "Back to menu works from the death screen")


# --------------------------------------------------------------- exploits ---

func _exploits() -> void:
	_head("exploits and edge cases")

	# Escape hatch: Esc from inside a level.
	GameFlow.start_level(0)
	await _settle()
	var level := get_tree().current_scene
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	level._unhandled_input(ev)
	await _settle()
	_ok(_scene_name() == "MainMenu", "Esc leaves a level (%s)" % _scene_name())

	# The block cap must evict rather than grow without bound.
	GameFlow.start_level(0)
	await _settle()
	var scene := get_tree().current_scene
	var player: CharacterBody2D = scene.get_node("Player")
	player.energy = 99999.0
	for i in 60:
		player._do_create()
		player.energy = 99999.0
		await get_tree().physics_frame
	var owned: int = player._blocks.size()
	_ok(owned <= player.max_created_blocks,
		"60 forced Creates stayed within the %d cap (%d held)"
			% [player.max_created_blocks, owned])

	# And the player must not be able to leave through the roof.
	player.global_position = Vector2(20 * 16, 11 * 16)
	player.energy = player.max_energy
	await _settle()
	var ceiling: float = level_ceiling(scene)
	var escaped := false
	for i in 400:
		await get_tree().physics_frame
		if player.global_position.y < ceiling:
			escaped = true
			break
	_ok(not escaped, "the player never gets above the ceiling")

	GameFlow.to_menu()
	await _settle()


func level_ceiling(scene: Node) -> float:
	return scene.bounds.position.y - float(scene.ceiling_headroom) * 16.0 - 16.0
