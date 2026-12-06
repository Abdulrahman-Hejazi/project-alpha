# Handoff — Phase 2, as of 2026-10-20

Written for whoever picks this up next, including a future me. It is a narrative
of how the project got where it is and what will bite you; it is **not** the
task list and not the design. `TODO.md` is the authority for open work and
carries the full puzzle brainstorm; `game_design_doc.md` records the original
decisions and a "Superseded by the build" section for the ones that have moved.
Where this document and those disagree, they win.

All work sits on branch **`feature/phase_2`**, **not pushed**. `main` is
untouched at `48771ff`.

---

## Where the project stands

Phase 1 was a combat platformer for mouse and keyboard: 8-direction aim, two
hold-to-fire hands, five levels ending in a boss. It is built and shipped as
`v0.1.1` with a Windows build.

**Phase 2 turns it into a physics puzzle game that also runs on Android.** The
two hands and the destructible/creatable world survive; combat is demoted to one
obstacle among several. That reframing is the reason for most of what follows —
the Archmage is gone from level 5 because a puzzle game's climax should not be a
boss duel, and cannons exist because a puzzle can be built against a metronome
in a way it cannot be built against something that wakes on sight.

**The five levels are a puzzle tutorial as of 2026-10-20**, with nothing in them
to fight: First Steps, The Ditch, Unmake, Down, The Long Way. That is the first
piece of the game to follow the reframe all the way through rather than running
alongside it, and it is described below.

The groundwork is finished. **Nothing left on the list is blocked on code.**

## What Phase 2 added

Five mechanics, all tested, all in `TODO.md` with the reasoning:

- **Aim went from 8 directions to 32** (11.25°). Mostly an art change, since
  `arm.frame` indexes the sheet directly. It is Disintegrate that wanted it: at
  the 190px beam range an 8-way step skipped ~145px of arc, so targets sat in
  gaps you could not aim into.
- **A guard, on its own action** (L / Shift / middle mouse). Holding it slows you
  and occupies both hands. The perfect window is measured **from the press, not
  the hit**, so holding through an attack stops parrying — that is the whole
  mechanic. A parry costs no health, refunds energy, and turns an incoming shot
  around along your own aim.
- **Cannons** — fixed emplacements firing on a clock, solid and destructible.
- **Health potions** — `heal()` returns what it actually restored, so a potion
  declines to be consumed at full health instead of evaporating.
- **Breakable walls** — `breakable_rects` on `Level`, with four damage stages
  keyed to health so the cracks say how much beam is left to spend.

Transmute regen was cut 22/s → 14/s at the same time, which matters more than it
looks: every "build under a rate limit" puzzle idea is a function of that number.

## The levels, and why they are drawings now

Two things changed together, because they are the same request: a level should
be a puzzle, and a level should be something you can open and look at.

Each of the five teaches one idea and is built around one barrier — a shelf out
of jump range, a ditch twice as wide as a running jump, a corridor plugged with
something you have to unmake, and at the end a balance you have to load before it
will lift you. `TODO.md` carries the maps and the reasoning; the
short version is that nothing in them attacks, and the exits are open from the
first frame, because what holds the player back is the route.

**Their tiles live in the scene.** `level.gd` used to paint every room from
`solid_rects` at `_ready()`, so opening a level in the editor showed an empty
`TileMapLayer`: the map only existed while the game was running. `_paint_tiles()`
now returns early on a layer that already has cells, so an authored level keeps
what it was saved with and `solid_rects` stays available for rooms nobody needs
to look at — the sandbox, and the test fixture below. Breakable walls and loose
blocks are instanced as children in these levels for the same reason.

Two things to know before editing one:

- **`ceiling_headroom` is 0 on all five, deliberately.** The default 2 leaves
  air above the highest tile, and in a room whose walls reach the top of the map
  that air is a route *over* every wall for anyone patient enough to build a
  tower. Three of the five are built around a plug, so that gap would have
  skipped the whole lesson. A test found it; nobody saw it by eye.
- **A level's barrier is asserted, not assumed.** `test_gameplay` measures each
  shelf and ditch against the player's own movement numbers and flood-fills the
  open space to prove the plugged levels really are sealed. Redraw a map and it
  will tell you if the obstacle can now be walked around.
- **Two things are drawn rather than built.** `out_of_bounds.gd` greys out
  everything past `Level.play_area()`, and `hidden_room.gd` greys out level 3's
  secret until its wall comes down. Neither is a body, neither is in the
  tilemap, and both take their rect from somewhere else — the play area from the
  level, the room from its own `size`. If a boundary ever looks wrong, check
  whether the fence, the camera and the shade still agree.
