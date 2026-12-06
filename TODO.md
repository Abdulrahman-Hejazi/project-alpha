# project-alpha — TODO

## Open tasks at a glance

Snapshot taken 2026-10-24: **9 open, 59 done**, plus potion placement (#14),
which is a note on a done entry rather than a task of its own. This is an index, not a second
source of truth — every entry below is written out in full further down, and
this list has to be updated by hand when one is closed. If it ever disagrees
with the body of the file, the body wins.

Open items come in two kinds: **work that needs a human decision** (a name, a
balance playtest, an unlockable ability), and **work that needs assets or
credentials** (hand-drawn pixel art, audio, an Android keystore).

No defects are open, and nothing on the list is blocked by code. On 2026-10-24
the deliberate trade-offs were all ruled on: blocks may still seal an exit but
the door now says so, the player and enemies collide, a block landing on the
player is caught above them, and level 5 has a cannon that teaches the guard.
The loose-crate question that blocked the physics direction was settled the
same day - crates exist, as level objects. Melee keeping one move was ruled
deliberate.

### Needs a decision or a playtest (4)

| # | Task | Why it is not code |
|---|---|---|
| 1 | Name the game | a naming call, and it gates the Android package name, which is permanent once published. *Deferred 2026-10-24: "project alpha" stays until something ships to a store* |
| 2 | The stat pass is a first pass, not a balanced one | the numbers are self-consistent; only play tells you if they are good |
| 3 | No unlockable ability beyond the base two hands | the doc never settled what the ability is. *Still undecided as of 2026-10-24* |
| 4 | Enemy cover is opportunistic | AI design, not AI plumbing. (Its sibling, melee having one move, was ruled deliberate) |

### Needs assets or credentials (5)

| # | Task | Why it is not code |
|---|---|---|
| 5 | Replace the placeholder sprites with real pixel art | everything in `assets/` is generated and labelled placeholder |
| 6 | The UI font is generated too | same, for the 5x7 bitmap face |
| 7 | No audio at all | no sound exists in the project |
| 8 | Android release signing | debug APK, touch controls and preset done on `feature/android` (2026-12-06); the release keystore and final package name are the owner's (README, *Release signing*) |
| 9 | Write the front-page README | needs the name, a screenshot and a pitch, so it waits on #1 |

### Waiting on a level that does not exist yet (1)

| # | Task |
|---|---|
| 14 | Level placement for health potions — *the pickup works and the sandbox has two. Level 5 now has a cannon, but it is the last level and nothing after the cannon can hurt you, so a potion there heals you just before the victory screen. Where one belongs waits on the first level that is followed by another* |

### Where to start

The groundwork is finished and the loose crate exists, so the next move is
**content, not plumbing**. The five levels are a puzzle tutorial - walk,
build, unmake, unmake downward, then all three with a cannon guarding the way -
and the next question is what comes *after* it. The sandbox is where to answer
it: three crates sit left of the spawn, next to the loose blocks. Build a crate
puzzle and one of the no-new-code puzzles from the brainstorm below, and find
out which is fun.

## Phase 2 — mobile, and a physics puzzle game

The direction changes here. Phase 1 built a combat platformer for mouse and
keyboard: 8-direction aim, two hold-to-fire hands, five levels of enemies.
Phase 2 keeps the two hands and the destructible/creatable world and turns them
into **a physics puzzle game that also runs on Android**. Combat stops being the
point — it becomes at most one obstacle among several — and the levels become
problems you solve by building, unmaking and toppling.

That reframes a lot of what is already written below: the touch-scheme question
under Release is no longer optional polish, and the Balance section's enemy
stat pass matters much less than how a thrown block behaves when it lands on a
slope.

### Puzzle mechanics — the design brainstorm

Nothing here is committed yet. It is the vocabulary the levels will be built
from, written down so the groundwork tasks below know what they are groundwork
*for*. Read it against what the two hands actually do today, which is sharper
than the design doc suggests:

- **Create** throws a `RigidBody2D` at 285 px/s along the 8-direction aim. It
  freezes into static terrain on *first solid impact*, snaps to the 16px grid
  and zeroes its rotation (`scripts/created_block.gd`, `_land()`).
- **Disintegrate** is a 4px-radius shapecast, 190px long, that calls
  `disintegrate()` on the nearest thing exposing that method. 70 dps against a
  40 HP block.

Four consequences are already puzzle mechanics rather than quirks:

- **Four blocks now, then one per ~1.8s.** 100 energy, 25 a cast, 14/s regen —
  the pool is a rate limit, not a total, so "how much can you build before the
  thing arrives" is a timer that can be designed against. (It was 22/s when this
  was written; the regen cut is recorded under the Phase 2 tasks below.)
- **~0.6s to chew one block.** Removal has a real cost, so a wall is a decision.
- **Throw range is short** — roughly 3-4 tiles before a flat throw drops a tile,
  derived from `gravity_scale = 1.2` and not yet measured. You cannot build at a
  distance; you build to where you stand, then stand on it. Measuring this
  properly is a first job for the new sandbox.
- **Freeze-on-first-impact is a placement tool.** Fire at a wall face and the
  block sticks where it hit, grid-snapped. Cantilevers out of a wall are free.

#### The decision that blocks the others

`_land()` snaps to the grid and sets `rotation = 0.0`, permanently. That is
excellent for **construction** puzzles and flatly incompatible with
**toppling and balancing** ones. The only moving *body* in the game is still a
block in flight for under half a second — cannons added moving hazards, but a
projectile is an Area2D on a fixed path, not something that can be stacked,
balanced or knocked over. So "physics puzzle game" stays aspirational until
this is settled.

The proposal is **both, as two readable object types**: the frozen block is
*terrain*, and a second body that never freezes is an *object* — a loose crate
that stacks, pushes and topples. Mechanically the crate is close to an export
flag on the existing script, and the two read differently enough that the player
learns which is which immediately.

**Decided 2026-10-24: yes, as a level object.** Create still makes terrain;
crates are placed by the level. Built as its own body rather than an export flag
on `created_block.gd` in the end - see the crate entry under Phase 2 tasks.
Whether the left hand should ever *make* one is a separate, open question.

#### Lead candidate: blocks have a size

Scaling is the strongest idea of the set, because it makes the two hands a
genuine pair rather than build-and-undo — and it needs no third verb if the beam
**shaves instead of only destroying**. Spend the existing 40 HP per *tile of
volume* rather than per block and Disintegrate becomes a chisel: Create makes
big, Disintegrate makes smaller, same two buttons, properly symmetrical additive
and subtractive sculpting.

Puzzles that fall out of it:
- **Same budget, opposite answers.** Cost by area, so 100 energy buys four 1x1s
  *or* one 2x2. A gap needs reach — four tiles of bridge. A pressure plate needs
  mass — one 2x2. Identical resource, mutually exclusive solutions.
- **Shave to fit.** A lever balancing at exactly 3 mass units when you can only
  create 1 and 4, so a 2x2 has to be chiselled down to three tiles.
- **Size is range.** Heavy throws shorter (see the notes below), so a far ledge
  forces small blocks — and a far ledge that *also* needs mass becomes two
  stages: scaffold out, get close, then place the heavy one.
- **Squeeze through.** A one-tile passage a block has to get past, so it must be
  shaved first.
- **Keystone.** A big block holding something up; shrink it and the load drops.
  Needs the non-freezing crate.
- **Growth as a piston.** Grow a block wedged in a gap and it has nowhere to go,
  so it pushes. A force source from nothing — but growing *into* solid terrain
  needs an explicit rule: refuse, or eject.

Five implementation notes, because most of them bite:
1. **The grid snap is hardcoded to a 16px block.** `_land()` computes
   `(pos - Vector2(8, 8)).snapped(Vector2(16, 16)) + Vector2(8, 8)`, where the
   8s are half of one tile. A 2x2 block's centre belongs on a grid *vertex*, not
   a cell centre, so the offset depends on size parity. Get it wrong and
   even-sized blocks land 8px off-grid from all the level geometry.
2. **Mass is 1.0 and nothing sets it.** There is no `mass` anywhere in
   `scripts/`, and Godot does not derive it from shape area. Every mass-based
   puzzle — levers, plates, counterweights — needs it set explicitly from size.
3. **Health has to scale or big blocks are free to remove.** At a flat
   `max_health = 40` a 2x2 melts in the same 0.6s as a 1x1. Per-tile HP gives a
   2x2 about 2.3s, which is the asymmetry worth having: cheap to create,
   expensive to unmake.
4. **Throw speed ignores mass.** `_do_create()` sets
   `block.linear_velocity = aim_dir * throw_speed` directly rather than applying
   an impulse, so a 4x heavier block would fly exactly as fast and far. Switch to
   an impulse or divide by mass — either way heavy becomes short-range, which is
   what the "size is range" puzzles above are built on.
5. **Do not stretch the sprite.** `created_wall.png` is exactly 16x16 and the
   project runs nearest-neighbour filtering
   (`rendering/textures/canvas_textures/default_texture_filter=0`), so scaling
   the sprite 2x gives 2x2-pixel chunks that visibly break the pixel grid every
   other sprite shares. Tile the texture across the larger collision shape
   instead, for 1:1 pixels at any size. The obvious implementation is the wrong
   one here.

Scaling also argues for the mobile port rather than against it: pinch-to-scale
is the one gesture with no decent mouse equivalent, so it is a mechanic touch
*improves* instead of merely tolerating.

#### Puzzles that need no new code at all

Prototypable in the rebuilt sandbox the day it exists, which makes them the
cheapest way to find out whether any of this is fun:

- **Build-to-cross under the rate limit.** A gap wider than four blocks, so you
  build, step onto your own work, wait for regen, continue. The short throw
  range does the work unassisted.
- **Carve a firing line.** A target behind a wall: chew exactly one hole, shoot
  through it, then rebuild the wall because something above needs it as a floor.
- **The block cap as a verb.** Exceeding `max_created_blocks = 24` disintegrates
  the oldest block, but `_evict_over_cap()` never takes the one you are standing
  on. So: build a staircase, climb it, keep building, and the cap eats the
  staircase behind you. An escape route that deletes itself — an
  anti-frustration mechanism turned into a mechanic.
- **The pit as a bin.** Blocks thrown into a pit are freed by the kill plane, so
  a room where you have over-built and must dispose of blocks to reopen a path.
- **Seal yourself in.** "Created blocks can seal your own exit" is filed as a
  defect under Bugs found in testing; as a puzzle it is the solution — wall
  yourself off from a hazard, then cut your way out.

#### Pieces worth one new body each

- **Cut the rope.** A weight on a rope, and the beam becomes a cutting tool.
  Cheapest of the set, because a rope segment only needs a `disintegrate()`
  method — the interface already exists.
- **Pressure plate** that opens at N mass. Each tile costs energy, so "how much
  do I spend" is the puzzle.
- **Seesaw / lever**, which uses throw velocity directly. *Built as the
  balance in level 5 (2026-10-20), though not the way this line imagined it:
  what moves the arm is counted weight, not throw velocity. See the entry under
  Phase 2 tasks.*
- **Counterweight lift** — fill a bucket, ride the other side up.
- **Roll a ball to a goal**, sculpting the track by creating to raise and
  disintegrating to lower. The one where both hands are exactly equal, and it
  needs a single new body.

#### Enemies become obstacles, which needs a collision fix first

The reframe is enemies as moving hazards rather than fights: a patrol to bridge
over, a line of fire to wall off, a melee enemy to drop a block on.

**That last one does not work today.** A block in flight has
`collision_mask = 9` in `scenes/created_block.tscn` — terrain plus landed
blocks. Enemies are layer 4 and the player is layer 2, so a thrown block passes
straight through every character, deals no damage, and will not freeze on one
either. The comment in `created_block.gd` about the thrower exception says other
characters "are handled by the in-flight collision layer instead", which reads
as intent the mask never implemented. Crushing needs the mask widened *and* a
damage-on-impact path, and widening it will change how every existing throw
behaves — a block will now freeze the instant it clips an enemy.

#### Failure has to be cheap

