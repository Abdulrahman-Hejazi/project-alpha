# project alpha

2D side-view action RPG POC — see `game_design_doc.md` for the design, `TODO.md`
for open work, and `assets/ASSETS.md` for the art pipeline.

**Engine:** Godot 4.7. Open the folder in Godot and press F5 — you land on the main
menu. **Start** runs the level sequence; **Sandbox** drops you straight into
`scenes/test_level.tscn` to mess with the core loop. Esc returns to the menu.

## Controls

| Input | Action |
|---|---|
| A / D (or ← / →) | Move |
| Space, W, or ↑ | Jump |
| **Mouse** | Aim — snapped to the 8 directions the art supports |
| Left mouse (or J) | **Create** — throws a block that freezes into permanent terrain on impact |
| Right mouse (or K) | **Disintegrate** — continuous beam while held; destroys blocks and anything with `disintegrate()` |

Dying ends the run: falling out of the level or dropping to zero health shows the
death screen, which returns you to the menu. There is no mid-level respawn.

## HUD

`scripts/hud.gd` lives inside `player.tscn` as a `CanvasLayer`, so every level gets
it with no per-scene wiring. It shows health (driven by the player's
`health_changed` signal) and the two ability icons — Create dims while on cooldown,
Disintegrate lights while the beam is firing.

Enemies carry their own 18x5 bar above the head, driven by `_update_health_bar()`
in `scripts/enemy.gd`. Set `hide_health_when_full` on an enemy to keep its bar
hidden until it takes a hit.

## Level flow

`GameFlow` (autoload, `scripts/game_flow.gd`) owns the level order, progress, and
death. Levels live in `scenes/levels/`; walking into a `Door` calls
`GameFlow.next_level()`, and running off the end of the list returns to the menu.
To add a level: duplicate a level scene, change the exported `solid_rects`, and add
its path to `GameFlow.LEVELS` — the menu grows a button for it automatically.

**Progress.** Reaching a level unlocks it. `unlocked` is the highest index reached,
saved to `user://progress.cfg` so it survives a restart. `Start` becomes
`Continue — Level N` once there is progress, and `GameFlow.reset_progress()` clears
it (delete `user://progress.cfg` to lock everything again by hand).

**Level select** is its own screen, `scenes/level_select.tscn`, reached from the
menu's *Select Level* button. It builds one entry per `GameFlow.LEVELS` item;
locked ones read `Level N — locked` and are disabled. Back or Esc returns to the
menu.

Levels are data, not code — every level uses the same `scripts/level.gd` and
differs only in exported values:

| Export | Meaning |
|---|---|
| `solid_rects` | solid tile rectangles, in tile coords |
| `target_cells` | loose blocks to shoot |
| `fall_margin` | drop below the lowest tile before a fall kills you |

## Enemies

One scene, `scenes/enemy.tscn`, configured by exports.

`behavior` — **Passive** patrols its ledge, turning at walls and drop-offs, and
ignores you. **Aggressive** patrols until you're within `detect_range`, then
engages.

`attack_style` — **Melee** closes to `attack_range` and deals contact damage.
**Ranged** holds `preferred_range`, advancing when further and backing off inside
60% of it, and fires projectiles on `attack_cooldown`.

`sprite_set` picks the art (`human_melee`, `human_ranged`, `mage_fire`);
`shot` picks the projectile (`bullet`, `orb_fire`, `orb_water`, `orb_earth`,
`orb_wind`).

Enemies are blocked by created walls and destroyed by the beam. They refuse to
walk off a ledge whether patrolling *or* chasing, and the level's kill plane
despawns any that leave the playfield anyway.

## Projectiles

`scenes/projectile.tscn` is an `Area2D` that dies on any solid contact. That
fragility is the point — it's what makes the design doc's two counters work:

- **Create a wall** in the line of fire and it eats the shot.
- **Disintegrate** it out of the air; shots are in the `destructible` group, and
  the beam's cast includes their layer with `collide_with_areas` on.

Facing snaps to right angles only. A free rotation resamples an 8px sprite into
mush; diagonal shots keep their travel direction, just not a tilted sprite.

## Layout

```
assets/         generated pixel art + the generator (assets/tools/pixelforge.py)
scenes/         player, enemy, door, created_block, fx_burst, main_menu, test_level
scenes/levels/  level_01, level_02
scripts/        one script per scene, plus the GameFlow autoload
```

## Physics layers

| Bit | Value | Used by |
|---|---|---|
| 1 | 1 | world / tiles |
| 2 | 2 | player |
| 3 | 4 | enemies |
| 4 | 8 | landed blocks (permanent terrain) |
| 5 | 16 | doors |
| 6 | 32 | blocks still in flight |
| 7 | 64 | enemy projectiles |

Blocks get their own in-flight layer so a thrown block arcs *past* characters and
only counts as landed when it hits terrain. Without that split, a block falling on
an enemy froze in mid-air and pinned it in place.

## Making something destructible

Add it to the `destructible` group and give it a `disintegrate(amount: float)`
method. The beam finds the nearest hit along its path and calls that.