- **The balance in level 5 is weighed, not simulated**, and the reason is worth
  knowing before you try to "fix" it: a `CharacterBody2D` has no mass, so a
  physically jointed arm would never feel the player standing in a tray. The
  load on each side is counted; the trays are `AnimatableBody2D` so they still
  carry what is in them. Its other half is a rule in `created_block.gd` — a
  block that lands in a tray never freezes into terrain, because terrain has no
  weight and would hang in the air when the tray moved.

## The dev suites have their own room now

Every suite used to borrow its enemies from whichever level had the right
archetype — level 1's melee, level 2's gunner, level 5's mages. Enemy-free
levels would therefore have quietly emptied a bug-regression suite rather than
failing it, which is this project's signature failure mode.

They stage in **`devtools/combat_room.tscn`** instead: a flat hall with a pit, a
ledge, a gated exit and one of each archetype. It is not on the level chain and
nothing navigates to it, so no level redesign can break a combat assertion
again.

It comes with one hazard worth remembering: the roster is full, so "did the
melee enemy hit the player" is a question any enemy in range can answer. Both
suites have a `_solo()` that frees everything but the one under test. Use it.

## The sandbox is the prototype surface

`scenes/test_level.tscn`, 120×34 tiles, `ceiling_headroom` 12 so towers have
somewhere to go. Zoned left to right so experiments do not interfere:

| Tiles | Zone |
|---|---|
| 2–21 | spawn, loose blocks to shoot, and three crates at 2–3 (a stack of two and one beside it) |
| 22–29 | a ditch with a floor — too wide to jump, so you build across |
| 34–43 | a breakable wall blocking the corridor, ledges either side |
| 46–62 | cannon crossfire with cover pillars — the place to practise parrying |
| 63–78 | open tower shaft, a breakable pillar, and a 2-tile bottomless slot at 76–77 for throwing blocks away |
| 80–95 | stepped platforms up to a high ledge with a potion |
| 96–109 | a fight, a shelf, a gunner |
| 114 | the exit (deliberately unlocked — it returns to the menu) |

Reset is an on-screen button with **R** as a convenience. The button is the
interface on purpose: a keyboard-only reset would not survive the touch port.

Try the next puzzle idea here before it becomes a level. The cheapest useful
step is one of the no-new-code puzzles in `TODO.md`'s brainstorm — find out
whether any of it is fun before building the machinery for the rest.

## Running things

The engine is not on PATH. Use the `_console` build so stdout is captured:

```sh
G="/d/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"
"$G" --headless --path . devtools/check_project.tscn   # CHECK RESULT failures=N
"$G" --headless --path . devtools/test_gameplay.tscn   # TEST RESULT failures=N
"$G" --headless --path . devtools/qa_probes.tscn       # CLEAR / REPRO per claim
"$G" --headless --path . devtools/qa_sandbox.tscn      # SANDBOX RESULT pass/fail/blocked
"$G" --headless --path . devtools/qa_tutorial.tscn     # TUTORIAL RESULT pass/fail/blocked
```

**`qa_runner` is the exception.** As the current scene it deletes itself on the
first navigation and hangs. It only runs registered as an autoload —
`QARunner="*res://devtools/qa_runner.gd"` under `[autoload]` in `project.godot`,
then `"$G" --headless --path .` with no scene. Back up `project.godot` and
restore it afterwards, or every normal run starts the suite.

Screenshots need a **real** run; `--headless` renders nothing:

```sh
"$G" --path . devtools/shot.tscn -- res://scenes/test_level.tscn out.png 50
"$G" --path . devtools/qa_shots.tscn -- <outdir>   # includes one of each level
```

`qa_shots` now opens with a frame of each tutorial level at its spawn. After
editing a map, look at those: a wrong map is obvious in a picture and invisible
in an assertion.

Clean state is: check 0, gameplay 0, sandbox 0 fail / 0 blocked, tutorial
35 pass / 0 fail / 0 blocked, runner 0 failures **and 0 notes**, probes 0 REPRO.
A to D, all on level 5's balance, were fixed on 2026-10-21; E was withdrawn on
2026-10-24 as a probe staging error (the player had been put inside a block).
The runner carried two standing NOTEs
for a long time and both are now resolved, so a NOTE reappearing is a signal.

## Android (branch `feature/android`, 2026-12-06)

- **Hints follow the input in use** (`scripts/input_mode.gd`, autoload
  `InputMode`): keyboard, gamepad or touch wording, switching live. Level hints
  write per-input wording as `{keyboard|gamepad|touch}` groups (L1 x2, L3, L5,
  L31, L33). The main menu's control list, the sandbox's Reset and the HUD
  tooltips follow too; there's no R tooltip in touch. Checked by `qa_hints`.
