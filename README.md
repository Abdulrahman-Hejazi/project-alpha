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

The link resolves to whatever the newest tagged release is; [v0.2.1][v0.2.1] is
the current one. Each release's notes carry the `SHA256` of its asset and the
commit it was built from. Builds are attached to releases rather than committed
— there are no binaries in git history.

No GitHub account needed — the project is public and the release assets are
served to anyone.

[latest]: https://github.com/Abdulrahman-Hejazi/project-alpha/releases/latest
[v0.2.1]: https://github.com/Abdulrahman-Hejazi/project-alpha/releases/tag/v0.2.1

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
gh release create v0.1.0 'build/windows/<name>.zip#Windows 64-bit' --title '...' -F notes.md
```

`/build/` is gitignored, so the output is never staged by accident.

## Building for Android

Test builds use the placeholder package `com.hejazi.projectalpha.dev`. The real
package name is chosen before anything goes to a store, and it is permanent
once published.

**Tools** (all from official sources):

| What | Where it goes |
|---|---|
| A JDK, 17 or newer (21 is used) | *Editor Settings → Export → Android → Java SDK Path* |
| Android SDK: `cmdline-tools/latest`, `platform-tools`, `build-tools/36.0.0`, `platforms/android-36` (plus `emulator` and a system image to test without a phone) | *Android SDK Path*, e.g. `%LOCALAPPDATA%\Android\Sdk` |
| `android_debug.apk`, `android_release.apk` and `android_source.zip` from `Godot_v4.7.2-stable_export_templates.tpz` | `%APPDATA%\Godot\export_templates\4.7.2.stable\` |
| A debug keystore (below) | *Debug Keystore*, user `androiddebugkey` |

The debug keystore uses Android's standard, publicly documented debug values,
so it signs test builds only:

```
keytool -genkeypair -v -keystore %USERPROFILE%\.android\debug.keystore -storepass android -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
```

**The preset.** Add an *Android* preset in *Project → Export*. `export_presets.cfg`
is git-ignored, so it has to be recreated on each machine:

| Setting | Value | Why |
|---|---|---|
| `include_filter` | `levels/*.lvl, levels/*.cfg, licenses/*.txt` | the level data, plus the Apache licence text the licences screen shows |
| `exclude_filter` | as Windows, plus `logo/icon.ico` | |
| `gradle_build/use_gradle_build` | off | the prebuilt template is enough for an APK |
| `architectures` | `arm64-v8a` and `x86_64` | phones, and the emulator |
| `version/name`, `version/code` | `0.2.1`, `2` | the code must go up with every build uploaded to a store |
| `package/unique_name` | `com.hejazi.projectalpha.dev` | |
| `package/name` | `Project Alpha (dev)` | |
| `launcher_icons/*` | `res://logo/android/icon_main.png` (192), `icon_foreground.png`, `icon_background.png`, `icon_monochrome.png` (432) | an adaptive icon |
| `screen/immersive_mode` | on | hides the system bars |
| `permissions/*` | all off | the game needs none |

The project settings that matter are already committed: the screen is locked to
landscape, either way up (`display/window/handheld/orientation=4`); textures are
imported for ETC2/ASTC (`rendering/textures/vram_compression/import_etc2_astc`);
and Back no longer quits the app (`application/config/quit_on_go_back=false`,
handled in `GameFlow.go_back()`).

```
godot --headless --path . --export-debug "Android" build/android/project-alpha-debug.apk
adb install -r build/android/project-alpha-debug.apk
```

### Release signing (the owner does this, once)

A store build has to be signed with a **release keystore**. Every later update
must be signed with the same key, so losing it means never updating the listing
again. Never commit it, never paste its passwords into chat, an issue or a
commit, and keep two backups somewhere other than this machine.

1. Create it, choosing your own passwords when `keytool` asks:
   `keytool -genkeypair -v -keystore project-alpha-release.keystore -alias project-alpha -keyalg RSA -keysize 4096 -validity 10000`
2. Store it outside the repo, e.g. `%USERPROFILE%\keys\`, and back it up.
3. Pass it to Godot through environment variables, so the passwords never land
   in `export_presets.cfg`. Set them in the shell that runs the export, not
   system-wide:
   `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `GODOT_ANDROID_KEYSTORE_RELEASE_USER`
   (the alias), `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD`.
4. Choose the final package name, bump `version/code`, then
   `godot --headless --path . --export-release "Android" build/android/project-alpha.apk`.
5. Google Play wants an `.aab`, not an APK: turn on `gradle_build/use_gradle_build`,
   set `gradle_build/export_format` to AAB, and install the Android build
   template (*Project → Install Android Build Template*). That creates
   `/android/`, which is git-ignored. Google Play App Signing then keeps the
   key that signs what players download, and your keystore becomes the upload key.

## Touch controls (phones and tablets)

On a phone the on-screen controls are there from the start. On a computer with
a touchscreen they appear with the first touch. Any key, gamepad or real mouse
movement hides them again. PLACEHOLDER ART: drawn in code.

| Control | Action |
|---|---|
| Left joystick (anywhere in the lower left) | Move |
| AIM pad (lower right) | Aim. The direction stays after you let go, so line up, then tap MAKE |
| MAKE | Create |
| BEAM (hold) | Disintegrate |
| JUMP | Jump |
| GRD (hold) | Guard |
| II, top right | Pause: Resume, Restart, Leave. Android's Back does the same in a level |
| R, top right | Restart |

A phone's wider screen (`aspect="expand"`) shows more of each level sideways.
All 50 levels were checked at 20:9, 19.5:9 and 4:3 (`devtools/wide_audit.tscn`):
every one still scrolls, hidden rooms stay covered, and nothing is given away.

### Hints follow the input in use

Any on-screen wording that names a control follows the last input used, with
the same rule that shows and hides the touch controls: level hints, the main
menu's control list, the sandbox's Reset button and the HUD tooltips. It switches
live, mid-level. A phone starts in touch wording.

| | Keyboard and mouse | Gamepad | Touch |
|---|---|---|---|
| Walk / jump | A / D, Space | left stick, A | the stick, JUMP |
| Create / Disintegrate | LMB / RMB | LT / RT | MAKE / BEAM |
| Guard | Shift | RB | GRD |

The input in use is tracked by `scripts/input_mode.gd` (autoload `InputMode`).
To write a hint with per-input wording in a `.lvl` file, put the three wordings
in a group, `{keyboard|gamepad|touch}`, for example `{Shift|RB|GRD}  guards`.
`devtools/qa_hints.tscn` checks every hint in all three wordings.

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
placed in the sandbox only so far. Level 5 now has a cannon, but it is the last
level and nothing after the cannon can hurt you, so a potion there would heal
you just before the victory screen; placement waits on the first level that is
followed by another.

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

**Everything outside that box is greyed out.** `scripts/out_of_bounds.gd` draws a
dark sheet over everything past `Level.play_area()` — the same rect the fence is
built from and the camera is clamped to. It exists because the brick background
is a `CanvasLayer` that fills the screen whether or not there is level behind
it, so the void above a short level looked exactly like the room the player was
standing in, and the edge of the world was invisible until you walked into it.
Three descriptions of one boundary would be two too many, so the test asserts
the shade, the fence and the camera all come from the same rect.

## Level flow

`GameFlow` (autoload, `scripts/game_flow.gd`) owns the level order, progress, and
death. Levels live in `scenes/levels/`; walking into a `Door` calls
`GameFlow.next_level()`, and running off the end of the list returns to the menu.
To add a level: duplicate a level scene, draw its tiles into the `Ground` layer,
move the `Player` and `Door`, and add its path to `GameFlow.LEVELS` — the menu
grows a button for it automatically.

**A level's tiles live in the scene.** The five levels are drawn into the
`TileMapLayer` and saved with it, so opening one in the editor shows the map, and
editing the map is editing the level. `scripts/level.gd` paints `solid_rects` only
into a layer that is **empty**, which is the other way to build a room: a line of
rectangles instead of a drawing, no editor pass, and nothing to look at until it
runs. The sandbox is built that way on purpose — its layout changes with every
experiment — and so is the combat fixture under `devtools/`.

**The exit can be gated on clearing the room.** A `Door` starts sealed and shows
how many enemies are left; the level unlocks it when the last one dies. The five
levels and the sandbox set `door_needs_clear = false`: there is nothing in them
to fight, and what stands between the player and the exit is the route.

**Progress.** Reaching a level unlocks it. `unlocked` is the highest index reached,
saved to `user://progress.cfg` so it survives a restart. `Start` becomes
`Continue - Level N` once there is progress, and `GameFlow.reset_progress()` clears
it (delete `user://progress.cfg` to lock everything again by hand).

**Level select** is its own screen, `scenes/level_select.tscn`, reached from the
menu's *Select Level* button. It builds one entry per `GameFlow.LEVELS` item;
locked ones read `Level N - <name> - locked` and are disabled. Back or Esc returns
to the menu.

### The five levels

**They are a puzzle tutorial, and there is nothing in them to fight.** One idea
each, in the order the verbs arrive: walk, build, unmake, unmake *downward*, then
all of it at once. The combat levels they replaced are recorded in `TODO.md`.

Layouts are chosen against the player's actual movement numbers — a jump clears
~39px of height and ~65px of gap, so four tiles across is the most a run-up buys
and two tiles up is the most a standing jump reaches. Every barrier below is
asserted against those numbers in `devtools/test_gameplay.gd` rather than against
the number it was designed from.

| # | Name | Teaches | The barrier |
|---|---|---|---|
| 1 | First Steps | walk, jump, and Create as a platform | an exit shelf four tiles up, reachable off two stacked blocks |
| 2 | The Ditch | a thrown block sets where it lands | an eight-tile ditch, twice what a running jump clears |
| 3 | Unmake | the right hand clears a path | two sealed corridors: one plugged with loose blocks, one with breakable wall — and a third wall, past the exit, that seals a room nobody has to find |
| 4 | Down | the floor is a wall you can go through | the only way into the exit chamber is two breakable tiles in its ceiling |
| 5 | The Long Way | all of it, plus weight and the guard | ditch, then a plug with a cannon behind it, then a balance that only lifts you if you load the other tray |

A hint or two is written into each level as a `Label` in world space, placed where
it is needed rather than at the start. Levels 1–4 have nothing in them that
attacks. Level 5 has one cannon, on the corridor floor just past its plug, firing
back along the way you came: while the plug stands it shoots into the plug's
back, and breaking the plug opens its firing line. A hint by the plug teaches
the guard, and the cannon is also inside beam range from the hole — two answers.

**A door you have walled off yourself says so.** Your own blocks can seal an open
exit, and that is allowed — walling yourself in and cutting out is a puzzle, and
the beam is free. But a player standing near an open door with one of their own
blocks on the line to it sees "your block is in the way" over the door.

**The hidden room** (`scenes/hidden_room.tscn`, `scripts/hidden_room.gd`) is in
level 3, two tiles past the exit: a dead end in the rock with two cracked tiles
in it, and a room behind them. The room is real from the first frame — its air
and its floor are in the map, and the flood-fill test proves the only way in is
through the wall — but a grey sheet is drawn over it
until the seal breaks, then fades out. It finds its own wall (any breakable
touching its rect) rather than being wired to one by hand, and any hole is
enough: waiting for the last tile of a two-tile seal would mean telling a player
who has already looked through the gap that there is nothing there.

The room is **optional** and the test says so: the exit is before it, and
clearing the plugs that are actually on the route leaves the secret sealed.

**The balance** (`scenes/scale.tscn`, `scripts/scale.gd`) ends level 5. Two trays
on an arm: load one and the other rises, with the player riding it to the exit
shelf. It is the first thing in the game that asks what a block *weighs* rather
than where it is, so the four blocks a full energy pool buys are spent as
counterweight instead of as floor.

It is **weighed, not simulated**. A pinned `RigidBody2D` arm would be the obvious
build and does not work: a `CharacterBody2D` has no mass as far as the physics
server is concerned, so the player could stand in a tray and the arm would never
notice them. The load on each side is counted instead — a block is worth one, the
player one — and the trays are moved to match. They are `AnimatableBody2D` with
`sync_to_physics`, so everything the player can see is still physical: the tray
carries whatever is standing in it.

The other half of the mechanic is in `created_block.gd`: **a block that lands in
a tray does not freeze.** Freezing into terrain is what makes a thrown block
useful everywhere else, and it is exactly wrong here — terrain has no weight, and
a frozen block would hang in the air the moment the tray moved out from under it.
A block in a tray joins the landed-block layer without freezing, so blocks pile
on each other and the player can stand on the pile, and it stays an object for
good: there is no moment afterwards at which turning it back into wall would be
right.

Levels are scenes, and every one uses the same `scripts/level.gd`:

| Export | Meaning |
|---|---|
| `solid_rects` | solid tile rectangles, in tile coords — only painted into an empty layer, and empty on all five levels |
| `breakable_rects` | the same, for breakable walls; the five levels instance `breakable_wall.tscn` by hand instead |
| `target_cells` | loose blocks to shoot; likewise instanced by hand in a level you want to be able to read |
| `fall_margin` | drop below the lowest tile before a fall kills you |
| `door_needs_clear` | gate the exit on defeating every enemy (default on, off in all five) |
| `ceiling_headroom` | tiles of room above the highest tile before the ceiling — **0** in all five, because a gap over a wall is a route over it |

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
so an enemy hit you through the block you were standing on. Both have live
reproductions in `devtools/qa_probes.tscn`, which report CLEAR.

**The beam reaches bodies in contact with you.** Its cast starts `CONTACT_REACH`
(16px) *behind* the hand rather than at it. A body in contact with the player —
an enemy pressed against them, a block they have been shoved into — sits level
with or behind a cast that begins 10px in front, and such a cast swept straight
past it. An enemy that closed to contact was unhittable at exactly the moment it
was most dangerous. (The player and enemies collide as of 2026-10-24; they used
to walk through each other, which made this worse, but contact still puts an
enemy inside the first 10px.) The cast is lengthened to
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
scenes/         player, enemy, door, created_block, scale, hidden_room, damage_number, fx_burst, menus
scenes/levels/  level_01 .. level_05 — tiles drawn into each scene, not painted at load
scripts/        one script per scene, plus the GameFlow autoload
devtools/       headless checks + combat_room.tscn — never loaded by the game itself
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
godot --headless --path . devtools/qa_tutorial.tscn     # adversarial pass over the five levels
godot --headless --path . devtools/qa_sandbox.tscn      # adversarial pass over the sandbox
godot --headless --path . devtools/qa_probes.tscn       # one repro per known bug
godot --headless --fixed-fps 60 --path . devtools/qa_touch.tscn       # the touch controls, pause menu and Back
godot --headless --fixed-fps 60 --path . devtools/qa_hints.tscn       # hints in keyboard, gamepad and touch wording
godot --headless --fixed-fps 60 --path . devtools/qa_levels.tscn -- touch   # all 50 solutions played through the touch controls
godot --headless --fixed-fps 60 --path . devtools/wide_audit.tscn     # what 20:9 / 19.5:9 / 4:3 screens show of each level
godot --path . --resolution 1200x540 devtools/touch_shots.tscn -- 07 20x9   # a level at 20:9 with the touch controls
godot --path . devtools/shot.tscn -- res://scenes/main_menu.tscn out.png 30
```

`test_gameplay.tscn` covers the exit gate, the world fence and camera box, the kill
plane, the boss bar binding, the energy limiter, line-of-fire blocking, level 1's
two-block jump, that every enemy in every room can be beamed from somewhere the
player can stand, and that every level can be entered and crossed. It also asserts
what makes the five levels a tutorial: no enemies, an exit that opens on its own,
tiles that are in the scene rather than painted at load, and — for each level — the
one barrier it is built around, measured against what the player can actually do.
A level whose obstacle can be walked around fails here. It exits non-zero on
failure, as does `check_project.tscn`.

The rules that are *about* enemies need enemies, and the levels no longer have
any, so they stage in **`devtools/combat_room.tscn`**: a fixture with a pit, a
ledge, a gated exit and one of each archetype. It is not on the level chain and
nothing navigates to it. Tests pick the one enemy they are measuring and free the
rest — a full roster will otherwise answer the question for them.

`qa_tutorial.tscn` is the adversarial pass over the five levels, and like
`qa_sandbox.tscn` it is **deliberately not written to pass**: `test_gameplay`
asks whether each barrier obstructs and whether its intended solution works,
while this asks the questions a player asks by accident — standing under the
thing that moves, breaking half of it, running out of energy at the bottom of a
hole, walling yourself in. It reports PASS / FAIL / BLOCKED, and BLOCKED is the
serious one: a zone the player cannot get through makes everything past it
unreachable.

It currently reports **35 pass / 0 fail / 0 blocked**. The four defects it
found on level 5's balance are fixed, and a fifth (E, the beam) was withdrawn as
a staging error in the probe; all five are written up in `TODO.md` under *Bugs
found in testing*. Read that section before changing the balance.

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