Puzzles mean failed attempts, and blocks are permanent at ~0.6s each to remove,
so a botched attempt currently has to be un-built by hand. Instant per-puzzle
restart should be a standard verb rather than a convenience — which is the
sandbox reset button below, generalised to every level.

### Phase 2 tasks

Done so far. These landed before the groundwork tasks below, because they are
mechanics rather than level work — the sandbox rebuild wants something to
put in it.

- [x] **Aim went from 8 directions to 32** (2026-10-11). 11.25° steps.
      `DIR_COUNT` in `scripts/player.gd` is the single number; the old 8-entry
      `DIRS` table is gone, because `frame_dir()` derives the vector by rotation
      and is the exact inverse of `aim_frame()`.

      It was an art change more than a code one: `arm.frame` indexes the sheet
      directly, so 32 directions means 32 frames. `aim_arm()` in
      `pixelforge.py` was already parametric on a unit vector, so the strips
      regenerated at 512x16 with no hand-drawn work.

      The thing worth remembering is that **the count lives in three places** —
      `AIM_DIRS` (pixelforge), `DIR_COUNT` (player.gd), `hframes` on `$AimArm`
      (player.tscn) — and they have to agree or the arm points somewhere the
      beam does not. `ASSETS.md` says so now.

      A 16x16 cell with a 6px glove radius looks far too coarse to carry 32
      poses, and the expectation was that frames would collapse into duplicates.
      They do not: checked against the generated PNG, all 32 are byte-distinct.
      Adjacent frames differ by about a pixel, which is what makes a sweep read
      as a sweep.

      Where the precision actually lands is Disintegrate. At the 190px beam
      range an 8-way step skipped roughly 145px of arc between adjacent angles,
      so targets sat in the gaps — and the chisel idea in the brainstorm above
      depends on being able to aim at one specific tile. Create gains less than
      it looks, because a landed block snaps to the 16px grid either way.

- [x] **Block, and a perfect block that parries** (2026-10-11). A third verb,
      on `block` (L / Shift / middle mouse).

      - Holding the guard costs: movement drops to `block_move_mult` (0.4) and
        **both hands are refused** while it is up. That is what stops "hold
        block and beam" being strictly better than either one.
      - A late guard softens a hit to `block_damage_mult` (0.3) rather than
        erasing it, or the timing window would be decoration.
      - `perfect_block_window` (0.18s) is measured **from the press, not from
        the hit**. Holding the button through an attack therefore stops
        parrying, which is the whole mechanic: it rewards reading the attack.
      - A parry takes no damage at all, opens a mercy window so a burst cannot
        punish the recovery, and pays back `parry_energy_reward` (15) energy.
        That reward is deliberately tied to the regen cut below — the pool paces
        your building, and reading an attack is how you buy time back.
      - A parried **projectile changes sides** rather than expiring:
        `Projectile._reflect()` re-aims it along the player's own `aim_dir` (so
        a parry is a throw, not a bounce), multiplies damage and speed, zeroes
        `fall_accel` so a parried lob flies straight, and re-masks it to
        `REFLECTED_MASK = 13` — terrain, enemies, landed blocks, with the player
        layer dropped so it cannot come back at the hand that turned it.

      Two implementation notes that are easy to get wrong a second time:
      - The re-mask has to be `set_deferred`. An `Area2D` cannot be re-masked
        inside its own `body_entered` callback — the physics server is mid-flush
        — which is the same constraint `created_block.gd` documents for freezing
        a landed block.
      - `take_damage()` consults the guard itself rather than leaving it to
        `guard_against()`. Melee calls `take_damage()` directly, so putting the
        check only in the projectile path would have made blocking work against
        shots and silently do nothing against fists.

      A reflected shot is currently **the only projectile in the game that can
      hit an enemy at all** — `projectile.tscn` masks the enemy layer out, which
      is why an ordinary enemy shot passes through its own allies. The brainstorm
      note above about crushing still stands; this does not fix it.

- [x] **Cannons** (2026-10-11). `scenes/cannon.tscn`, fixed emplacements that
      fire on a clock whether or not anyone is watching.

      Deliberately **not** enemies. An enemy wakes on sight and chases, which
      makes a room reactive; a cannon is a metronome, and a metronome is what a
      puzzle can be built against — you solve the gap between shots. It also
      answers the standing complaint under Observations that every room is
      passive until you walk into it.

      - Solid (layer 1), so it doubles as terrain to stand on and hide behind.
      - Destructible: it exposes `disintegrate()` and joins the `destructible`
        group, so the right hand is always an answer of last resort.
      - `phase` offsets it into the cycle, so two cannons on one interval make a
        corridor you have to time rather than rush.
      - `aim_degrees` is used exactly for the shot but **snapped to the nearest
        right angle for the sprite**, because a freely rotated 24x16 sprite
        resamples into mush — the same trade `projectile.gd` already makes.
      - `projectile_gravity` lets one lob over cover, reusing the arcing shot
        the earth mage already had.

- [x] **Health potions** (2026-10-11), closing the open item under Mechanics.
      `scenes/potion.tscn`, `heal_amount` 35 by default.

      `Player.heal()` returns **how much it actually restored**, and the potion
      declines to be consumed when that is zero. Walking over a potion at full
      health and watching it vanish is the kind of small theft players remember,
      and leaving it standing costs nothing — it is still there on the way back.

      Placed in the sandbox only. Putting them in levels 1-5 is level balance
      and a design call, not a mechanic, so that is still open.

- [x] **Transmute regen cut from 22/s to 14/s** (2026-10-11). At 22 a block cost
      1.1s of waiting, which is short enough to ignore; at 14 it is ~1.8s. The
      opening burst of four is unchanged, because that is `max_energy /
      create_cost` and neither moved — what changed is the pace *after* the
      burst, which is the half a build budget is made of.

      This is the number the puzzle ideas above lean on, so it is worth being
      explicit that it is a design lever rather than a balance tweak: everything
      in "build-to-cross under the rate limit" is a function of this value.

- [x] **Two documents now contradicted the code** (2026-10-11, fixed). The
      Phase 2 mechanics above changed things that `README.md` and
      `game_design_doc.md` stated as fact, and neither was updated with them.
      `ASSETS.md` and the script headers were, so the drift was confined to
      these two.

      `README.md`:
      - The Controls table says *"Aim — snapped to the 8 directions the art
        supports"*. It is 32.
      - The Controls table has **no Block row at all**, so the third verb is
        undocumented — and it is the one a new player is least likely to guess.
      - The Disintegrate row ends *"Not incoming shots — those are blocked or
        dodged"*. A perfect block now parries them, which is a third answer the
        sentence explicitly denies.
      - The transmute-energy table gives `energy_regen` as *"22/s — roughly one
        block every 1.1s sustained"*. It is 14/s and ~1.8s.
      - Nothing mentions cannons or health potions.

      `game_design_doc.md`:
      - Three separate places still specify the **8-directional system** (the
        Create section, the Disintegrate section, and the implementation notes,
        which say "snap to the nearest of 8 directions").
      - The resource-cost decision records the pool as *"100 max, 25/block,
        +22/s"*. The first two still hold; the third does not.

      `README.md` was corrected in place: the aim count, a new Block row, the
      parry as a third answer to enemy fire, the regen figure, and the health
      potion paragraph, which still described potions as a planned thing that
      did not exist yet.

      `game_design_doc.md` was **not** edited in place, because it is a record
      of decisions rather than a description of the build, and rewriting it
      would rewrite history. The original text stands and a
      *"Superseded by the build"* section at the end records what has since
      moved and why. That is the pattern to repeat for the next balance change,
      because this will keep happening.

      Still outstanding: neither cannons nor the Phase 2 direction are described
      anywhere in `README.md`, which remains an engineering document aimed at
      someone editing the project. That is the open README rewrite under
      Release, not a drift fix.

Still to do. The first three are the groundwork — clear the boss out of
the way, make the sandbox big enough to actually prototype in, and make it cheap
to retry an experiment there.

- [x] **`check_project` reported `failures=0` through errors that stop the game
      loading.** Found while adding the Phase 2 tests, and it cost real time
      twice in one session.

      **Fixed 2026-10-12, and it was worse than recorded.** The `== null` test
      never worked *anywhere*: `ResourceLoader.load()` returns a non-null
      resource for a GDScript whose parse failed, so the `scripts/` pass was
      blind to parse errors too, not just the unscanned `devtools/` one. It now
      asks `can_instantiate()`, which is false for a script that did not
      compile. Missing dependencies are caught by reading the `[ext_resource]`
      lines out of the .tscn as text — `ResourceLoader.get_dependencies()`
      segfaults the engine on 4.7.2.

      All three holes are covered by deliberately breaking each one and watching
      the check go red. It then caught a real parse error introduced by accident
      an hour later, which is the first time this harness has failed *before* a
      suite hung instead of after.

      Two traps found on the way, both worth keeping: re-loading the script that
      is currently executing with `CACHE_MODE_IGNORE` hangs the VM (and produced
      a segfault plus bogus "Internal script error" opcodes that looked like
      engine corruption), and scenes under `devtools/` cannot be instantiated
      here at all.

      - A **GDScript parse error** in the scene's own script: the scene loads
        with no script, `_ready()` never runs, and the harness idles forever
        instead of failing. From the outside it is indistinguishable from a
        hang, and the suite had in fact run no assertions at all.
      - **Unimported assets**: a newly generated PNG has no `.import` file until
        Godot does an import pass, so every scene referencing it fails to parse.
        The console filled with `[ext_resource] referenced non-existent
        resource` and the check still printed `failures=0`.

      In both cases the errors were on stderr and the verdict on stdout, so the
      verdict was not merely wrong, it was *confidently* wrong. Same shape as
      the three harness defects recorded under Done: the probe did not fail, it
      lied. A check that loads every scene should assert that each one actually
      produced a script instance.

      Two related gotchas worth keeping, both specific to headless runs:
      - **`get_process_delta_time()` returns `0.0` headless**, because there are
        no render frames to measure. Accumulating it as a timeout budget gives a
        loop that never advances — count physics frames instead.
      - **stdout is block-buffered through a pipe** and is lost entirely if the
        process is killed, which is why a hung run appears to produce no output
        at all. `printerr` is unbuffered, so stderr markers are how you find
        where a headless run actually stopped.

