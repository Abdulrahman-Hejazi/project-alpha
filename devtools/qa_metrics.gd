extends Node
## Dev-only. Measures the numbers a balance pass argues about, so the argument has
## data instead of adjectives. Autoload, same as qa_runner.
##
##   add QAMetrics="*res://devtools/qa_metrics.gd" to [autoload], then
##   godot --headless --path . devtools/qa_metrics.tscn
##
## Reports only; nothing here passes or fails.
##
## The combat numbers are measured in `devtools/combat_room.tscn`. They used to
## be read off whichever level had the right archetype, which stopped meaning
## anything when the five levels became an enemy-free puzzle tutorial - and one
## of the enemies this listed, the Archmage, had already been deleted from the
## game while this still asked a level for it by name.
const COMBAT := "res://devtools/combat_room.tscn"

const TICK := 1.0 / 60.0


func _ready() -> void:
	await get_tree().process_frame
	await _time_to_die_idle()
	await _time_to_kill()
	await _energy_curve()
	print("\nMETRICS DONE")
	get_tree().quit()


func _settle(frames := 6) -> void:
	for i in frames:
		await get_tree().process_frame
	for i in 4:
		await get_tree().physics_frame


## How long a room takes to kill a player who walks in and does nothing. Not a
## difficulty score, but it does say how much grace a room gives before the first
## mistake costs you.
##
## Every tutorial level answers "forever", which is the point of them and is
## worth printing rather than assuming: a tutorial that chips at you while you
## work out what the buttons do is teaching panic. The number with any content in
## it is the fixture's.
func _time_to_die_idle() -> void:
	print("\n== survival while standing still at the entrance")
	var rooms: Array[String] = []
	rooms.append_array(GameFlow.LEGACY_LEVELS)
	rooms.append(COMBAT)
	for path in rooms:
		var level: Node = load(path).instantiate()
		add_child(level)
		await _settle()
		var player: CharacterBody2D = level.get_node("Player")
		var enemies: int = get_tree().get_nodes_in_group("enemy").size()
		# 90 seconds where something can reach you, 5 where nothing can: a room
		# with no enemies has nothing that could change the answer, and five
		# untouched levels at 90s each is seven minutes of waiting for it.
		var limit: int = 60 * (90 if enemies > 0 else 5)
		var frames := 0
		while player.health > 0.0 and frames < limit:
			await get_tree().physics_frame
			frames += 1
		var hp_left: float = maxf(0.0, player.health)
		if frames >= limit:
			print("    %-12s %d enemies: untouched after %ds (hp %.0f)"
				% [level.name, enemies, limit / 60, hp_left])
		else:
			print("    %-12s %d enemies: died after %.1fs of standing still"
				% [level.name, enemies, float(frames) * TICK])
		level.queue_free()
		await _settle()


## Sustained-beam time to kill, per archetype, at point blank with a clear line.
func _time_to_kill() -> void:
	print("\n== sustained-beam time to kill (beam_dps applied every physics frame)")
	var level: Node = load(COMBAT).instantiate()
	add_child(level)
	await _settle()
	var player: CharacterBody2D = level.get_node("Player")
	for node_name in ["SquadGunner", "SquadMelee", "FireMage", "WaterMage",
			"WindMage"]:
		var e: Enemy = level.get_node(node_name)
		var hp: float = e.max_health
		var seconds: float = hp / player.beam_dps
		print("    %-14s %5.0f hp -> %.2fs of unbroken beam" % [node_name, hp, seconds])
	print("    player        %5.0f hp" % player.max_health)
	level.queue_free()
	await _settle()


## What the transmute pool actually affords, in blocks and in seconds.
func _energy_curve() -> void:
	print("\n== transmute energy")
	var level: Node = load(GameFlow.LEGACY_LEVELS[0]).instantiate()
	add_child(level)
	await _settle()
	var player: CharacterBody2D = level.get_node("Player")
	var burst: int = int(player.max_energy / player.create_cost)
	print("    pool %.0f, cost %.0f, regen %.0f/s" %
		[player.max_energy, player.create_cost, player.energy_regen])
	print("    opening burst: %d blocks, then one every %.2fs sustained"
		% [burst, player.create_cost / player.energy_regen])
	print("    full refill from empty: %.1fs" % (player.max_energy / player.energy_regen))

	# Measured, not derived: drain the pool and time the refill.
	player.energy = 0.0
	var frames := 0
	while player.energy < player.max_energy and frames < 60 * 30:
		await get_tree().physics_frame
		frames += 1
	print("    measured refill: %.1fs" % (float(frames) * TICK))
	level.queue_free()
	await _settle()
