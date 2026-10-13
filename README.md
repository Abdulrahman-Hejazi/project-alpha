![project alpha](logo/logo.png)

# project alpha

2D side-view action RPG POC — see `game_design_doc.md` for the design, `TODO.md`
for open work, `HANDOFF.md` for where the current phase stands and how to run
the test suites, and `assets/ASSETS.md` for the art pipeline.

**Source-available, not open source** — readable and playable, not reusable.
Issues are welcome; see [`COPYRIGHT.md`](COPYRIGHT.md) for the terms.

## Download

**[⬇ Windows 64-bit — latest release][latest]** (zip, 38 MB)

Unpack it and run `project-alpha.exe`. One file, no installer: the game data is
embedded, so there is nothing to keep beside it. Progress is written to
`%APPDATA%\Godot\app_userdata\project alpha\progress.cfg` and nothing is
touched outside your user profile.

Windows SmartScreen warns on first run because the executable is unsigned —
*More info* → *Run anyway*. Signing is not set up and is not planned for the POC.

The link resolves to whatever the newest tagged release is; [v0.1.1][v0.1.1] is
the current one. Each release's notes carry the `SHA256` of its asset and the
commit it was built from. Builds are attached to releases rather than committed
— there are no binaries in git history.

No GitLab account needed — the project is public and the release assets are
served to anyone.

[latest]: https://gitlab.com/Hejazi101/project-alpha-poc/-/releases/permalink/latest
[v0.1.1]: https://gitlab.com/Hejazi101/project-alpha-poc/-/releases/v0.1.1

## Run from source

**Engine:** Godot 4.7. Open the folder in Godot and press F5 — you land on the main
menu. **Start** runs the level sequence; **Sandbox** drops you straight into
`scenes/test_level.tscn` to mess with the core loop. Esc returns to the menu.

## Building a Windows release

Three things are **not** in the repo, so a fresh clone cannot produce a correct
build until you supply them.