- [x] **Breakable walls, with a damage animation** (2026-10-12). Level geometry that can be
      destroyed, showing progressive damage as it goes rather than vanishing on
      the last hit.

      Built as `breakable_rects` on `Level`, the option this entry argued for:
      those cells are skipped when the tilemap is painted and get a body each,
      while still counting as solid for the neighbour mask so the surrounding
      tiles join to them. A test asserts no tile is painted underneath, because
      a leftover tile would be invisible collision inside the hole.

      The damage art is four stages keyed to `health_ratio()`, so the frame is a
      function of health rather than a clock, and the player can read how much
      beam is left to spend.

      The shared base this entry asked for exists: `DestructibleBody`, which
      `cannon.gd` and `breakable_wall.gd` both extend. `created_block.gd` keeps
      its own copy — it is a `RigidBody2D` and has to be thrown before it is
      terrain. The beam never noticed the refactor, because it duck-types on
      `has_method("disintegrate")`.

      Still open from the questions below: enemy fire does **not** break walls
      (a shot still dies on any solid contact), and walls do not fall when the
      floor goes. Both were left as decisions rather than guessed at.

      **The obstacle is that level terrain is not made of nodes.** `level.gd`
      paints `solid_rects` into a single `TileMapLayer` in `_paint_tiles()`,
      picking each tile from a 4-bit neighbour mask. A tilemap cell has no
      health, no script and no node to attach one to, so a breakable wall cannot
      just be "a tile that happens to be destructible" — it has to be a separate
      body, the way `created_block.tscn` and the new `cannon.tscn` are.

      Two ways to place them, and the choice shapes the level format:
      - **Per-level nodes**, instanced by hand like the cannons. Simple, and
        every wall can be tuned individually, but laying out a long wall means
        placing a lot of nodes.
      - **A `breakable_rects` export on `Level`**, alongside `solid_rects`, with
        `_paint_tiles()` skipping those cells and spawning bodies instead. Keeps
        the "a level is a scene with new numbers" property the file is built
        around, and makes a wall one line of data. This is probably the right
        one, but it means the breakable art has to answer the same neighbour
        mask the tileset does, or a broken-open wall will not read as part of
        the geometry it sits in.

      **This would be the third copy of the same pattern.** `created_block.gd`
      and `cannon.gd` both carry an identical `disintegrate(amount)` → flash →
      spawn `fx_burst` → `queue_free()` body, plus the `destructible` group
      membership the beam relies on. A third is the point where it should be
      extracted — a shared base class or a small helper — rather than pasted
      again. Note the beam does not care how it is implemented: it duck-types on
      `has_method("disintegrate")`, so the refactor is free as far as
      `player.gd` is concerned.

      **The animation is the part with no precedent.** Both existing
      destructibles only flash toward the beam's cyan and then die. A breakable
      wall wants *stages* keyed to the health ratio, so the player can read how
      much is left before committing more energy:
      - Closest existing model is `created_form.png` — a 5-frame 16x16 strip
        played by `_form_time` in `created_block.gd` — but that is a one-shot on
        a clock. Damage stages are driven by health instead, which is a
        different thing: the frame has to be able to hold, and to be arrived at
        from either direction if walls ever become repairable.
      - `debris_anim()` in `pixelforge.py` already covers the final burst.
      - Keep the cells 16x16 so a wall lines up with the grid every other solid
        thing in the game snaps to.

      **Open questions, all of which are design rather than plumbing:**
      - *Does enemy fire break them?* `projectile.gd` dies on any solid contact,
        so today a shot would be eaten by the wall without damaging it. Letting
        a cannon chew through its own cover is a strong puzzle idea — "make the
        level solve itself" — and is the sort of thing the brainstorm above is
        reaching for. It is also a balance risk in the combat levels.
      - *Do they block line of sight and line of fire?* `enemy.gd`'s
        `_clear_line()` raycasts against solid geometry, so a breakable wall
        would be cover until it is gone, which is almost certainly wanted. Worth
        an explicit test, because the cover logic has already produced two
        defects of exactly this shape (both recorded under Done).
      - *Can they be rebuilt?* Create makes permanent terrain, so breaking a
        wall and walling the hole back up is already possible with the left
        hand. If so, the wall is a one-way door rather than a reversible one,
        which is fine, but it should be a decision rather than an accident.
      - *Do they fall?* A static wall with its floor disintegrated out from
        under it currently stays hanging. Making them fall is a physics problem
        and belongs with the loose-crate question in the brainstorm above, not
        here.

      Fits the puzzle direction directly: *"carve a firing line"* in the
      brainstorm is this mechanic, and if the beam ever shaves rather than
      destroys, a breakable wall is the surface it shaves.

- [x] **Removed the Archmage from level 5** (2026-10-12). `scenes/levels/level_05.tscn` ends
      in a boss fight: `BossEarthMage` at (872, 176), 280 HP, `is_boss = true`,
      `display_name = "ARCHMAGE OF STONE"`. A boss duel is a combat climax, and
      Phase 2's climax should be a puzzle, so it goes.

      Gone, along with the things this entry predicted it would drag. The
      `test_gameplay` assertion was not deleted but **retargeted**: the boss bar
      is still a working mechanism, so the test now flags an enemy of its own
      instead of borrowing one from a level — which also stops the assertion
      breaking every time level 5 is redesigned. A second test asserts level 5
      has no boss and that its exit is still gated on the remaining mages.

      The HUD boss bar is kept, unused by any level, exactly as argued.

      What it drags with it:
      - `devtools/test_gameplay.gd:122` asserts `boss.is_boss` on that node, so
        the check fails the moment the node is gone — the assertion needs to go
        or move with it.
      - The HUD's named boss bar (`scripts/hud.gd:47`, `scripts/enemy.gd:143`,
        `190`, `467`) becomes dead code with no boss in any level. Leave the
        mechanism in place for now rather than ripping it out; decide once the
        new level 5 exists whether anything still wants it.
      - Level 5 then has no encounter to clear, and it carries
        `door_needs_clear = true` by default, so the exit either needs the
        remaining mages to count as the gate or needs the flag turned off.

