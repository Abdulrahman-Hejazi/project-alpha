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

Falling below the level respawns you at the start. Created terrain is permanent and
deliberately survives death.

## HUD

`scripts/hud.gd` lives inside `player.tscn` as a `CanvasLayer`, so every level gets
it with no per-scene wiring. It shows health (driven by the player's
`health_changed` signal) and the two ability icons — Create dims while on cooldown,
Disintegrate lights while the beam is firing.

Enemies carry their own 18x5 bar above the head, driven by `_update_health_bar()`
in `scripts/enemy.gd`. Set `hide_health_when_full` on an enemy to keep its bar
hidden until it takes a hit.

## Level flow

`GameFlow` (autoload, `scripts/game_flow.gd`) owns the level order. Levels live in
`scenes/levels/`; walking into a `Door` calls `GameFlow.next_level()`, and running
off the end of the list returns to the menu. To add a level: duplicate a level
scene, change the exported `solid_rects`, and add its path to `GameFlow.LEVELS`.

Levels are data, not code — every level uses the same `scripts/level.gd` and
differs only in exported values:

| Export | Meaning |
|---|---|
| `solid_rects` | solid tile rectangles, in tile coords |
| `target_cells` | loose blocks to shoot |
| `fall_margin` | drop below the lowest tile before a fall kills you |

## Enemies

One scene, `scenes/enemy.tscn`, with two behaviours:

- **Passive** — patrols its ledge, turns at walls and drop-offs, ignores you.
- **Aggressive** — patrols until you're within `detect_range`, then closes and
  attacks on a cooldown.

`sprite_set` picks the art (`human_melee`, `human_gunner`, `mage_fire`). Both
behaviours are blocked by created walls and destroyed by the beam.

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

Blocks get their own in-flight layer so a thrown block arcs *past* characters and
only counts as landed when it hits terrain. Without that split, a block falling on
an enemy froze in mid-air and pinned it in place.

## Making something destructible

Add it to the `destructible` group and give it a `disintegrate(amount: float)`
method. The beam finds the nearest hit along its path and calls that.