**1. Export templates.** Godot ships the engine binaries the exporter stamps your
game onto as a separate 1.2 GB download, keyed to the exact engine version. Either
*Editor → Manage Export Templates → Download and Install*, or fetch only the
Windows pieces into `%APPDATA%\Godot\export_templates\4.7.2.stable\`:
`windows_release_x86_64.exe`, `windows_release_x86_64_console.exe` and
`version.txt`, taken from `Godot_v4.7.2-stable_export_templates.tpz`.

**2. `rcedit`**, a small tool Godot shells out to in order to write an icon and
version metadata into a Windows executable. Godot does **not** ship it. Without
it the export still succeeds and silently produces a binary carrying the Godot
robot icon and no product name — which is exactly what v0.1.0 shipped. Download
`rcedit-x64.exe` from [electron/rcedit](https://github.com/electron/rcedit/releases)
and point *Editor Settings → Export → Windows → Rcedit* at it, which writes
`export/windows/rcedit` into `editor_settings-4.7.tres`.

**3. `export_presets.cfg`**, which `.gitignore` excludes. Godot writes Android
keystore passwords into that file in plaintext, and a leaked signing key is not
something you can rotate quietly — so it stays out of history, at the cost of
having to recreate it. Add a *Windows Desktop* preset in *Project → Export* with:

| Setting | Value | Why |
|---|---|---|
| `binary_format/architecture` | `x86_64` | |
| `binary_format/embed_pck` | **on** | one file to download instead of an exe plus a `.pck` that breaks the game if it goes missing |
| `debug/export_console_wrapper` | off | the console window is noise for a player |
| `exclude_filter` | `devtools/*, *.md, assets/tools/*, assets/preview_all.png` | the checks, the docs and the art generator are not part of the game |
| `application/modify_resources` | on | writes the product name and description into the exe's metadata — **needs `rcedit`**, and does nothing without it |
| `application/icon` | `res://logo/icon.ico` | the exe icon; also needs `rcedit` |

Then export, from the project root:

```
godot --headless --path . --export-release "Windows Desktop" build/windows/project-alpha.exe
```

That produces a single ~105 MB executable; zipped for distribution it is ~38 MB.
Ship it as a **release asset, not a commit** — a 105 MB binary in git history is
permanent and unshrinkable:

```
glab release create v0.1.0 'build/windows/<name>.zip#Windows 64-bit' --name '...' -F notes.md
```

`/build/` is gitignored, so the output is never staged by accident.

## Controls

| Input | Action |
|---|---|
| A / D (or ← / →) | Move |
| Space, W, or ↑ | Jump |
| **Mouse** | Aim — snapped to the 32 directions the art supports |
| Left mouse (or J) | **Create** — throws a block that freezes into permanent terrain on impact |
| Right mouse (or K) | **Disintegrate** — continuous beam while held; destroys blocks and enemies. Not incoming shots — those are walled off, dodged, or parried |
| Shift (or L, or middle mouse) | **Block** — raises a guard. Both hands are busy while it is up and you move at 40%. A hit inside the first 0.18s is a **perfect block**: no damage, some transmute energy back, and an incoming shot is parried back along your aim |

Dying ends the run: falling out of the level or dropping to zero health shows the
death screen, which offers **Retry level** or **Back to menu**. There is no
mid-level respawn and no checkpoint — the level is the unit you replay.

**Health carries between levels.** It belongs to the run, not to the level, so
walking through an exit takes your wounds with you: finish level 2 on 40 HP and
level 3 opens on 40 HP. A level is not a heal. Everything that is a fresh start
— a new run, a retry after dying, the sandbox, a level picked from the menu —
begins at full. `GameFlow.carried_health` holds the value across the swap and is
consumed once, by the next `Player` to enter the tree.

Transmute energy is *not* carried: it refills on its own in a few seconds, so
holding it over would only mean standing still at the start of a level.

Recovery between fights is a pickup rather than a free reset at the door:
`scenes/potion.tscn`. It declines to be consumed at full health — `Player.heal()`
reports what it actually restored, and a potion that restored nothing stays
standing — so walking over one you cannot use does not waste it. They are
placed in the sandbox only so far; level placement is still open in `TODO.md`.

## Create's limiter: transmute energy

Created blocks are **permanent and uncapped**. What is limited is how fast you can
make them: Create spends from a regenerating pool.

| Export (on `Player`) | Default | Meaning |
|---|---|---|
| `max_energy` | 100 | pool size |
| `create_cost` | 25 | per block — so a full pool is a burst of four |
| `energy_regen` | 14/s | refill rate — roughly one block every 1.8s sustained |
| `max_created_blocks` | 24 | **not** a design limit: a perf ceiling well above what the pool allows. Oldest block disintegrates if it is ever hit |

This is the design doc's open "cooldown vs. resource cost vs. object cap" question,
settled on the resource. The cap variant made blocks feel disposable, which fights
the doc's "permanent terrain"; a pure cooldown left tower-stacking unbounded.

## HUD

`scripts/hud.gd` lives inside `player.tscn` as a `CanvasLayer`, so every level gets
it with no per-scene wiring. Health on top, transmute energy under it, then the two
ability icons — Create is lit when a block is affordable, dim while recharging, and
flashes red for a beat when a click was refused for want of energy. Disintegrate
lights while the beam is firing.

Enemies carry their own 18x5 bar above the head, driven by `_update_health_bar()`
in `scripts/enemy.gd`. Set `hide_health_when_full` on an enemy to keep its bar
hidden until it takes a hit. An enemy with `is_boss` skips that bar and drives the
named boss gauge across the top of the HUD instead.

**Damage numbers.** Every hit pops a `scenes/damage_number.tscn` at the point of
impact — cyan for the beam, red for damage taken. Beam damage arrives every physics
frame, so an enemy batches it over ~0.2s and shows one number rather than a stream.

## World bounds

`scripts/level.gd` builds an invisible `Bounds` static body per level — a ceiling
plus a wall on each side — and clamps the player's `Camera2D` to the level extents.

The ceiling is what stops the staircase exploit (QA-4): blocks are permanent, so a
patient player could always rebuild a tower and stack their way out of the level.
Energy only slows that down; the ceiling ends it. `ceiling_headroom` (in tiles) sets
how much room is left above the highest tile.

## Level flow

`GameFlow` (autoload, `scripts/game_flow.gd`) owns the level order, progress, and
death. Levels live in `scenes/levels/`; walking into a `Door` calls
`GameFlow.next_level()`, and running off the end of the list returns to the menu.
To add a level: duplicate a level scene, change the exported `solid_rects`, and add
its path to `GameFlow.LEVELS` — the menu grows a button for it automatically.

**The exit is gated on clearing the room.** A `Door` starts sealed and shows how
many enemies are left; the level unlocks it when the last one dies. Levels that are
pure traversal set `door_needs_clear = false` (the sandbox does).

**Progress.** Reaching a level unlocks it. `unlocked` is the highest index reached,
saved to `user://progress.cfg` so it survives a restart. `Start` becomes
`Continue - Level N` once there is progress, and `GameFlow.reset_progress()` clears
it (delete `user://progress.cfg` to lock everything again by hand).

**Level select** is its own screen, `scenes/level_select.tscn`, reached from the
menu's *Select Level* button. It builds one entry per `GameFlow.LEVELS` item;
locked ones read `Level N - <name> - locked` and are disabled. Back or Esc returns
to the menu.

### The five levels

Built to the doc's level structure. Layouts are chosen against the player's actual
movement numbers — a jump clears ~39px of height and ~65px of gap — so a 3-tile pit
is crossable and a shelf more than two tiles up is not.

| # | Name | Teaches |
|---|---|---|
| 1 | Tutorial | Create as a platform. The exit shelf is out of jump range and reachable off two stacked blocks (asserted in `devtools/test_gameplay.gd`) |
| 2 | Gunners | cover as the answer to incoming fire — Create a wall or use the terrain, since the beam cannot erase a shot — plus one shooter on an unreachable shelf |
| 3 | Mixed Squad | both hands at once — melee closing while gunners hold the high ground |
| 4 | First Mage | a fire mage's three-round bursts down a corridor of pillars |
| 5 | Boss | the combined encounter: an earth mage (`is_boss`) whose lobbed shot arcs *over* cover, plus a wind mage, a water mage, and two humans |

Levels are data, not code — every level uses the same `scripts/level.gd` and
differs only in exported values:

| Export | Meaning |
|---|---|
| `solid_rects` | solid tile rectangles, in tile coords |
| `target_cells` | loose blocks to shoot |
| `fall_margin` | drop below the lowest tile before a fall kills you |
| `door_needs_clear` | gate the exit on defeating every enemy (default on) |
| `ceiling_headroom` | tiles of room above the highest tile before the ceiling |

## Enemies

One scene, `scenes/enemy.tscn`, configured by exports.

`behavior` — **Passive** patrols its ledge, turning at walls and drop-offs, and
ignores you. **Aggressive** patrols until you're within `detect_range`, then
engages.

`attack_style` — **Melee** closes to `attack_range` and deals contact damage.
**Ranged** holds `preferred_range`, advancing when further and backing off inside
60% of it, and fires projectiles on `attack_cooldown`.

`sprite_set` picks the art (`human_melee`, `human_ranged`, and `mage_fire` /
`mage_water` / `mage_earth` / `mage_wind`); `shot` picks the projectile, which also
picks the **firing pattern** from `Enemy.PATTERNS`:

| Shot | Pattern |
|---|---|
| `bullet` | one flat, fast round |
| `orb_fire` | three-round burst down one line — punishes standing still |
| `orb_water` | a three-shot fan released at once — punishes hiding behind one narrow block |
| `orb_earth` | one heavy boulder, lobbed. Carries gravity, and the muzzle angle is solved ballistically, so it arcs *over* cover |
| `orb_wind` | paired fast darts, slightly split — hard to shoot out of the air |

The four elemental mages used to be palette swaps firing the identical orb; the
element now changes what the fight feels like, not just its hue.

**Sight and line of fire are separate checks.** `_can_see()` needs range plus an
unobstructed line through solid geometry — allies don't hide you, and ducking behind
a created wall breaks it, though an enemy stays alert for `ALERT_MEMORY` seconds
after losing you. `_has_line_of_fire()` additionally counts *other enemies* as
obstructions, so a gunner holds fire rather than shooting down a line its own
squadmate is standing in; with no clear angle it closes the distance instead.

That last part is about how the fight reads, not about damage: `projectile.tscn`
has `collision_mask = 11` (terrain, player, landed blocks), so an enemy shot has
never been able to hurt another enemy — it passed harmlessly through.

Both checks had a gap that testing found and `TODO.md` records under *Done*. The
ray used to read *clear* through a wall the enemy was touching, because Godot's
`intersect_ray` ignores a collider the ray starts inside and the muzzle sits 10px
in front of the body; the query now sets `hit_from_inside`. Melee contact range
used to drop the Y axis, making it an infinitely tall column rather than a circle,
so an enemy hit you through the block you were standing on — exactly the cover
level 1 teaches you to build. Both have live reproductions in
`devtools/qa_probes.tscn`, which report CLEAR.

**The beam reaches bodies in contact with you.** Its cast starts `CONTACT_REACH`
(16px) *behind* the hand rather than at it. Nothing stops an enemy standing
inside the player — the player's collision mask excludes the enemy layer, so the
two walk through each other — and a cast that began 10px in front swept straight
past a body in the player's own cell. An enemy that closed to contact was
unhittable at exactly the moment it was most dangerous. The cast is lengthened to
match, so forward reach is unchanged, and anything found behind the hand that
cannot be disintegrated (a wall at your back) is skipped rather than becoming the
target.

**Cover.** With `takes_cover` on, a ranged enemy hurt below `cover_health_ratio`
steps out of the firing line while its attack recharges, then re-emerges. This is
opportunistic — it backs away and takes whatever the terrain gives it. It does not
path to a chosen piece of cover; that's a bigger job than the POC needs.

Enemies are blocked by created walls and destroyed by the beam. They refuse to
walk off a ledge whether patrolling *or* chasing, and the level's kill plane
despawns any that leave the playfield anyway.

## Projectiles

`scenes/projectile.tscn` is an `Area2D` that dies on any solid contact. That
fragility is what makes the answer to incoming fire a *terrain* problem:

- **Create a wall** in the line of fire and it eats the shot.
- **Move** — take the shot on a pillar, a ledge or a block you threw earlier.

**The beam does not shoot incoming fire out of the air.** It used to: shots sat in
the `destructible` group and the beam's cast included their layer. Deleting the
attack was strictly better than avoiding it, so every ranged fight collapsed into
holding the right mouse button at the shooter, and Create — the hand the levels
are built to teach — had nothing to do. A shot is now blocked or dodged, never
erased: `BeamCast.collision_mask` drops the projectile layer (109 → 45) and
`Projectile` is no longer `destructible`.

Facing snaps to right angles only. A free rotation resamples an 8px sprite into
mush; diagonal shots keep their travel direction, just not a tilted sprite.

## Layout

```
assets/         generated pixel art + the generator (assets/tools/pixelforge.py)
assets/ui/      HUD art, the generated bitmap font, and theme.tres
scenes/         player, enemy, door, created_block, damage_number, fx_burst, menus
scenes/levels/  level_01 .. level_05
scripts/        one script per scene, plus the GameFlow autoload
devtools/       headless checks — never loaded by the game itself
```

## UI font

The menus used Godot's default vector font, which was resampled against the pixel
art at 480x270. `assets/tools/pixelforge.py` now also emits a 5x7 bitmap face as a
BMFont pair (`assets/ui/pixel_font.fnt` + `.png`), wired up as the project theme in
`assets/ui/theme.tres`.

It imports with **integer-only scaling**, so keep every `font_size` a multiple of
its native 8 (8 / 16 / 24) or it snaps down and renders half-sized. It covers
printable ASCII only — an em dash in on-screen text renders as nothing.

## Checks

`devtools/` exists so the project can be verified without opening the editor.
Nothing in the game loads it; exclude the folder from export presets when there is
a build to ship.

```
godot --headless --path . devtools/check_project.tscn   # every script parses, every scene instantiates
godot --headless --path . devtools/test_gameplay.tscn   # the rules that are easy to break
godot --headless --path . devtools/qa_probes.tscn       # one repro per known bug
godot --path . devtools/shot.tscn -- res://scenes/main_menu.tscn out.png 30
```

`test_gameplay.tscn` covers the exit gate, the world fence and camera box, the kill
plane, the boss bar binding, the energy limiter, line-of-fire blocking, level 1's
two-block jump, that every enemy in every level can be beamed from somewhere the
player can stand, and that every level can be entered and crossed. It exits
non-zero on failure, as does `check_project.tscn`.

`qa_probes.tscn` is the other half: one live reproduction per entry in TODO.md's
*Bugs found in testing*, printing REPRO while a defect is present and CLEAR once it
is gone. It always exits zero — it reports, it does not gate. Every probe
currently prints CLEAR, so the set stands as a regression guard rather than a bug
list: a REPRO appearing in it is news.

Read a CLEAR with one eye open. Three times in this pass a probe was wrong rather
than the game — twice reporting a false CLEAR, once inventing a defect outright —
so a probe that changes verdict deserves a look at its staging before its subject.

`qa_shots.tscn` stages specific in-game moments and writes a PNG of each, so the
visual side of a pass gets looked at rather than assumed. It needs a real
renderer, so run it *without* `--headless`:

```
godot --path . devtools/qa_shots.tscn -- <outdir>
```

Two more have to run as **autoloads**. They drive the game's real navigation, and a
scene change frees whatever is currently the scene — so they need to sit under the
root instead. Add one line to `[autoload]` in `project.godot`, run it against the
matching (deliberately empty) scene, then take the line out again:

```
QARunner="*res://devtools/qa_runner.gd"     godot --headless --path . devtools/qa_runner.tscn
QAMetrics="*res://devtools/qa_metrics.gd"   godot --headless --path . devtools/qa_metrics.tscn
```

`qa_runner` walks the menus, the whole level chain through real doors, death and
retry, and the save file; `qa_metrics` reports time-to-kill, survival time and the
energy curve.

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