- [x] **Rebuilt the sandbox as a real prototyping space** (2026-10-12).
      `scenes/test_level.tscn` is 60x14 tiles — two short floors, three
      ledges, one patrolling ranged enemy and one melee enemy. It was sized for
      "does the beam hit a block", which is not enough room to lay out a physics
      puzzle and watch it play out.

      120x34 tiles, up from 60x14, with `ceiling_headroom` raised from 2 to 12
      so towers have somewhere to go. Laid out as zones left to right, so
      experiments do not interfere: spawn and loose blocks, a gap too wide to
      jump, a breakable wall, a cannon crossfire with cover, an open tower
      shaft with a breakable pillar, stepped platforms, a fight with potions,
      and the exit.

      Wants:
      - A much larger map. Width is the cheap axis (the camera already clamps to
        `bounds`, derived from `solid_rects` in `scripts/level.gd`), but height
        matters more here — dropping and toppling needs vertical space, and
        `ceiling_headroom = 2` is deliberately tight because the ceiling is what
        stops block towers escaping the level. A sandbox wants that loosened.
      - Distinct zones rather than one flat room, so experiments don't interfere:
        somewhere to stack, a slope, a gap to bridge, a pit to drop things into,
        a tall shaft, and a corner left empty for whatever comes next.
      - Props to play with: loose blocks in quantity (`target_cells`), a couple
        of enemies kept as *objects* rather than a fight, and whatever new
        physics pieces Phase 2 introduces — once there is a ramp, a lever or a
        rope, the sandbox is where it lands first.
      - It still has no exit door (that is the open item under "Bugs found in
        testing", and `qa_runner.gd:88` notes it). A prototyping space arguably
        does not need one, but the note should be settled rather than left
        standing.

- [x] **Added a reset button to the sandbox** (2026-10-12). Testing a physics idea means
      running it, watching it fall apart, and running it again — right now that
      means going out to the menu and back in through `GameFlow.open_sandbox()`.

      On-screen `Button`, with R as a convenience on top — the button is the
      interface, because a keyboard-only reset would not survive the touch port.
      Routed through `GameFlow.open_sandbox()` so it takes the same clean path
      as every other entry. `focus_mode` is off: a focused button swallows
      Space, and the first thing anyone does after resetting is jump.

      Sandbox-only by construction — the node lives in `test_level.tscn` and
      nothing else instances it.

      Wants:
      - An on-screen button, not just a key, since Phase 2 is heading to touch
        and a keyboard-only reset would not survive the port.
      - Reload in place: re-enter the sandbox scene fresh, so created blocks are
        gone, target blocks are back, enemies are alive and the player is at the
        spawn. `GameFlow.open_sandbox()` already does a clean load, so the
        button can route through it rather than inventing a second path.
      - Sandbox-only. The levels must not grow a free retry button — death
        already offers Retry, and that is the level's contract.
      - Worth checking against the sandbox's own identity: `SANDBOX_INDEX = -2`
        exists so dying there is reported and retried as the sandbox
        (`scripts/game_flow.gd:17`), and a reset button is a second way into the
        same path.

- [x] **The five levels are a puzzle tutorial, and their tiles live in the
      scene** (2026-10-20). Two requests, and they turn out to be the same one.

      The levels were the Phase 1 combat run — Tutorial, Gunners, Mixed Squad,
      First Mage, Boss — in a game that stopped being about combat in Phase 2.
      Every one of them was a room with enemies in it and a door that stayed
      sealed until they were dead. They are now five puzzles with nothing to
      fight, one idea each, in the order the verbs arrive:

      | # | Name | The idea | The barrier |
      |---|---|---|---|
      | 1 | First Steps | walk, jump, and Create as a platform | the exit shelf is 4 tiles up; a jump reaches 2 |
      | 2 | The Ditch | a thrown block sets where it lands | an 8-tile ditch; a running jump clears 4 |
      | 3 | Unmake | the right hand clears a path | two sealed corridors, one plugged with loose blocks, one with breakable wall — plus a sealed room past the exit |
      | 4 | Down | the floor is a wall you can go through | the exit chamber's only opening is two breakable tiles in its ceiling |
      | 5 | The Long Way | all of it, plus weight | ditch, then a plug, then a balance that will not lift you until the other tray is loaded |

      The hints are `Label` nodes in world space, placed at the obstacle rather
      than at the spawn. **The guard is not taught**, because nothing in these
      five rooms attacks — it has to wait for the first level that does, and
      that is a real hole in the tutorial rather than an oversight.
      *(Closed 2026-10-24: level 5 has a cannon behind its plug, and a hint
      by the plug teaches the guard.)*

      **Tiles are authored in the scene now.** `level.gd` used to paint every
      level from `solid_rects` at `_ready()`, which meant opening a level in the
      editor showed an empty `TileMapLayer` and a line of numbers: the level
      only existed while the game was running, and could not be checked by
      looking at it. The five levels carry their own `tile_map_data`, and
      `_paint_tiles()` now returns early on a layer that already has cells, so
      the two ways of building a room coexist and neither can eat the other.
      `solid_rects` is still right for the sandbox and for the test fixture,
      where the layout changes constantly and nobody needs to look at it.

      The same split applies to the things that are not tiles: breakable walls
      and loose blocks are instanced as children in these levels rather than
      expanded from `breakable_rects` / `target_cells`, for the same reason —
      a level you can read is a level whose contents are in it.

      The maps, as they were drawn. `#` solid, `B` breakable, `o` loose block,
      `P` spawn, `D` exit. These are a record of the design, not a source: the
      scenes are the source, and editing one in the editor is the way to change
      it.

      ```
      level 1 - First Steps   40x14
      #......................................#
      #......................................#
      #......................................#
      #......................................#
      #......................................#
      #......................................#
      #..................................D...#
      #..............................#########
      #......................................#
      #...........####.......................#
      #..P.......####........................#
      ########################################
      ########################################
      ########################################

      level 2 - The Ditch   48x18
      #..............................................#
      #..............................................#
      #..............................................#
      #..............................................#
      #..............................................#
      #..............................................#
      #..............................................#
      #..............................................#
      #..............................................#
      #..............................................#
      #..............................................#
      #..............................................#
      #..P.......................................D...#
      ###################........#####################
      ###################........#####################
      ###################........#####################
      ################################################
      ################################################

      level 3 - Unmake   46x16
      #........#####..........#####..........#######
      #........#####..........#####..........#######
      #........#####..........#####..........#######
      #........#####..........#####..........#######
      #........#####..........#####..........#######
      #........#####..........#####..........#######
      #........#####..........#####..........#######
      #........#####..........#####..........#######
      #........#####..........#####..........#######
      #........#####..........#####..........#######
      #........#####..........#####..........#######
      #..........o..............B.............B....#
      #..P.......o..............B..........D..B....#
      ##############################################
      ##############################################
      ##############################################

      level 4 - Down   40x17
      #......................................#
      #......................................#
      #......................................#
      #......................................#
      #......................................#
      #......................................#
      #......................................#
      #..P...................................#
      ####################BB##################
      ##############...................#######
      ##############..............D..#########
      ##############............##############
      ##############...................#######
      ##############...................#######
      ##############...................#######
      ########################################
      ########################################

      level 5 - The Long Way   60x18
      #.........................#####............................#
      #.........................#####............................#
      #.........................#####............................#
      #.........................#####............................#
      #.........................#####............................#
      #.........................#####............................#
      #.........................#####............................#
      #.........................#####.......................D....#
      #.........................#####..................###########
      #.........................#####............................#
      #.........................#####............................#
      #...........................B..............................#
      #..P........................B.......#............#.........#
      ############.......#########################################
      ############.......#########################################
      ############.......#########################################
      ############################################################
      ############################################################
      ```

      **`ceiling_headroom` is 0 on all five, and that is load-bearing.** The
      default 2 leaves two tiles of air above the highest tile, which is fine in
      a room whose walls are short — and a hole in every room whose walls reach
      the top of the map. A player who stacks a tall enough tower walks over the
      plug instead of unmaking it, and three of these five levels are built
      around a plug. The test below found it; it was not noticed by eye.

      **What the tests assert now**, because the barriers are the levels:

      - no enemies, `door_needs_clear` off, and an exit that is open on frame
        one, for all five;
      - `solid_rects` empty and the tile layer non-empty, for all five — a level
        that went back to run-time painting would stop being checkable in the
        editor, and that is the half of this work that has no other guard;
      - the shelf heights and the ditch width measured against the player's own
        `jump_velocity`, `gravity` and `speed`, rather than against the numbers
        the maps were drawn from;
      - a flood fill of the open space for levels 3, 4 and 5: with the plugs
        counted as solid the exit is in a different pocket of air than the
        spawn, and with them counted as air it is reachable. The difference
        between those two answers *is* the right hand, and a gap anywhere else
        in the wall shows up as the exit being reachable with the plugs still
        standing;
      - level 2's ditch is driven at from every run-up length, because "a jump
        clears four tiles and the ditch is eight" is arithmetic, and arithmetic
        was on the side of every wrong assertion this project has shipped.

      **The dev suites needed a room with enemies in it.** `test_gameplay`,
      `qa_probes`, `qa_shots` and `qa_metrics` all borrowed their enemies from
      whichever level had the right archetype — level 1's melee, level 2's
      gunner, level 5's mages — so an enemy-free tutorial would have quietly
      emptied a bug-regression suite rather than failing it. They now stage in
      **`devtools/combat_room.tscn`**: a flat hall with a pit, a ledge, a gated
      exit and one of each archetype, which is not on the level chain and which
      no level redesign can break.

      One hazard came with it. The roster is full, so a probe that asks "did the
      melee enemy hit the player" gets an answer written by whichever enemy
      happened to be in range — the same shape as the parry probe that tracked
      the wrong cannon's shot (recorded under the sandbox pass below). Both
      suites grew a `_solo()` that frees everything but the enemy under test,
      and every probe that measures one archetype calls it.

      `qa_metrics` was already stale in a way nobody had noticed: its
      time-to-kill list asked level 5 for `BossEarthMage`, which had been
      deleted from the game when the Archmage went. It reads the fixture now.

- [x] **A balance, and the first object in the game with weight**
      (2026-10-20). `scenes/scale.tscn`, placed at the end of level 5. Two trays
      on an arm: load one and the other rises, with the player riding it up to
      the exit shelf.

      It is the first thing here that asks what a created block *weighs* rather
      than where it is. Create has always been a way to make floor; the four
      blocks a full pool buys are spent as counterweight instead, which is the
      "same budget, opposite answers" idea from the brainstorm above arriving
      without the block-scaling machinery it was written for.

      **It is weighed, not simulated, and that is a decision rather than a
      shortcut.** The obvious build is a `RigidBody2D` arm on a `PinJoint2D`,
      and it cannot work: a `CharacterBody2D` has no mass as far as the physics
      server is concerned, so the player could stand in a tray and the arm would
      never feel them. Mass would have to be faked back in with an applied force
      anyway, so the load on each side is counted instead — a block is worth one,
      the player one — and the trays are moved to match. Everything visible is
      still physical: the trays are `AnimatableBody2D` with `sync_to_physics`,
      so they carry whatever is standing in them, player or pile.

      Three things fell out of building it that are worth keeping:

      - **A block that lands in a tray does not freeze.** Freezing into terrain
        is what makes a thrown block useful everywhere else and it is exactly
        wrong here: terrain has no weight, and a frozen block would hang in the
        air the moment the tray moved out from under it. This is a narrow
        version of the loose-crate proposal under "The decision that blocks the
        others" — taken only as far as one machine needed, and not a ruling on
        the general question.
      - **Blocks in flight share one collision layer that nothing else sees**,
        so four of them dropped into a tray occupied the same space: the pile
        was four bodies wearing each other. A block that settles in a tray joins
        the landed-block layer *without* freezing, which is what makes a pile a
        pile — and incidentally lets the player stand on their own load.
      - **Only the bottom layer of a pile touches the tray.** Weighing by
        contact therefore stopped counting at three blocks. The load is read off
        a tall `Area2D` column above each tray instead, with the player counted
        only while `is_on_floor()` — the column has to be tall for the blocks,
        and without that condition a jump over a tray leans on it from the air.

      The arm is a **`Line2D`**, not a sprite. A balance sits at whatever angle
      its load puts it at, and nothing in this project rotates a sprite freely —
      the cannon snaps to right angles because a 24x16 sprite resamples into
      mush. The player's beam is already drawn as a textured line, so it was the
      precedent as well as the easy answer.

      The tray is 48px wide and deep-sided after watching blocks escape it: at
      24px four loose 16px blocks are a tower that topples, and over a shallow
      rim a block that rides up over another rolls straight out. Three side by
      side and one on top is stable, and it is exactly the opening burst.

      Level 5 gained two single-tile steps, one beside each tray, because the
      trays sit two tiles up and a standing jump only just clears the rim. The
      one beside the right pan became two tiles on 2026-10-21 (defect A).

      Tested by driving it: four blocks dropped in stay objects, the tray weighs
      all four, full tilt happens with the player aboard and not before, the
      rising tray carries them, and the exit shelf is in reach from the top of
      the ride. `qa_shots` stages the loaded balance as a picture too, because
      its state is a physical arrangement rather than a number — if the arm, the
      trays and the pile ever disagree about which way it is leaning, that shows
      up there and nowhere else.

      Still open, and deliberately not guessed at: the sandbox has no balance in
      it, so there is nowhere to prototype the next weight puzzle. That is the
      obvious next step if this mechanic is worth keeping.

- [x] **The edge of the world is visible, and level 3 has a secret**
      (2026-10-20). Two requests, one shared idea: a grey sheet over the part of
      the screen that is not the game.

      **Outside the play area is greyed out.** The brick background is a
      `CanvasLayer` that fills the screen whether or not there is any level
      behind it, so the void above a short level looked exactly like the room
      the player was standing in — level 3 is 256px tall against a 270px
      viewport, and that last fourteen pixels of "room" was nothing at all.
      `scripts/out_of_bounds.gd` draws over everything past
      `Level.play_area()`, which is the tiles plus the ceiling headroom: the
      same rect the fence is built from and the camera is clamped to.

      That rect existed in three places and agreed by hand, which is two too
      many — `_build_fence()` and `_limit_camera()` each recomputed
      `bounds.position.y - ceiling_headroom * 16`. There is one `play_area()`
      now and the test asserts all three still come from it.

      **Level 3 has a hidden room.** Two tiles past its exit the corridor ends
      in rock with two cracked tiles in it; behind them is a four-by-two room.
      `scripts/hidden_room.gd` draws a grey sheet over it until the seal breaks,
      then fades it off over half a second.

      **The room is empty.** It held a potion for about an hour, until the
      obvious objection landed: nothing in the five tutorial levels deals
      damage, so the reward was a pickup the player could look at and never
      use. An empty room is an honest secret; a useless one is a promise the
      game does not keep. What goes in it is open, and waits on there being
      something worth finding.

      Four decisions in that, none of them obvious:

      - **The room is real the whole time**, not spawned on reveal. Its air is
        in the map and what changes is only whether the player can see it. That makes the seal testable the same
        way every other plug in these levels is — a flood fill with the wall
        counted solid, which says the room is unreachable, and the same fill
        with it counted air, which says it is.
      - **Greyed, not hidden.** Making the contents invisible would be cheaper,
        but a sheet at 94% alpha ghosts the shapes behind it, so the first
        crack reads as *something is in there* rather than as a pop-in.
      - **Any hole opens it**, rather than the last tile of the seal. A player
        who has broken one tile has already looked through the gap; telling
        them there is nothing there would be a lie they can see through.
      - **It finds its own wall.** Any breakable touching the room's rect is
        its door, so moving either one in the editor cannot break the link.
        Wired by `NodePath` it would have been one rename from silently never
        opening.

      The room is optional and the test says so out loud: the exit is *before*
      it, and clearing the plugs that are actually on the route leaves the
      secret sealed. A secret that is on the critical path is a corridor.

      Level 3's map grew the rock to hold the room: the right-hand massif is
      six tiles wide now rather than five, because at five the room's ceiling
      stopped one tile short of the level wall and the whole thing could be
      dropped into from the shaft above instead of opened.

- [x] **Loose crates** (2026-10-24). `scenes/crate.tscn`, the object half of
      the "terrain or object" decision in the brainstorm above: a block that
      never freezes. It falls, stacks, is pushed, is eaten by the beam, and a
      balance weighs it like a block in its pan - the scale already counted any
      unfrozen destructible body in its load column, so it needed no change.
      Three sit in the sandbox, left of the spawn: a stack of two and one
      beside it.

      - **Pushing is the player's job, not the physics server's.** To the
        server a `CharacterBody2D` is kinematic, so walking into a crate just
        stops. `Player._push_crates()` sets a side-contacted crate's speed to
        `push_speed_mult` (0.6) of walking pace - a speed rather than an impulse
        per frame, so a long push does not wind up into a launch, and standing
        on a crate never drives it. Measured: 56px/s along the floor.
      - **Rotation is locked.** A freely rotating 16px sprite resamples into
        mush, the reason the cannon snaps to right angles and the balance arm
        is a line. A crate slides and falls but does not tip over a corner; a
        stack still topples in the sense that matters - beam the bottom one
        and the rest come down, which the test checks.
      - **`can_sleep` is off.** A sleeping crate on top of a stack is not woken
        when the one under it is unmade, and would hang in the air.
      - **Wood, not stone** (`crate()` in `pixelforge.py`), so it reads as an
        object beside terrain and created blocks at a glance.

      Not decided, and not guessed at: whether Create should ever make one, and
      whether a created block that lands on a crate should stay loose the way
      one in a pan does. Today it freezes, so pushing the crate out from under
      it leaves it hanging - the same rule as every other frozen block.

- [ ] **Name the game.** *Deferred 2026-10-24: "project alpha" stays until
      something ships to a store.* `project.godot` still carries
      `config/name = "project alpha"`, and it is not confined to that one line:
      `export_presets.cfg` repeats it as `application/product_name`, so the
      Windows exe's properties panel says "project alpha" too, and the repo
      itself was `project-alpha-poc` (renamed `project-alpha` on 2026-12-06). A codename was fine for a POC; an Android
      listing needs a real title, and the store name is much harder to change
      after publishing than before.

      This supersedes the **name** sub-want listed under Release below — it
      moves here because the mobile release is what forces the decision.

      What a rename touches: `config/name`, `config/version`,
      `application/product_name` and `application/file_description` in the
      export preset, the Android package name (see the task below — it is
      permanent once published), `README.md`, `COPYRIGHT.md`, and the logo
      wordmark in `logo/`, which spells out the current name.

- [ ] **Add an Android export preset and ship an `.apk`.** *Status 2026-12-06,
      branch `feature/android`:*
      - **Done:**
        - touch controls (left stick; aim pad with MAKE and BEAM; JUMP and GRD),
          with a pause menu and Android Back handling;
        - the licences screen;
        - camera limits from the real viewport, plus a wide-screen audit of all
          50 levels (no fixes needed);
        - the preset, documented in the README because the file is git-ignored:
          `com.hejazi.projectalpha.dev`, 0.2.1 / code 2, landscape, ETC2/ASTC,
          an adaptive icon, no permissions;
        - a signed debug APK, tested on an emulator;
        - all 50 levels shown completable by touch (`qa_levels -- touch`).
      - **Left for the owner:**
        - the release keystore and signing (README, *Release signing*);
        - the final package name;
        - an `.aab` and the Play Console;
        - real art for the touch controls.

      The original notes follow. There is no Android
      preset at all — `export_presets.cfg` holds exactly one, `[preset.0]`
      Windows Desktop. The groundwork is better than it looks:
      `renderer/rendering_method.mobile` is already `gl_compatibility`, so the
      renderer does not need changing, and the project is 2D with no 3D physics
      in play despite `3d/physics_engine="Jolt Physics"` sitting in the file.

      This supersedes the **Android `.apk`** sub-want under Release. That entry
      called it "gated on the touch question, not on the export", which is still
      true and is now Phase 2's central design problem rather than a blocker to
      note — mouse aim snapped to 8 directions plus two hold-to-fire hands has
      no touch scheme yet, and a physics puzzle game may want a different
      control story anyway (drag to place, tap to unmake) rather than a
      transliteration of the keyboard one.

      What the export itself needs:
      - The Android SDK, a debug keystore for testing and a **release keystore**
        for anything distributable. Note `.gitignore` already excludes
        `/export_presets.cfg` and `/android/` precisely because the preset
        stores the keystore path and signing passwords — so the preset will
        exist only on this machine, and losing the release keystore means never
        being able to update the listing.
      - Texture formats: the Windows preset sets `texture_format/s3tc=true` and
        both ETC flags false. Android wants etc2.
      - A package name (`com.<something>.<name>`), which is permanent once
        published — so it waits on the name task above.
      - `aspect="expand"` with a 480x270 viewport is a real design issue, not a
        setting. Phones are ~19.5:9 or 20:9, not 16:9, so "expand" hands the
        player a wider view of the world than the desktop build — on a puzzle
        level that can mean seeing the solution, or a mechanism, that was meant
        to be off-screen. Decide per-level whether that is acceptable or whether
        the stretch mode changes.
      - The engine notice obligation applies here too: an `.apk` statically
        embeds Godot the same way the exe does, and the Release section above
        records that the first v0.1.0 zip was out of compliance for exactly this
        reason. Whatever ships needs the MIT notice reachable from inside the
        app, since there is no sibling `licenses/` folder on a phone.

## Sandbox test pass (2026-10-12)

`devtools/qa_sandbox.tscn` is an adversarial pass over the sandbox specifically.
It exists because `test_gameplay` asks whether the sandbox *contains* each
mechanic, and that is not the question a level gets wrong — the question is
whether each one can be used from where the player is standing. It drives real
input and real physics, and reports BLOCKED separately from FAIL, because a zone
the player cannot get through makes everything downstream unreachable.

It is now 24 pass / 0 fail / 0 blocked. It found four defects on the first run,
three of them mine from the session that built this, and one of them serious.

- [x] **Cannons fired shots that travelled 0px** (2026-10-12). Every cannon in
      the game, since the day they were added. `muzzle_offset = 14.0` put the
      shot's edge exactly tangent to the cannon's own 22x14 collider, and a
      cannon is terrain (layer 1), which this projectile's mask includes — so
      the shot registered its own barrel and burst on frame one.

      **The existing test passed anyway**, which is the part worth remembering.
      It asserted that a projectile *existed*, and one did, for a single frame.
      "A projectile appeared" and "the cannon threatens anything" are different
      claims, and only the first was ever checked. Both suites now measure how
      far a shot actually travels (70px to the player, where it should be).

      The real fix is `Projectile.ignore_body`, a collision exception for
      whatever fired the shot — the same exception `created_block.gd` carries
      for its thrower, and for the same reason. The offset was nudged to 16.0
      for the muzzle flash, but geometry is no longer what keeps a cannon from
      shooting itself. Enemy shots never needed this: their mask excludes the
      enemy layer entirely.

- [x] **The sandbox's gap was impassable, blocking seven of its eight zones**
      (2026-10-12). An 8-tile bottomless hole, against a 4-tile running jump.
      Measured both: the jump lands in the hole, and a block thrown flat across
      it never freezes, because a created block needs a solid impact to land on
      and there was nothing down there to hit. All four test blocks fell to the
      kill plane. Everything past zone 1 was unreachable by normal play.

      The ditch has a floor at y=33 now, so blocks land in it and crossing is a
      build problem. A separate 2-tile bottomless slot at x=76..77 is the
      disposal pit — narrow enough to jump, so it is a tool rather than a wall.

- [x] **A parried shot was destroyed if it touched anything else that frame**
      (2026-10-12). `body_entered` fires once per body, and the mask swap in
      `_reflect()` is deferred, so a shot parried while also in contact with
      terrain was reflected by the first call and burst by the second. Parrying
      with your back to a wall destroyed the shot instead of returning it.
      `Projectile` now latches `_reflected` for the rest of the frame.

- [x] **A target block occupied the same cell as the ledge potion**
      (2026-10-12). `target_cells` had a block at tile (95, 21) and
      `PotionLedge` sat at (1528, 344), which is the same cell. The block landed
      first, so the potion was inside terrain: unreachable, and the block also
      blocked the ledge. Moved apart.

Three probe bugs are worth recording too, because each one made the probe
**pass on nothing**, which is the failure mode this project keeps meeting:

- Forcing `player.aim_dir` does not work. `_update_aim()` rewrites it from the
  mouse every physics frame and headless has no cursor, so the first bridge test
  threw four blocks up-left and counted them landing safely behind the player as
  a successful bridge. Blocks are launched directly now.
- Taking `shots[0]` from the projectile group picked whichever shot happened to
  be first, usually another cannon's and usually already expiring. The tracked
  shot never arrived, the guard never went up, and the health and energy
  assertions passed on a parry that had not happened — the "refunded" energy
  was ordinary regen. The probe now selects the shot at a named cannon's muzzle
  and refuses to evaluate the parry assertions without contact.
- The parry window is 0.18s, so raising the guard 34px from a 150 px/s shot
  tested a plain block, not a parry; and the deferred mask swap means sampling
  one frame after the guard rises reads un-reflected. The threshold is 18px and
  the mask is polled rather than sampled.

Also fixed while here: the probe killed the player to test the kill plane, and
a player death calls `GameFlow.player_died()`, which changes scene and frees the
level underneath the probe, taking every later assertion with it. It drops a
block into the disposal slot instead.

## Release

The repo lives at `github.com/Abdulrahman-Hejazi/project-alpha` (moved from
GitLab on 2026-12-05), **public and
source-available** — `COPYRIGHT.md` reserves all rights, issues are open, and
forking and merge requests are disabled. `v0.1.0` has a Windows build attached,
downloadable without an account. What is left here is presentation, not plumbing.

- [ ] **Write the front-page README for a public repo, with downloadable builds.**
      The current `README.md` is an engineering document — it explains how the
      systems work and is aimed at someone editing the project. It now opens with
      a Download section and Windows build instructions, which covers the
      mechanics of getting a build, but not the pitch: what the game *is*, a look
      at it, and why a stranger would try it.

      Wants:
      - Controls, and the five-level structure in a sentence each.
      - A short pitch and a screenshot or GIF above the fold. "One hand creates,
        one hand unmakes" is the hook — `devtools/qa_shots.tscn` already stages
        and renders in-game moments, so the GIF frames can come from there.
      - **An Android `.apk`** and **the name** both moved to Phase 2 above, which
        is where the mobile port and the real title now live. They still belong
        on the README's critical path — a front page cannot pitch a game it
        cannot name, and the download section needs the second platform — but
        the work and the open questions are recorded there, not here.
      - **Redraw the icon by hand.** `logo/icon.png` is palette-exact but it is
        *not* contract-compliant pixel art: it was derived from a generated
        JPEG by area-averaging and snapping to the 40-colour palette, so the
        underlying pixel grid is irregular and the 1px outline is not uniform.
        It reads well at 256, 48 and 32; **at 16x16 it is a muddy blob**, which
        is the size Windows uses in the taskbar and alt-tab. The fix is a hand
        drawing of the 16x16 (and ideally 32x32) layer specifically — small
        icon sizes are normally authored separately, not downscaled.
      - Decide whether the placeholder art ships. Everything in `assets/` is
        procedurally generated and labelled a placeholder; a public release is
        exactly where that reads as finished work rather than scaffolding.

- [x] **The game has an icon and a logo** (2026-10-08). `logo/` holds both,
      plus the generated sources they came from. The executable carries the icon
      and its product metadata as of `v0.1.1`.

      The exe side needed `rcedit`, which Godot shells out to on Windows and does
      not ship. It was never installed, so `application/modify_resources` had
      been silently doing nothing: v0.1.0 went out with the Godot robot icon and
      no product name, and the export reported success either way. That silence
      is the thing to remember — a missing `rcedit` is not an export error.

      `icon.ico` carries 256/128/64/48/32/16 layers. `logo/` sits outside
      `assets/` deliberately, since `pixelforge.py` overwrites everything under
      `assets/**.png` and these are not generated by it.

- [x] **Licence settled: source-available, all rights reserved** (2026-10-08).
      `COPYRIGHT.md` grants reading, local building and playing, and explicitly
      withholds redistribution, derivative works, reuse in other projects and
      ML training. Going public without it would have meant the same thing by
      default — silence is "all rights reserved" — but silence reads as an
      oversight rather than a decision, and leaves every would-be reader
      guessing. Forking and merge requests are disabled on the project to match;
      issues stay open, because bug reports are wanted.

- [x] **Godot's attribution notice ships with the build** (2026-10-08). An
      exported executable statically embeds the engine, which is MIT and
      requires its copyright notice to travel with any distribution — so the
      first v0.1.0 zip, which held the bare exe, was out of compliance the
      moment the project went public. The asset now carries
      `licenses/Godot-LICENSE.txt` and `licenses/Godot-THIRD-PARTY-NOTICES.txt`
      (the engine's own 2,379-line component manifest, which covers Jolt and
      the rest of `thirdparty/`), plus a player-facing `README.txt`. The zip is
      still 37.9 MB — the notices are text against a 105 MB binary.

      `COPYRIGHT.md` says so explicitly, because the two sets of terms point in
      opposite directions and the reader needs to know which governs what: the
      engine is MIT and reusable, this project is not.

## Art

- [ ] **Replace the placeholder sprites with real pixel art.**
      Everything in `assets/` is procedurally generated by
      `assets/tools/pixelforge.py` and is explicitly a placeholder — good enough to
      build and test the combat loop against, not good enough to ship.

      Priority order (worst-served by procedural generation first):
      1. Player body sheets — idle / run / jump / hurt / cast
      2. Boss (level 5) — the encounter is now designed: an earth mage who lobs
         boulders over cover. The rig is still a recoloured elemental mage and
         reads no differently from the ordinary ones, which is the main thing
         wrong with level 5 on screen
      3. Elemental mage — currently four palette swaps of one rig; each element
         should read differently in silhouette, not just in hue. They now behave
         differently (see `Enemy.PATTERNS`), so the art is the last thing making
         them interchangeable
      4. Human melee + gunner
      5. Everything else (tiles, blocks, beam, FX, UI) — these hold up longest,
         since they're rule-governed rather than expressive

      Constraints any replacement must honour, so art can be swapped in without
      touching code (full spec in `assets/ASSETS.md`):
      - 24×24 character canvas, facing right, shoulder anchor at (16, 11)
      - 16×16 tile grid
      - the 40-colour palette in `assets/palette.png`
      - gold = Create, cyan = Disintegrate — the colour language carries meaning
      - horizontal strips, same frame counts, hard 1px outline, no anti-aliasing
      - aim arms stay a separate 8-frame overlay (E, NE, N, NW, W, SW, S, SE)

      Note: move any hand-edited file out of the generated tree first — re-running
      `pixelforge.py` overwrites `assets/**.png`.

- [ ] **The UI font is generated too.** `pixelforge.py` emits a 5×7 bitmap face
      (`assets/ui/pixel_font.fnt` + `.png`), which is a real pixel font rather
      than a resampled vector one, but it is still a programmer's font: printable
      ASCII only, one weight, no kerning pairs. Worth replacing alongside the
      sprites. Sizes must stay multiples of 8 — the import is integer-scale only.

## Mechanics

- [x] **Health potions** (2026-10-11). Built — see the Phase 2 entry above
      for what shipped. The reasoning that justified them is kept here:

      Health now carries between levels (it belongs to the
      run, not the level), so there is no longer a free top-up at every door.
      That is deliberate, but it only works if there is *some* way back up:
      without one, a run that reaches level 4 on 20 HP is effectively over, and
      the player's only move is to die on purpose so Retry hands them a full bar
      — which is a worse game than the one the carry is trying to create.

      Open questions, none of them answered yet:
      - **Where they come from.** Placed in levels as pickups, dropped by
        enemies, or both. Placed is the more controllable, and fits levels that
        are already hand-built from exported rects.
      - **How much they give.** A flat amount, a fraction of max, or a full heal.
        A flat amount is the one that keeps the carry meaningful.
      - **Whether they are carried.** An inventory of potions used on demand is a
        different (and bigger) game than a pickup you heal by touching. Touch-to-
        heal is the POC-sized version.
      - **How they read on screen.** Needs art and a HUD affordance, and the
        colour language is already spoken for — gold is Create, cyan is
        Disintegrate, so a potion wants its own hue.
      - **What they do to the balance pass**, which has never been run. See the
        stat-pass item below: the whole cast was fitted around a 100 HP player
        who arrived at every level full.

      Likely shape: a small `Area2D` pickup in the `scenes/` tree with a
      `heal_amount` export, placed per level the way `target_cells` already
      places practice blocks, calling a new `Player.heal()` that clamps to
      `max_health` and emits `health_changed`.

## Balance

- [ ] **The stat pass is a first pass, not a balanced one.** Numbers now exist and
      are internally consistent (player 100 HP, beam 70 DPS over 190px; a gunner
      dies in ~0.6s of sustained beam, a mage ~1.0s, the boss ~4s). Per-enemy
      numbers live on the level scenes, firing patterns in `Enemy.PATTERNS`, and
      the player's in `scripts/player.gd` exports — there is no single balance
      table, which is itself worth fixing if this survives a playtest. None of it
      has been through one. The specific things most likely wrong:
      - `beam_dps = 70.0` was a guess and is still the number everything else was
        fitted around, so it is load-bearing for the whole cast.
      - Transmute energy (100 pool / 25 per block / 22 per second) gives a burst
        of four and then roughly one block per 1.1s. Whether that is generous or
        stingy is exactly what playtesting should answer.
      - Level 5 puts five enemies in one room. It has never been beaten by a human.

## Bugs found in testing

From QA passes on `35e8f32` (2026-09-08), `4c2b6b4` (2026-10-08) and the
tutorial pass on 2026-10-20. The older entries have a live reproduction in
`devtools/qa_probes.tscn`, which prints REPRO while the defect is present and
CLEAR once it is gone; the new ones are in `devtools/qa_tutorial.tscn`, which
reports PASS / FAIL / BLOCKED the way the sandbox pass does.

Everything from the first two passes is **fixed**, written up in Done below, and
`qa_probes.tscn` runs clean: no REPRO anywhere. One entry was withdrawn rather
than fixed — the "block pins you in your own cell" defect never existed, and the
probe reporting it was measuring a wall.

### Tutorial pass (2026-10-20): four defects fixed, one withdrawn

`devtools/qa_tutorial.tscn` is an adversarial pass over the five levels, in the
spirit of the sandbox one: it drives real input and real physics and asks the
questions a player asks by accident — what happens if I stand under the thing
that moves, break only half of it, run out of energy at the bottom of a hole, or
wall myself in. It reported **17 pass / 7 fail / 0 blocked** at first, the seven
failures being the five defects below. With A and B fixed and a check added
for each fix, then C and D fixed and their probe rewritten, it reported
**28 pass / 3 fail / 0 blocked**, all three for E. E turned out to be a staging
error in the probe; with that re-staged (2026-10-24) the suite is
**35 pass / 0 fail / 0 blocked**.

Read the section under it before trusting any of this: the suite's own first run
reported eleven failures, and nine of them were the harness.

- [x] **A. Level 5's balance cannot be boarded once it is loaded.** The level
      says "four in the tray lifts you". Four in the tray puts the pan the
      player is supposed to ride at y=147, and the step beside it tops out at
      y=192 — a standing jump from there peaks at y=153, so the pan is six
      pixels out of reach. Measured across the whole range:

      | blocks in the tray | tilt | pan deck | climb from the step | |
      |---|---|---|---|---|
      | 0 | 0.00 | 179 | 13px | boardable |
      | 1 | 0.33 | 168 | 24px | boardable |
      | 2 | 0.67 | 158 | 34px | boardable |
      | 3 | 1.00 | 147 | 45px | **out of reach** |
      | 4 | 1.00 | 147 | 45px | **out of reach** |

      The order is forced — loading raises the pan, and the player has to be
      standing in it for that to be worth anything — so the designed solution is
      the one configuration that cannot be entered. The throw range makes the
      alternative impossible too: at 45° a block carries `v²/g` = 285²/1080 ≈
      75px, and the trays are 128px apart, so a player standing in the right pan
      cannot load the left one from there.

      What is left is an accident: load exactly two, board at 34px, ride to 158,
      and jump for the shelf with about a pixel to spare. That is not a puzzle,
      it is a tolerance.

      The fix is probably the step rather than the balance — two tiles instead of
      one puts its top at y=176, which reaches the loaded pan with 29px to spare
      and still leaves the shelf 48px away, so the balance is still the only way
      up. Not done here: it is a level change and this was a test pass.

      **Fixed 2026-10-21, as proposed:** the step beside the right pan is two
      tiles (cell 49,11 added). A jump from it peaks at y=137, which boards the
      fully raised pan at 147 and falls 9px short of the shelf at 128, so the
      balance is still the only way up. `test_gameplay` asserts both sides of
      that, and the `qa_tutorial` probe now reads the step's height off the map
      instead of a constant. Every load from 0 to 4 is boardable.

- [x] **B. Standing under a descending tray pushes the player into the floor,
      and leaves them there.** Stand on the floor under the left tray, load it,
      and the tray comes down on you: the player ends at y=228 with the floor
      surface at y=208 — twenty pixels inside the tilemap — `is_on_floor()`
      true, health untouched, and holding a direction for a second and a half
      moves them exactly 0px. They are stuck for good.

      Levels have no restart (that is deliberate — the death screen is the
      level's contract), so the only way out is Esc to the menu and replay the
      level. A tutorial level that can trap a player who stood in the wrong
      place is worse than one that kills them.

      The cause is the shape of the thing: the trays are `AnimatableBody2D` with
      `sync_to_physics`, which is what makes them carry a player *up*, and the
      same mechanism drives a player *down* into static geometry with no
      resolution available. Options, none of them taken yet: refuse to descend
      while something is under the tray, push the player sideways out instead,
      or kill them (the kill plane already exists and a crush death is at least
      legible).

      **Fixed 2026-10-21 with the first option, a safety stop:** before a pan
      sinks, `BalanceScale._blocked_below()` sweeps the space under its floor for
      a player or a block, and if anything is there the whole arm holds where it
      is. It carries on once the space is clear. In the probe the tray stops at
      y=179 over the player, they walk out, and it finishes coming down to 208.
      Not covered: a *rising* pan carrying the player into a ceiling. Level 5
      has nothing above either pan, so it cannot happen there, but a balance
      placed under a ledge would need the same check upwards.

- [x] **C. A block thrown at a tray bounces out of it.** Four blocks thrown flat
      at the left tray from the step beside it — at the player's own
      `throw_speed`, which is how they arrive in play — all four touched the
      tray and all four came to rest *outside* it, 30 to 80px back along the
      floor. The tray's reading afterwards: zero.

      Dropping them in from directly above works, which is what every passing
      test in `test_gameplay` does, and that is the hole this found: the tray
      can only be loaded from one direction, and the hint over it does not say
      so. The rim is 10px and a 16px block arriving at rim height rides up and
      over it.

      **Resolved 2026-10-21, mostly as a probe defect, with a real bug under
      it.** A flat throw at deck height is a throw into the outside of the rim:
      the rim is a wall and stops it, which is what a rim is for. The probe was
      rewritten to throw through the player's own Create, at each of the nine
      aim steps from flat to straight up, from the step and from the floor.
      Blocks land in the tray at aim steps 4, 6 and 7 from the step (45°, 67.5°,
      78.75°) and 5 and 6 from the floor. Four in a row from the step all stay
      in at steps 6 and 7, which is full tilt; 45° only gets its first block in
      by clipping the rim, and the rest sail over. So the tray is loaded by
      lobbing, and the hint stands without changing it.

      The real bug was that every miss was still litter, which was D, and that
      the scale weighed whatever sat in its load column, frozen or not. A miss
      that set against the outside of the rim was terrain the scale counted.
      `load_on()` now weighs only blocks that are not frozen.

- [x] **D. A block that has touched a tray never becomes terrain again.** The
      rule that makes the balance work — a block in a pan stays an object rather
      than freezing — is written as "once in a pan, never terrain", so a block
      that bounces off a rim and lands on the floor stays a loose dynamic body
      for the rest of the level. It cannot be stood on reliably and cannot be
      built with, so a missed throw does not just waste 25 energy, it leaves
      litter.

      Fix is probably "stop being in-pan when no pan is under you any more",
      which means the state has to be re-checked rather than latched. Recorded
      rather than guessed at, because the latch is also what stops a block
      flickering between object and terrain while a tray tips.

      **Fixed 2026-10-21 as proposed.** `created_block._check_still_in_pan()`
      re-checks every frame: in-pan means inside some pan's `Load` column, the
      same test the scale weighs by. Out of every column for six frames, the
      block lands, at once if it is resting on something, otherwise on its next
      contact. The six frames are the anti-flicker the latch used to provide. A
      block deep in a tipping tray never leaves its column, since the column
      moves with the tray.

      Fixing it surfaced a second problem: snapping moves a landing block up to
      8px, and a block that came to rest just outside the rim was snapped
      *into* it, frozen as terrain under the tray's floor. With B's safety stop
      that holds the tray up for good. `_land()` now takes the nearest
      neighbouring cell when the snapped one overlaps a pan (`_clear_of_pans()`).

      One consequence to know about: B's stop counts frozen blocks too, so a
      block thrown *under* the tray (easy from the floor beside it) holds the
      tray up until it is beamed away. That is deliberate. It is what a real
      tray resting on a block does, and the alternative is a pan sliding
      through terrain.

      Probed by `_probe_block_knocked_out_of_the_tray` and by the throw sweep
      above, which asserts no throw ends loose outside the tray.

- [x] **E. The beam can eat the block at your back instead of the one you aimed
      at.** *Withdrawn 2026-10-24: it was the probe, not the beam - see the
      note at the end of this entry.* Stand in a one-tile gap with a destructible on each side, press
      against the right-hand one, aim right: the block *behind* the player
      disintegrates.

      It is `CONTACT_REACH` doing its job — the cast starts 16px behind the hand
      so that a body standing inside the player can be hit, and `player.gd`
      deliberately does not skip things behind you *if they are destructible*
      (it only skips world geometry). With the player pressed against one wall,
      the cast's 4px-radius shape starts inside the other one, and "nearest to
      the origin" then picks the wrong block.

      The margin is about two pixels: the same test with the player centred in
      the gap eats the block in front, as intended. That inconsistency is the
      defect — which block the beam takes depends on sub-tile position, and the
      player has no way to read that.

      No shipped level has this geometry today (level 3's plugs are single
      columns with open corridor behind), so it costs nothing right now. It will
      cost something the first time a player walls themselves in and beams their
      way out, which is a thing the sandbox explicitly encourages.

      **Withdrawn 2026-10-24, because the gap was never empty.** The probe
      boxed the player into cell 11 of level 3, which is where the level's own
      loose-block plug stands. The plug shoved them west, *into* the probe's
      west block (x=171.8, well inside cell 10), and the beam ate the block they
      were standing inside - `CONTACT_REACH` doing exactly what it is for, the
      same misreading this suite made once already (see the section below). The
      "boxed in" check passed it because 12px off centre was under its 14px
      tolerance.

      Re-staged in an empty gap (cell 6) and run pressed against each wall, the
      **unchanged** beam takes the block in front both times, including with
      the player's back against the west block and the start of the cast lying
      wholly inside it. A fix to `player.gd` was written and then reverted: it
      changed nothing that can happen. What stays is the probe, which now
      asserts the player is really in the gap (at most 3px off centre, on the
      pressed side) before believing anything the beam does.

### Found in play (2026-10-24)

- [x] **Create reached through walls.** Standing against a wall and creating
      into it made the block on the other side. `_do_create()` spawned the
      block 20px ahead of the feet - hand reach plus a 10px lead - with nothing
      checking what lay between, so against a wall the block was born inside
      it and the physics server pushed it out whichever side was nearer. A
      one-tile wall of created blocks: three aims out of four froze the new
      block *in the wall's own cell*. The level's outer wall: the block ended at
      x=-136, outside the level.

      **Fixed 2026-10-24.** `Player._create_point()` casts a ray from the
      player's body to the spawn point, on the block's own mask. An open throw
      is unchanged. If the ray hits, the block is made against that face on
      the player's side - where a throw that hit the wall at once would land.

      The first version stopped there, and point-blank that spot is the
      player's own cell: the block landed in it and shoved the player *into
      the wall* (x=114.4 against a face at 112). So the block now slides along
      the face the way the aim was going, a whole snapped cell at a time, until
      it clears the player's body. Aiming up at a wall you are touching makes a
      block in the cell above your head. Aimed square into it, or down into the
      corner it makes with the floor, there is nowhere to go and **the cast is
      refused, with no energy spent**. By the same rule, creating straight
      down while standing on the floor should be refused too; that case is
      not tested yet.

      `test_gameplay` presses the player against a one-tile wall at four aims
      and against the level wall, and asserts: every block made ends on the
      player's side, does not overlap the player, and leaves the wall where it
      was; the player is not pushed into the wall; and energy is spent exactly
      when a block is made.

### What the suite got wrong first, which was more than it got right

Recorded because it is the fourth time in this project that a harness has been
the thing at fault, and the shape is always the same.

The first run reported **eleven failures**. Nine of them were one bug, and it was
mine: the level-1 probe runs the player right along the exit shelf, which walks
them into the door, which calls `GameFlow.next_level()` for real. The level that
loads is parented to `/root` rather than to the harness, so it survived every
`_close()` — and a second level standing in the same coordinates as the one
under test is *solid*. Level 1's floor, three tiles above everything, produced:
a one-tile hole that could not be fallen through, a ditch that could not be
climbed out of, a chamber floor that could not be stood on, a tray that appeared
to crush the player, and four blocks that froze in mid-air short of the tray.

All five of those were "the game is broken" verdicts about a game that was fine.
`qa_probes.gd` had already hit this exact trap and had `_discard_navigation()`
to deal with it; this suite now has the same.

The other two were ordinary staging errors, and both are instructive:

- The level-3 probe placed its blocks *around* a standing player, which shoves
  them sideways into one of the blocks (TODO's own standing trade-off), and then
  blamed the beam for eating the block the player was embedded in — which is
  precisely what `CONTACT_REACH` is for. Staged the other way round (blocks
  first, player second) the defect that is left is E above, which is real but
  much narrower than the original claim.
- The boarding probe checked `|player.x - pan.x| < 28` and `y < 208` for
  "aboard", and a player standing on the floor beside the pan satisfies both. It
  reported PASS for boarding a pan the player had never got onto, then FAIL for
  the ride that never happened. It measures the climb against the jump arc now,
  and reports a table rather than a verdict.

The lesson is the one already in this file, and it keeps being true: **assert the
consequence, and make the staging prove itself.** A probe that passes is not
evidence until you have seen it fail for the right reason.

## Observations from testing

Not defects — behaviour that works as coded and wants a decision.

- [x] **Created blocks can seal your own exit.** With the door open, two blocks
      dropped into the doorway stop the player 13px short of it. Not a soft-lock
      — Disintegrate costs no energy, so the player can always beam their own
      wall back down — but a player who does not realise what they have done is
      looking at an open exit they cannot walk into.

      **Ruled 2026-10-24: kept, and the door says so.** Sealing yourself in and
      cutting your way out is a puzzle in the brainstorm, so the rule stays.
      What changed is that it reads: a player standing within four tiles of an
      open door, on its floor, with one of *their own* blocks on the line to
      it for 0.6s, sees "your block is in the way" over the door
      (`Door._own_block_in_the_way()`). Someone else's block - a level's loose
      plug - does not trigger it, and it clears the moment the line is open.
      The hint label grew to 80x22 to fit two lines, bottom-aligned so the
      one-line "sealed" did not move.
- [x] **The player and enemies do not collide.** The player's mask is 9 (terrain
      and landed blocks); enemies are layer 4. They walk through each other.
      This is what made the beam's contact dead zone reachable, and it is also
      why a melee enemy can end up standing inside you. Worth deciding whether
      that is intended — it currently reads as a bug in motion even though
      nothing is broken.

      **Ruled 2026-10-24: they collide.** Player mask 13, enemy mask 11, which
      is what Phase 2's "enemies as moving hazards" wants - a patrol is
      something to get past now. Melee still lands from contact (`attack_range`
      22px against 10px between two touching bodies), and the beam still hits
      an enemy in contact, which is the case `CONTACT_REACH` exists for and
      which no probe covered until this one. One side effect worth knowing: the
      player can now stand on an enemy's head.
- [x] **Enemies keep attacking a corpse** (2026-10-12, fixed).
      `enemy.gd` now drops the player reference when
      `player.is_dead()`, so the room stops lunging at a body for the frame or
      two before the death screen lands. Cosmetic as recorded, but it read as
      the game not having noticed.

      Originally recorded as: `Enemy._physics_process()` chases and
      attacks whatever is in the `player` group without checking whether it is
      dead; `take_damage()` guards the damage, so this is cosmetic only, and it
      lasts the frame or two before the death screen swaps in.

- [x] **A block landed in your own cell shoves you sideways out of it.** Throwing
      a block straight down at your feet snaps it onto the cell you occupy, and
      physics ejects you about 17px clear the moment it freezes. You keep full
      control — you are displaced, not held — and Disintegrate costs no energy
      (`player.gd` spends only on Create, `_spend`), so the block is removable
      too. Recorded because the shove is a visible teleport rather than a push,
      which is a polish question for a playtest, not a correctness one.

      **Ruled 2026-10-24: the block is caught on top of you.** A block thrown
      up still falls back through the player, since blocks in flight do not
      collide with characters. `CreatedBlock._clear_of_player()` moves a
      landing that would overlap the player to the first clear cell above them
      (up to three, as the player is 20px tall). With a low ceiling and no
      clear cell, it lands where it is and the shove is the fallback. Measured
      before: a 13px shove, the block in the player's cell. After: no movement,
      the block above their head. (Creating straight down at your feet should
      now be refused outright by the Create-through-walls fix - untested.)

- [x] **Every room is completely passive until you walk into it.** Partly
      answered by cannons (Phase 2 above), which fire on a clock whether or not
      anyone is watching — but they exist only in the sandbox so far, so every
      shipped level still reads as described.

      **Ruled 2026-10-24: level 5 gets a cannon; levels 1-4 stay peaceful.**
      The first four teach verbs and should be safe to fail in. Level 5's
      cannon sits on the corridor floor at tile 34, just past the plug, firing
      west on a 2.2s clock. While the plug stands it shoots into its back -
      enemy fire does not break walls - so breaking the plug opens a firing
      line onto the player at body height. Two answers: guard it (the hint by
      the plug says how, which closes "the guard is not taught"), or unmake the
      cannon, which is inside beam range from the hole. 10 damage a hit
      against 100 HP, so it is a lesson rather than a wall. The original
      observation follows. Standing at the
      entrance of all five levels: 90 seconds, zero damage, full health. Enemies
      never advance beyond their patrol, so there is no time pressure anywhere and
      a fight can always be disengaged and reset by backing out of `detect_range`.
- [x] **No completion screen** (2026-10-12, fixed).
      `scenes/victory_screen.tscn`, built in the same
      shape as the death screen: a verdict, a line of context, and the two
      things worth doing next. It also fixes a quieter problem — finishing the
      run used to be indistinguishable from pressing Esc, because both landed on
      the main menu.

      Originally recorded as: Finishing level 5 returns to the main menu, so a
      full clear simply stops.
- [x] **`hide_health_when_full` is off by default** (2026-10-12, now on).
      Flipped. A bar that only appears once the enemy
      is hurt is the one worth looking at; five full red bars at once read as a
      wall of threat rather than as information.

      Originally recorded as: , so every enemy carries a full
      red bar at all times. That default was chosen when levels held two enemies;
      level 5 now holds five, and level 2 shows three full bars at once.
- [x] **The sandbox has no exit door** (2026-10-12, it has one now).
      `door_needs_clear = false` is no longer dead
      configuration: the door exists and is deliberately open, because the
      sandbox exit is a way out rather than an encounter gate. `next_level()`
      now handles `SANDBOX_INDEX` explicitly and returns to the menu — the
      index arithmetic reached the menu anyway, but by accident.

      Originally recorded as: , which makes `door_needs_clear = false` on
      it dead configuration.
- [x] **A corrupt progress file left `unlocked` at whatever it already was** (2026-10-12, fixed).
      It resets to 0 now. A save we cannot read is no
      save, and the value it used to keep was just the autoload's start value.

      Originally recorded as: rather than resetting. Harmless, but it is an accident rather than a policy.

## Verified working

Recorded so a future change that breaks one of these is recognisable as a
regression. All of it is covered by `devtools/test_gameplay.tscn` and
`devtools/qa_runner.tscn`.

Full chain end-to-end, walking into real doors: all five levels load, seal,
unlock on clear and advance; level 5 returns to the menu; the run unlocks every
level and the progress file survives it. Retry restores health, energy and the
whole encounter. Esc leaves a level. Over-large and corrupt saves are both
handled, and out-of-range level indices are rejected. Sixty forced Creates stayed
inside the 24-block ceiling. The world fence held against 400 frames of trying to
stack out of the level. Level 3's pit is jumpable. Every level spawns the player
on solid ground. The beam does not cut through a shelf to the enemy on top of it.

Added 2026-10-11 with the Phase 2 mechanics. The guard: an unguarded hit lands
in full, a late guard softens it without erasing it, the parry window closes
while the button is still held, a fresh guard is inside it, a parry costs no
health and pays energy back, and Create is refused while the guard is up. The
parry handoff: a parried shot survives instead of bursting, is re-masked onto
enemies and off the player, leaves along the parrying player's live aim, and
hits harder than it did incoming. Cannons fire with the player out of the room
and answer the beam. Potions cap healing at max, report what they actually
restored, and decline to be consumed by a full-health player.

## Design decisions still open (from `game_design_doc.md`)

- [ ] **No unlockable ability beyond the base two hands.** *Still undecided as of
      2026-10-24 - candidates on the table were block sizes (the brainstorm's
      lead idea), letting Create make crates, or dropping the requirement as a
      combat-POC hook.* The doc asks the POC to
      prove "at least one unlockable ability" to validate the progression hook.
      Create and Disintegrate are both there from the first frame; there is no
      levelling, no unlock, and nothing for `GameFlow` to persist beyond which
      level you reached. This is the largest remaining gap against the doc.
- [ ] Enemy cover is opportunistic, not planned. A hurt ranged enemy backs out of
      the firing line while reloading and takes whatever the terrain gives it; it
      does not path to a chosen piece of cover, and it will happily back into a
      dead end. Real cover selection needs the enemy to reason about geometry,
      which is a bigger job than the POC needed.
- [x] Melee enemies still have exactly one move: walk into contact range and deal
      damage on a cooldown. The ranged side of the cast got patterns; the melee
      side did not. **Ruled 2026-10-24: deliberate.** Melee is designed to have
      one move; more can be added if a level ever needs them.
- [ ] No audio at all.

## Done

- [x] **The exit could unlock with enemies still alive** (2026-10-08).
      `Enemy.disintegrate()` had no guard once `_health` was already at or below
      zero, and `_fall_out()` emitted `killed` unconditionally; `queue_free()` is
      deferred, so a dead enemy was still in the tree and still processing for
      the rest of the frame — long enough to die twice. `Level._on_enemy_down()`
      counts emissions rather than bodies, so one death took two off
      `_live_enemies`, and at zero the door opened on an occupied room.

      `Enemy` now carries the `_dead` latch `Player` already had, set by
      whichever route gets there first, so `killed` fires exactly once. The probe
      kills an enemy with the beam on the same frame it crosses the kill plane —
      the ordinary case being an enemy beamed off a created block as it drops
      into level 3's pit — and the door hint now matches the body count.

- [x] **Dying in the same frame you reached the exit lost the run** (2026-10-08).
      `_go()` queued `change_scene_to_file` with no latch, and the door never
      asked whether the body entering it was dead. Whichever request was queued
      second won, and the loser still rewrote `current`, `died_on` and the save
      file on its way past: death-first dumped you into **level 1** with no death
      screen, door-first named a level you had never played and sent Retry
      forward into it.

      Three changes, because the race has two halves and a tie to break.
      `Door._on_body_entered()` ignores a body whose new `Player.is_dead()` says
      the run is over, so death-first ends at the death screen on the right
      level. `GameFlow._go()` latches `_leaving` until the swap lands, so a
      second navigation cannot overwrite the first one's bookkeeping. And
      `player_died()` returns early while that latch is up — the only way to be
      mid-transition *and* dying is to have reached the exit this frame, and
      crossing it counts as finishing the level, so door-first now simply
      completes it.

- [x] **The block cap deleted the ground under the player** (2026-10-08).
      `_do_create()` evicted the oldest block once `max_created_blocks` was
      exceeded without checking whether the player was standing on it. Over level
      3's pit that was fatal: perched on their own block, twenty-four creates
      later the first was freed beneath them and they fell to `kill_y`.

      The cap is reachable in ordinary play, which is the part `README.md` had
      wrong when it called it "well above what the pool allows" — the pool is a
      *rate* limit, not a total, so twenty-four blocks is about twenty-three
      seconds of bridge-building. `_evict_over_cap()` now takes the oldest block
      the player is **not** standing on, and if every remaining block is underfoot
      (a 24-block tower one tile wide) it goes one over the cap rather than
      dropping them. A ceiling on how many bodies exist, not a trapdoor.

- [x] **Health carries between levels** (2026-10-08). It belongs to the run, not
      the level, so an exit no longer heals you: `GameFlow.carried_health` is
      read off the player still standing in the doorway by `next_level()`, and
      consumed once by the next `Player` to enter the tree. Every fresh start —
      new run, retry after dying, sandbox, level picked from the menu — clears it
      and begins full, so `start_level()` only keeps it when `next_level()` asks.

      Energy is deliberately not carried: it refills in a few seconds, so holding
      it over would only mean standing still at the start of a level.

      `qa_runner` takes a wound on every level of the chain and asserts the total
      survives each door (100 → 93 → 86 → 79), and that a retry still restores
      full health. Recovery between fights is now a gap in the design rather than
      a freebie at the door — see health potions under Mechanics.

- [x] **The beam no longer shoots incoming fire out of the air** (2026-10-08).
      Deleting an attack was strictly better than avoiding it, so every ranged
      fight collapsed into holding the right mouse button at the shooter and
      Create — the hand the levels are built to teach — had nothing to do.
      `BeamCast.collision_mask` drops the projectile layer (109 → 45) and
      `Projectile` leaves the `destructible` group, so a shot is blocked with
      terrain or dodged, never erased. `Projectile.disintegrate()` is gone with
      it. Nothing else used that layer bit: the only `Area2D` the beam could
      reach was the projectile (the door is layer 16, outside the mask), so the
      change is confined to shots.

- [x] **The beam reaches an enemy standing in contact with the player**
      (2026-10-08). The cast started at the hand, 10px in front, and swept
      forward; an enemy body spans only ±5px around its own origin, so one
      standing in the player's own cell sat entirely *behind* the start and was
      never swept. The player's mask excludes the enemy layer, so the two walk
      through each other and this was easy to hit — the beam died at the moment
      a melee enemy was most dangerous.

      The cast now starts `CONTACT_REACH` (16px) behind the hand and is
      lengthened to match, so forward reach is unchanged (measured: hits out to a
      204px gap before and after). Anything found *behind* the hand that cannot
      be disintegrated is skipped, so a player with their back to a wall does not
      pick the wall as the beam's target — checked, since that would have been a
      far worse bug than the one being fixed.

      Before, aimed flat, `#` = damaged:

      ```
      dx:  -8   -4    0    4    8   12   16   20   24
            .    .    .    #    #    #    #    #    #
      ```

      After: every column hits, contact and slightly behind included.

Kept for context on why things are the way they are — see git history for the
changes themselves.

- [x] **Create limiter picked: transmute energy.** Resource cost, not cooldown or
      object cap. Blocks stay permanent and uncapped; the rate is what's limited.
      The old cap survives only as a performance ceiling.
- [x] **Levels 3–5 built**, and 1–2 rebuilt to the doc's progression
      (tutorial / gunners / mixed squad / first mage / boss) instead of being
      layout tests. Layouts are cut against the player's real movement numbers.
- [x] **Doors gate on clearing the encounter.** A sealed door shows how many
      enemies are left. `door_needs_clear = false` opts out — though the sandbox,
      the only scene that sets it, turns out to have no door at all.
- [x] **Per-element mage attack patterns** — fire burst, water fan, earth lob,
      wind darts. Earth carries gravity and solves its own launch angle, so it
      arcs over cover.
- [x] **Ranged enemies check a line of fire**, and hold fire down a line another
      enemy is standing in; with no angle they close the distance instead. Sight
      is line-of-sight too, with a short memory so cover doesn't cause instant
      amnesia. Two caveats testing turned up, both above: the check still reads
      clear through a wall the enemy is *touching*, and the ally half of it was
      never a damage fix — `projectile.tscn` masks out the enemy layer, so an
      enemy shot has always passed harmlessly through another enemy.
- [x] **Damage numbers**, and a named boss bar for level 5 (`is_boss`).
- [x] **Death offers Retry level or Back to menu** instead of dumping you at the
      menu. No checkpoints: the level is the unit you replay.
- [x] **QA-4, block towers leaving the playfield.** Every level builds an
      invisible ceiling and side walls, and clamps the camera to its own extents.
- [x] **Blocks thrown into a pit are freed** by the same kill plane that already
      covered the player and enemies.
- [x] **Pixel font for the menus**, generated by `pixelforge.py` and applied
      project-wide through `assets/ui/theme.tres`.

- [x] **The four P1/P2 QA defects** (2026-10-05). All four now report CLEAR in
      `devtools/qa_probes.tscn`; `check_project` and `test_gameplay` stay at
      0 failures, and `qa_runner` is 0 failures over 38 checks — remember it only
      works registered as an autoload (`QARunner="*res://devtools/qa_runner.gd"`),
      since as the current scene it deletes itself on the first navigation.
      Its standing NOTE about sandbox deaths is now two PASS assertions instead.
      - *Melee reach ignored Y.* `enemy.gd` gated the attack on `absf(to_player.x)`,
        making contact range an infinitely tall column: a melee enemy hit you
        through the block you were standing on, and a jump never escaped one. Now
        `to_player.length() <= attack_range`, so the range is a circle. The reach
        map prints 0 damage at every elevated position and 12 only at floor level,
        where it belongs. Note this also made `attack_range = 22.0` load-bearing
        in a new way — it is now a radius, so a player one 16px step up is still
        (correctly) inside it. That is a balance number for a playtest, not a bug.
      - *The exit was inert if you were already in it when it unlocked.*
        `door.gd` subscribed to `body_entered` only, and that fires on a crossing.
        `set_locked(false)` now re-checks `get_overlapping_bodies()` through a
        deferred `_admit_whoever_is_already_here()` — deferred because overlap
        data is only valid after a physics step and the unlock can arrive
        mid-callback.
      - *Dying in the Sandbox was reported and retried as level 1.* `GameFlow`
        clamped `current` to 0 on death. The sandbox now carries its own
        `SANDBOX_INDEX`, `level_name()` calls it "the Sandbox", and `retry_level()`
        sends you back to the sandbox rather than the tutorial.
      - *Line of fire read clear through a wall the enemy was touching.* Godot's
        `intersect_ray` ignores a collider the ray starts inside, and the muzzle
        sits 10px in front of the body, so a block directly ahead swallowed the
        ray origin. `_clear_line()` now sets `hit_from_inside = true`; self is
        still excluded by RID, so an enemy never counts as its own cover.

- [x] **P3 — created blocks drew over the player** (2026-10-08). Everything in the
      world sat at `z_index = 0`, so overlaps were settled by child order alone,
      and blocks are added to the level after the `Player` node (player at child
      index 2, blocks from 8 up). A block sharing the player's cell therefore
      drew on top and the player vanished behind it. `player.tscn` now carries
      `z_index = 1`, which puts them above the blocks, the enemies and the
      terrain while leaving damage numbers (`z_index = 100`) on top. Every level
      and the sandbox instance that one scene, so the single line covers all six.

      Confirmed in pixels, not just in the z-order: `qa_shots.tscn` gained a
      `qa_block_on_player` staging for it. Shot with the old `z_index = 0` the
      block swallows the player and only their head clears the top edge; shot
      with the fix the player stands fully in front of it. The shot is worth
      keeping because the claim is entirely visual — the probe can only check
      the numbers that decide the draw, never the draw itself.

      The probe's own assertion was inverted and had to be fixed with it: it read
      `b.z_index <= player.z_index`, which was true only because both sat at 0.
      The defect needs `>=` — a block draws over the player while its `z_index` is
      no *lower* than theirs — so as written it would have gone on printing REPRO
      after the fix landed.

- [x] **Withdrawn: "a block in your own cell pins you"** (2026-10-08). Not a
      defect — the probe was measuring a wall. `_block_on_own_head` stood the
      player at x=296 in level 1, which is 19px from a wall; the block then
      ejected them 13px sideways, leaving 6px of run, and the probe reported
      "moved only 6px in 1.5s" as a pin.

      Running the same stage with and without the block settles it. The player
      ends at the identical x in both cases, because what stops them is the wall:

      ```
      start   no block            with block
      x=100   moved 87px -> 187   moved 70px -> 187
      x=150   moved 37px -> 187   moved 22px -> 187
      x=296   moved 19px -> 315   moved  6px -> 315
      ```

      A block in your cell displaces you and never holds you. The probe now
      stands on open floor and asserts the run is clear (70px), and the
      "destructible, so Disintegrate is an escape" line — which was hardcoded
      `_say(false, ...)` and so printed CLEAR whatever happened — actually beams
      the block now and checks it died.

      Its precondition was wrong in both directions, which is why the bad reading
      survived. It compared the block against the player's *current* position,
      but physics ejects them the instant the block freezes, so it was testing
      the ejection; it missed by 0.07px against a 13.0 tolerance and printed
      "CLEAR — player and a landed block occupy the same space", i.e. reported a
      successful stage as a failed one while the assertion below it ran anyway.
      It now compares against where the player *was*, within half a tile, since
      blocks snap to the 16px grid and the player does not.

      Third harness bug of the pass, and the same shape as the other two: the
      probe did not fail, it lied.

- [x] **Two defects in the QA harness itself**, found while confirming the fixes
      above — worth knowing about, because both made a probe lie rather than fail.
      - The probes node *was* the current scene, so any probe that triggered real
        GameFlow navigation deleted the harness mid-run and the suite hung. It now
        gives up its `current_scene` claim and survives scene changes like an
        autoload, and `_discard_navigation()` frees the level a navigating probe
        leaves behind. Without that cleanup a stale second node in the `player`
        group made enemies chase the wrong player and turned later probes into
        false CLEARs.
      - `_probe_cover_actually_covers` re-read the patrolling enemy's position
        between block placements, so its "tower" landed as two blocks side by side
        ~70px from where the enemy ended up. It was reporting a see-through-cover
        defect for a player who had nothing overhead at all. The column is now
        fixed up front and the enemy is held at the foot of the tower.