- **Touch controls** (`scripts/touch_controls.gd`, added by the HUD to every
  level):
  - A floating joystick on the left; an aim pad, MAKE, BEAM, JUMP and GRD on
    the right. All of them press the existing input actions, so no gameplay
    code knows about touch.
  - They show on a phone, or on the first touch elsewhere, and hide on any
    key, pad or real mouse.
  - **Trap:** Godot turns every touch into an emulated left click, which is
    Create. On touchscreens the mouse buttons are therefore taken out of the
    input map until a real mouse moves.
  - It has to happen *before* the tap: Godot counts a press as just-pressed
    for that tick even if it is released in the same frame.
  - The player ignores emulated mouse motion (`DEVICE_ID_EMULATION`).
- **Pause menu** (`scripts/pause_menu.gd`): from the HUD's II button, Android
  Back (`GameFlow.go_back()`), or the app being backgrounded. Back quits only
  from the main menu.
- **Licences screen** (`scenes/licenses.tscn`): built from `Engine.get_*`
  licence data at runtime. On Android it also shows the AndroidX/Kotlin
  Apache-2.0 notice from `licenses/Apache-2.0.txt`.
- **Camera:** the limits now use the real viewport (`Level.limit_camera_for`),
  so `aspect="expand"` works on 20:9 phones and 4:3 tablets. A room narrower
  than the screen is centred.
- **Wide-screen audit:** run `devtools/wide_audit.tscn`. No level needed a fix.
- **Proof that every level can be finished by touch:** `qa_levels -- touch`
  replays all 50 solutions through the on-screen controls at par.
- **Tooling on this machine:**
  - Android SDK in `%LOCALAPPDATA%\Android\Sdk` (cmdline-tools, platform-tools,
    build-tools 36.0.0, emulator, the android-35 x86_64 image).
  - JDK 21; the debug keystore is in `%USERPROFILE%\.android`.
  - The Android templates are installed. The editor settings point at all of
    them.
- **Not done (the owner's):** the release keystore and signing (README,
  *Release signing*), the final package name, Play Console.

## Traps, and why they cost so much

Two classes, and both are worth reading before you debug anything.

**A parse error reads as a hang.** A GDScript that fails to parse leaves the
scene inert, `_ready()` never runs, and a headless run idles forever printing
nothing — stdout is block-buffered through a pipe and lost when the process is
killed. If a suite produces no output, suspect a parse error first and use
`printerr` markers to find where it stopped. The most common cause by far is
`:=` failing to infer from a Variant: anything read off a `Node`-typed reference
is a Variant, so `var hp := player.health` is a parse error, not a warning.

**The harness has lied more often than it has failed.** Every case so far was a
probe asserting something true about a scenario that never happened:

- `check_project` printed `failures=0` over a project that could not run.
  `ResourceLoader.load()` returns a *non-null* resource for a script whose parse
  failed, so the `== null` test never worked anywhere. It asks
  `can_instantiate()` now, and reads `[ext_resource]` paths as text because
  `get_dependencies()` segfaults the engine on 4.7.2.
- Cannons fired shots that travelled 0px, dying on their own barrel, and the
  test passed because it asserted a projectile *existed* — and one did, for a
  single frame.
- A parry test tracked the wrong cannon's shot, so contact never happened and
  "the parry refunded energy" passed on ordinary regen.
- A bridge test set `player.aim_dir` directly, which `_update_aim()` overwrites
  from the mouse every frame; headless has no cursor, so four blocks were thrown
  up-left and counted as a successful bridge.

The lesson that generalises: **assert the consequence, not the existence.**
Measure travel, damage, the state change — not the object. `TODO.md`'s
"Sandbox test pass" section has the full list.

Lower-level engine traps live in the same section and in the comments at
`devtools/check_project.gd` and `scripts/projectile.gd`.

## What is left, and what each needs

Fourteen open tasks, none needing code:

- **Decisions only you can make** — the game's name (it gates the Android
  package name, which is permanent once published), a balance playtest, what the
  unlockable ability actually is, and two enemy-AI design questions that were
  explicitly left open on 2026-10-12.
- **Assets** — hand-drawn pixel art, the UI font, audio. Everything under
  `assets/` is procedurally generated by `pixelforge.py` and labelled
  placeholder.
- **Credentials** — the Android SDK and a release keystore. Note `.gitignore`
  excludes `export_presets.cfg` precisely because the Android preset stores
  signing passwords, so that preset will only ever exist on one machine, and
  losing the keystore means never updating the listing.
- **The deliberate trade-offs were ruled on 2026-10-24** — blocks may still
  seal an exit but the door says so, the player and enemies collide, a block
  landing on the player is caught above them, and level 5 has a cannon. Only
  potion placement is left, and it waits on a level that is followed by
  another. The loose crate exists, as a level object. `TODO.md` has each
  ruling on its entry.

Two things genuinely half-finished rather than out of scope, both recorded as
open questions on the breakable-wall entry: **enemy fire does not break walls**
(a shot dies on any solid contact without damaging terrain), and **walls do not
fall when the floor goes**. Letting a cannon chew through its own cover is a
strong puzzle idea and a balance risk in the combat levels, which is why it was
left as a decision instead of guessed at.
