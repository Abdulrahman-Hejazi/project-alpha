# Project Alpha: level plan for 50 puzzle levels

**Status:** a proposal for the user to approve. No levels are built and nothing is committed.
**Date:** 2026-11-26.
**Sources:** the code in `scripts/` and `scenes/`, `TODO.md` (the Phase 2 puzzle brainstorm), `game_design_doc.md`, and the tester's `TEST_REPORT.md` (2026-11-21).

---

## Summary

- **What it is.** Project Alpha becomes a puzzle game with 50 levels in 10 tiers of 5. Each level is a single room built around one idea, and you finish it by reaching the door.
  - The two hands are the verbs. Create makes terrain and Disintegrate unmakes it.
  - The puzzles are built from objects already in the game: crates, the balance scale, breakable walls and cannons. Guard and parry are a puzzle tool too.
- **Combat.** I recommend removing enemies from the 50 levels. Cannons stay, as clockwork hazards rather than opponents. The enemy code stays in the sandbox and the dev combat room.
- **Levels 1–25 need no new mechanics.** That covers the tutorial and tiers 2–5. Tiers 6–7 need one small code change (parried shots damage what they hit). Tiers 8–9 each add two cheap new pieces (pressure plate and gate, then rope and crystal switch). Tier 10 combines everything.
- **Resources.** I recommend an optional per-level **Create budget**, shown on the HUD, and **par** set to the fewest Creates. Stars are a decision for you.
- **Format.** Each level is one text file: an ASCII map, a header and a stored solution. A loader builds the room at runtime. A catalogue file lists the order, so level select and the save file scale to 50 with no hand-wiring.
- **Solvability.** Every level carries a solution that is replayed headless through real input on every test run. A cheap grid checker also proves:
  - each level *needs* its mechanic,
  - each level has no narrow wedge gap (the BUG-01 class),
  - no two levels are near-identical.
- **The current five levels** become the new tutorial. Level 5's scale puzzle is redesigned to fix BUG-01/02/03/05, and the level 3 secret becomes enterable (BUG-07).

**Decisions for you:** 12, marked **[D#]** in the text and collected in §9.

---

## 1. Mechanics inventory

These are the numbers the levels are designed against, read from the code. One tile is 16 px.

| Quantity | Value | What it means for level design |
|---|---|---|
| Walk speed | 110 px/s | |
| Jump | about 41 px high, about 65 px long | Climbs a **2-tile** step, not a 3-tile one. Clears a **3-tile** gap, and a 4-tile gap only at the limit. |
| Create | 25 of 100 energy, regen 14/s | **4 blocks at once**, then 1 every ~1.8 s |
| Throw | 285 px/s, gravity × 1.2 | Reach is about **5 tiles** (~83 px). You build near where you stand. |
| Block cap | 24 (`max_created_blocks`) | Over the cap, the oldest block is removed, but never the one you stand on |
| Beam | 190 px (~12 tiles), 70 dps, 4 px wide | Hits the **first** thing in line. A block or crate takes ~0.6 s, a cracked wall ~0.9 s. |
| Guard / parry | 30% damage when held. A hit in the first 0.22 s is a parry. | A parry costs 0 HP, refunds **15 energy** and sends the shot back **along your aim** |

| Mechanic / object | What it does today | Puzzle uses |
|---|---|---|
| **Walk / jump** | Fixed jump with no buffer. No terminal velocity (BUG-06). | Gap and step sizes are the vocabulary: 2-tile steps and 3-tile gaps are free, anything bigger costs a block |
| **Create** (left hand, `created_block.gd`) | Throws a block along a 32-way aim. It **freezes into terrain on first impact**, snapped to the grid. Refused if there's no room. | Steps, bridges, ledges stuck to a wall face, cover, sealing a door or a line of fire. The landing spot is a placement tool: a block sticks wherever it first hits. |
| **Energy and the transmute circle** | The HUD bar, plus the circle on each cast | A rate limit. "Build four, then wait" is a timer a level can design against. |
| **Block cap eviction** | `_evict_over_cap()` removes the oldest block, except the one under your feet | With a small per-level cap, a staircase that deletes itself behind you (the export already exists) |
| **Disintegrate** (right hand) | A beam that damages the first thing that has `disintegrate()`. Tiles stop it. | Removal costs time, so a wall is a decision. **Line of sight**: you have to clear the line to the thing you want. Unmake your own mistakes. Dig down. |
| **Breakable wall** (`breakable_wall.gd`) | 60 HP. Shows 4 damage stages. Emits `broke`. | Doors you cut, floors you drop through, supports you remove, seals on secrets |
| **Loose target block** | A created block placed by the level | Rubble to clear, or a support to remove |
| **Crate** (`crate.gd`) | Rigid body that never freezes. Can be pushed (×0.6 speed), stood on and stacked. The beam eats it and the scale weighs it. **Blocks cannon shots.** | Bridges in pits, stairs, shields, counterweights, stacks that fall when the bottom is removed, sokoban-style push order |
| **Balance scale** (`scale.gd`) | Load is counted, not simulated: block = 1, crate = 1, player = 1 while standing. Pans travel 32 px and refuse to come down on a body. **A block landing in a pan stays loose.** | Counterweight lifts, calibration (how much weight for which height), locking a pan with a block under it, chained scales |
| **Cannon** (`cannon.gd`) | Fires on a clock: interval, phase, any angle, optional gravity (lob). Solid, so you can stand on it. Destructible. | Timing corridors, cover building, lob over cover, "use it as a step or destroy it", parry source |
| **Projectile** | Hurts the player. Blocked by terrain and crates. **The beam can't erase it.** | The thing you wall off, dodge or parry |
| **Door** | The exit. Can be locked on an enemy count. Shows a hint when your own block is in the way. | The goal. Sealing it yourself is a trap the hint explains. |
| **Hidden room** | Grey cover over a room until its breakable wall breaks | Secrets and optional collectibles (if stars are approved) |
| **Potion** | +35 HP, refused at full health | Only matters if cannons can wear you down. See [D10]. |
| **Fence / ceiling** | Invisible box with 2 tiles of headroom | Stops building out of the level. Lets a level cap how high you can stack. |
| **Kill plane** | Frees whatever falls below the level | A pit can be a bin for crates you don't want |
| **Enemies** (`enemy.gd`) | Melee/ranged humans, four mage elements, cover AI, boss bar | See §2. I recommend keeping them out of the 50 levels. |

---

## 2. Puzzle direction

**What "puzzle game" means here:** each level is a fixed room with one intended idea. The challenge is working out *what* to build or unmake and *in what order*. Aim and reflexes matter only where a level is explicitly about timing (cannons, parry). You never lose because of a fight. Failure is cheap (instant restart) and readable: you can see why it didn't work.

| # | Question | Options | Recommendation |
|---|---|---|---|
| **D1** | Combat and enemies | (a) keep fights in some levels, (b) enemies only as walking hazards that patrol and turn at edges, (c) **remove them from the 50** | **(c).** Cannons already provide the "thing that shoots" in a predictable form a puzzle can be built against. The enemy AI is reactive, so solutions would be non-deterministic and the replay check (§6) would flake. The enemy code stays for the sandbox and a possible later mode. |
| **D2** | Cannons and parry | keep as puzzle elements / drop | **Keep.** Tiers 6–7 are built on them. Add one small change: a **parried shot damages what it hits** (cracked walls, cannons, crystals). Today it bursts harmlessly, so the reflected shot can't be the solution to anything. |
| **D3** | Resource limits | (a) energy only, as now; (b) **optional per-level Create budget**; (c) per-level block cap; (d) per-level ability switches | **(b) as the main limit, with (c) and (d) as occasional twists.** Energy only limits the *rate*, so any puzzle can be brute-forced by waiting. A budget ("3 blocks") makes a level a real puzzle. Energy stays, because the "4 then wait" rhythm is still useful pacing. (c) and (d) are each one export per level; (c) already exists. |
| **D4** | Par and stars | (a) none, (b) par only, (c) **3 stars: finish / at or under par Creates / secret shard** | **(c), lightly.** Par is the fewest Creates the stored solution uses. Shards sit in about 10 levels behind hidden rooms. I don't recommend time-based stars, because they reward rushing over thinking. |
| **D5** | In-level restart | none (current rule in `sandbox_controls.gd`) / **instant restart key + touch button** | **Yes.** Puzzles fail often, and blocks are permanent. A restart also makes any softlock non-fatal: BUG-01 needs Esc → menu today. This reverses the "levels must not get a free restart" comment, so it's your call. |
| **D10** | Health | carried between levels (as now) / **reset every level** | **Reset every level, and drop potions.** With no enemies, HP only exists to make cannon hits cost something. Carrying wounds through 50 puzzles punishes earlier mistakes in a later puzzle. |

---

## 3. Difficulty curve

**How "slightly harder" is measured.** Each level gets a difficulty score from its stored solution and header, computed by the checker (§6) so the curve can be checked rather than guessed:

| Factor | Measured as | Rises from → to |
|---|---|---|
| **Steps** | Number of meaningful actions in the solution (one Create, one beam target, one push, one timed wait = 1 each) | ~3 in tier 1 → ~15–20 in tier 10 |
| **Mechanics combined** | Distinct mechanics the solution needs | 1 → 4–5 |
| **Slack** | Create budget minus par (0 = no spare blocks) | Unlimited → 0 |
| **Precision** | Narrowest timing window (s) or number of aim angles that work | Generous (≥ 1 s, ≥ 4 angles) → tight (≤ 0.4 s, 1–2 angles), used sparingly |
| **Misdirection** | The obvious first move is wrong (resets and dead-ends seen in playtesting) | None → one per level from tier 5 |

**Shape of the curve:** a sawtooth. Within a tier, levels 1–4 rise and level 5 is that tier's exam. Level 1 of the next tier starts a little *below* the previous exam, because it introduces something new. So it's *slightly* harder each time, with no cliffs. The checker flags any tier whose average score isn't above the previous tier's.

| Tier | Levels | Adds | Combines with | Typical budget |
|---|---|---|---|---|
| 1 Tutorial | 1–5 | Move, jump, door, Create, energy and circle, Disintegrate, cracked walls, crates, scale, cannons, guard and parry. One idea per room, in that order. | Nothing yet | Unlimited |
| 2 Builder | 6–10 | Throw range and arcs, ledges stuck to walls, **first Create budget** | Create only | 6 → 3 |
| 3 Make and Unmake | 11–15 | Line of sight, digging, removing your own work, small cap | Create + beam | 5 → 3 |
| 4 Crates | 16–20 | Push order, stacks, drop zones, crates as shields | + Create, beam | 4 → 2 |
| 5 Weight | 21–25 | Counterweights, calibration, locking a pan, chained scales | + crates | 4 → 2 |
| 6 Clockwork | 26–30 | Cannon phases, angles, lobs, cannon as a step | + Create, crates | 4 → 2 |
| 7 Return Fire | 31–35 | Parry as a tool: break things out of reach, refund energy | + cannons, Create | 3 → 1 |
| 8 Pressure | 36–40 | **New:** pressure plates and gates | + crates, scale, cannons | 3 → 1 |
| 9 Cut and Spark | 41–45 | **New:** ropes and crystal switches | Everything | 3 → 1 |
| 10 Mastery | 46–50 | Ability switches and tight budgets | Everything | 2 → 0 |

---

## 4. All 50 levels

Codes in the *Mechanics* column:
- **M** move/jump
- **C** Create
- **B** beam
- **W** breakable wall
- **K** crate
- **S** scale
- **N** cannon
- **G** guard/parry
- **P** plate and gate
- **R** rope
- **X** crystal switch
- **H** hidden room

*Budget* is the Create budget (∞ = none). **New code** names anything levels 1–25 don't already have.

| # | Tier | Name | Core idea / the trick | Mechanics | Budget | New code |
|---|---|---|---|---|---|---|
| 1 | 1 | First Steps | Walk, jump a 2-tile step and a 3-tile gap, reach the door. Then a 4-tile wall: throw one block down as a step. | M C | ∞ | – |
| 2 | 1 | Where It Lands | A block sets wherever it first hits. Stick one to a wall face as a ledge and bridge a pit. Spend all four and watch the circle and bar refill before the fifth. | M C | ∞ | – |
| 3 | 1 | Unmake | Beam loose rubble, cut a cracked wall (watch it crack), seal yourself in and cut back out, drop through a cracked floor. The secret room past the exit can be entered (BUG-07). | B W H | ∞ | – |
| 4 | 1 | Heavy Things | *(changed at checkpoint 1, see §10)* No blocks in this room. Push a crate to the foot of a 3-tall wall and climb it. Then step into a balance pan, and beam the cracked ledge that holds two crates over the other pan, so their weight lifts you to the exit. | K S B | 0 | – |
| 5 | 1 | Under Fire | A cannon on a clock: wait in trenches for shots to pass. Hold guard to take less damage. *(changed, see §10)* No energy regen and one block's worth of energy: two parries pay for the two-block climb to the exit. A block stops a shot. | N C G | ∞ | – |
| 6 | 2 | Stepping Stones | *(changed at checkpoint 2, see §10)* Two pits too wide to bridge from the edge. Stick a block to the edge, stand on it, stick the next; finish with throws at the far face. Eight blocks against a pool of four, so the player builds at the pool's pace. | C | ∞ | – |
| 7 | 2 | Three Blocks | First budget. Two routes to the door: the obvious one needs five blocks, the other needs three. | C | 3 | budget |
| 8 | 2 | Wall Anchors | A shaft with no floor to build on. Blocks stuck to alternating wall faces form the ladder. | C | 6 | – |
| 9 | 2 | One Shot | *(replaced "Long Throw" at checkpoint 2, see §10)* One block and one useful place for it: the near face of a pillar in the pit, at floor height. Only one aim frame puts it there; the others land too low, too high or in the pit. | C | 1 | – |
| 10 | 2 | The Cliff | Exam. A bottomless ditch (one block), then a nine-tile cliff with a hanging wall beside it: anchors zigzag up the two-wide chimney between them. Five blocks for all of it. *(The mid-cliff lip from the plan isn't needed.)* | C | 5 | – |
| 11 | 3 | Line of Sight | The exit seal sits at the far end of a window through a barrier, six tiles up. The beam stops at the first thing it hits, and from the floor nothing reaches down the window. Build a stair (two stacked and one anchor) to get level with it, then cut the rubble and the seal. | C B W | 4 | – |
| 12 | 3 | Dig | Beam a way down through three chambers. Two of the cracked tiles open onto shafts with no bottom: one is beside the way on, one sits right in front of the last wall. | B W | 0 | – |
| 13 | 3 | Island Hatch | *(replaced "Burn the Bridge" at checkpoint 3, see §10)* The door is in a room under a pillar standing in a bottomless pit. Its lid is cracked. Bridge out to the island (five blocks, built out and stuck to its face), cut the lid and drop through. | C B W | 5 | – |
| 14 | 3 | Carve | *(replaced "Short Memory" at checkpoint 3, see §10)* A six-tall ledge with a cracked mass in front of it. Cut the mass into a stair two tiles high at most. Order and stance matter, because the beam takes the first cell in line, and a cut too many leaves you short. A spare block is allowed to patch one mistake. | B W | 1 | – |
| 15 | 3 | Make and Unmake | Exam. Cut down through the floor, bridge a bottomless gap (one block), build up a six-tall wall (three), then cut a window and the exit seal behind it. | C B W | 4 | – |
| 16 | 4 | Crate and Block | *(replaced "Crate Bridge" at checkpoint 4, see §10)* A crate is a one-tile step. A block thrown on top of it makes a two-tile step for the four-tall wall, and the budget allows exactly that one block. Then cut the gate. | K C B W | 1 | – |
| 17 | 4 | Topple | Four crates on a cracked ledge over a one-deep well at the foot of a four-tall wall. Cut the ledge first and the stack lands one too tall, which can't be undone. Cut a crate first, then the ledge. Before that, a crate step; after it, a pit (one block) and a gate. | K C B W | 1 | – |
| 18 | 4 | Push Order | *(changed, see §10)* Crate B hangs on a cracked ledge over the foot of a four-tall wall, and crate A is on the floor. Push A under B before cutting B down, and they make a two-tall step. Cut first, and they end up side by side, one tile each, with no way back. Then a pit (two blocks) and a gate. | K C B W | 2 | – |
| 19 | 4 | Drop Zone | A crate on a stone shelf over a low corridor, and a slot in the corridor two wide and three deep. Cut a two-tile hole in the shelf from below, right over the slot, climb up (one block), and push the crate in. It's the only way out of the slot once you follow it down. Then a gate. | K C B W | 1 | – |
| 20 | 4 | Warehouse | Exam. A bottomless pit (one block), a crate with a block on it for a four-tall wall, and a crate cut down from a ledge onto a three-tall step. Then a gate. | K C B W | 2 | – |
| 21 | 5 | Counterweight | *(changed, see §10)* Energy as weight. A block thrown into a pan stays loose and weighs what you weigh. Throw one from the post, board the other pan, then throw two more from it. Three blocks against you lift you to a ledge six tiles up. Before that, a crate step; after, a gate. | S K C B W | 3 | – |
| 22 | 5 | Seesaw | *(replaced "Hold It There" at checkpoint 5, see §10)* A scale over a bottomless void. Cut a crate down into the far pan so the near pan rises to meet your ledge, then cross pan, post and pan to the other side. Before that, a pit (one block); after, a gate. | S K C B W | 1 | – |
| 23 | 5 | Calibrate | *(changed, see §10)* You and three crates against two. The way out is level with your pan only at rest: beam exactly two of your crates. Too few and it's too low to reach; too many and it rises past the opening, where the slab above it bars the way. Then a pit in the corridor (one block) and a gate. | S K C B W | 1 | – |
| 24 | 5 | Heavier Than You | *(changed, see §10)* The far pan is the bridge to the exit, and you will be standing on it. Throw two blocks into the near pan from the ledge above it: one only balances you, and the bridge sinks. Before that, a crate step; after, a gate. | S K C B W | 2 | – |
| 25 | 5 | Two Scales | Exam. Ride scale A up by cutting two crates into its other pan. From up there, and only from there, lob two blocks into scale B's near pan so its far pan rises to the exit. Then a gate. | S K C B W | 2 | – |
| 26 | 6 | Metronome | Two cannons out of phase make a corridor. No building, just timing. | N K C B W | 1 | – |
| 27 | 6 | Cover as You Go | *(changed, see §10)* Diagonal fire from high ground. Leapfrog forward behind blocks thrown ahead of you, with just enough blocks. Before it, a crate step. | N K C B W | 4 | – |
| 28 | 6 | Mortar | *(changed, see §10)* A lobbing cannon drops shells into a one-wide well with a cracked floor two tiles deep. Stick a block over the well as a lid, then cut down through the floor under it. | N K C B W | 2 | – |
| 29 | 6 | Stand on It | A cannon is solid: it's the step to the exit ledge. Destroying it, the easy answer to the danger, removes the step. | N K C B W | 1 | – |
| 30 | 6 | Crossfire | Exam. Three cannons with crossing lines. Push a crate along as a moving shield. | N K C B W | 1 | – |
| 31 | 7 | Return to Sender | The exit seal is past beam range. Parry the cannon's shot along your aim into it. | N G K C B W | 1 | parry damages |
| 32 | 7 | Borrowed Energy | You start with an empty pool and regen off. Each parry refunds 15, so it takes two parries to afford one block. | N G K C B W | 3 (no regen) | start energy, regen switch |
| 33 | 7 | Shield Up | *(replaced "Bank Shot", see §10)* A stream of fire too dense to parry. Hold the guard through it and walk the corridor at guard speed; unguarded, it kills. | G N K C B W | 1 | parry damages |
| 34 | 7 | Turn the Gun | *(changed, see §10)* A dense stream along the floor from a cannon out of beam range. Parry a slow cannon's shot down into it from the ledge above. | G N K C B W | 1 | parry damages |
| 35 | 7 | Duel | Exam. Dropped into a corridor between two cannons that fire alternately, parry each one's shot into the other. | G N K C B W | 1 | parry damages |
| 36 | 8 | Press Here | A plate holds a gate open while weighed. Push a crate onto it; the gate is the mouth of a cannon's tunnel, so then parry the cannon. | P K C N G B W | 1 | plate, gate |
| 37 | 8 | Terrain Weighs Nothing | *(changed, see §10)* A block thrown at the plate sets and weighs nothing. A block thrown into the scale pan above it stays loose, and the pan comes down on the plate. | P S C K B W | 2 | plate, gate |
| 38 | 8 | Closing Time | The gate shuts 4.1 s after the plate is let go. Bridge the pit and build the step first, then run it; a cannon's tunnel lies past the gate. | P C K N G B W | 2 | plate, gate |
| 39 | 8 | Outweigh | *(replaced "Pan on a Plate", see §10)* The pan over the plate is held up by a crate in the far pan, behind the gate wall where the beam can't reach. One block only balances it; it takes two. | P S C K B W | 3 | plate, gate |
| 40 | 8 | Interlock | Exam. One crate and two plates: one opens the shutter of the cannon that sits where you'd climb, the other the exit. The crate on the exit plate never comes back, so the shutter comes first. | P K N G C B W | 2 | plate, gate |
| 41 | 9 | Cut the Rope | *(re-laid, see §10)* A crate hangs from a rope over a plate. Cut it to press the plate and open the gate, past a pit, a parry tunnel and a crate step. | R K P C B W N G | 1 | rope |
| 42 | 9 | Spark | *(changed, see §10)* Two crystals. A straight cut lights the wrong one: a `once` crystal that shuts gate 2 for good. Angled cuts reach the right crystal in the lower corridor's ceiling. | X C B W K G | 1 | crystal |
| 43 | 9 | Long Spark | *(changed, see §10)* The crystal is past beam range, so a parried shot lights it and opens a floor plug into the lower corridor. Parrying straight back kills the gun instead. | N G X C B W | 2 | crystal, parry damages |
| 44 | 9 | Special Delivery | *(changed, see §10)* Cut a rope so a crate drops into the far pan of a scale. The near pan rises to the overhang shelf, which a thrown block can't do alone. | R K S C B W | 2 | rope |
| 45 | 9 | Chain Reaction | Exam. Cut, drop, press, open, parry, spark: one sequence, set up in the right order. The crystal is `once`. | R K P G N X C B W | 1 | rope, crystal |
| 46 | 10 | Less Is More | *(changed, see §10)* One block, spent on the pit. The way up to the shelf is a hidden stone step behind a cracked face: unmake the room to find it. | C B K R P G W | 1 | – |
| 47 | 10 | No Beam | *(changed, see §10)* Disintegrate is switched off. A rope on the climb and a `once` crystal behind two gates, both cut or lit by parried shots. | B C K R P G N X | 1 | ability switch |
| 48 | 10 | No Hands | *(changed, see §10)* Create is switched off. A crate climb onto a cut-rope crate on a plate, then parry the guard cannon and beam the crystal. | K W R P G N X | 0 | ability switch |
| 49 | 10 | Clockwork | *(changed, see §10)* Two ceiling cannons on one 1.2 s clock and a plate that holds its gate 2.8 s. Step off between shots; one beat late and the gate is shut. | B C K P G N W | 1 | – |
| 50 | 10 | The Long Way Home | Finale. A multi-room route that uses every mechanic once (pit, crate, seal, rope gate, seesaw, parry hall, crystal), plus a secret pocket with the last shard. | B C K W R P G S N X | 1 | – |

**Coverage check:**
- Every mechanic is introduced in the tutorial or in the first level of its tier, before any level combines it.
- No mechanic goes unused for more than one tier after it's introduced.
- Every tier from 2 on has at least one level with a "the obvious answer is wrong" twist: 7, 13, 17, 23, 29, 37, 42, 46.

---

## 5. Level format and tooling

Today each level is a hand-made `.tscn`, and the list is two constants in `game_flow.gd` (`LEVELS`, `LEVEL_TITLES`). That works for 5 levels and won't scale to 50.

**[D6] Recommended: one text file per level, built at runtime.**

```
# levels/data/07_three_blocks.lvl
title   = Three Blocks
tier    = 2
idea    = budget-forces-the-second-route
budget  = 3          # Create budget (omit = unlimited)
par     = 3
hint.1  = 3 blocks. Count before you throw.

[map]                # 1 char = 1 tile (16 px)
##########################
#........................#
#.@......#.........###..D#
#####....#....######.....#
#####~~~~###########.....#
##########################

[objects]            # parameters for objects that need them
N1  aim=180 interval=2.2 phase=0.5     # a cannon placed with N in the map
S1  travel=32 full_tilt=3

[solution]           # replayed headless by qa_levels (§6)
walk_to   5
throw     6           # aim frame (0-31), from where you stand
wait_land
jump_right
...
expect_door
```

- **Legend:**
  - `#` stone
  - `%` cracked wall
  - `K` crate
  - `b` loose block
  - `N` cannon
  - `S` scale
  - `P` plate
  - `|` gate
  - `R` rope anchor
  - `X` crystal
  - `@` player
  - `D` door
  - `*` shard
  - `~` kill pit
  - `h` hidden-room area
- **Loader:** a `LevelLoader` (an extension of `level.gd`, which already paints tiles from data with `solid_rects` and the neighbour mask) builds the room from the file. The current 5 hand-made scenes keep working while they're ported.
- **Why text files and not scenes:**
  - A 50-level diff is reviewable.
  - The map *is* the drawing, which keeps the "a level is a drawing" decision.
  - The uniqueness and solvability checkers can read it without running Godot.
  - Designers can edit it without the editor.
  - A tool can bake a file into a `.tscn` if someone wants to open a level in the editor.
- **Alternative:** keep one `.tscn` per level and add a catalogue resource. It's more editor-friendly, but the checkers then need to load every scene, and diffs are unreadable.

**Catalogue:** `levels/catalogue.cfg` lists the order, tier and file for each level. `GameFlow.LEVELS` and `LEVEL_TITLES` are read from it, so reordering means editing one file.

**Level select at 50:**
- **Layout:** one page per tier: a 5-tile row with stars, plus tier tabs or arrows (10 pages). It works with touch and keyboard, and the existing button-per-level builder becomes a grid.
- **[D7] Unlocking:**
  - (a) Linear, as now.
  - (b) Recommended: within a tier, levels unlock one by one, and the next tier opens when **4 of 5** are done. One stuck level doesn't block the game.
  - *As built (checkpoint 1):* "one by one" and "one stuck level doesn't block" conflict if the stuck level is the 2nd of a tier, so the rule is: the tutorial tier opens strictly one level at a time; from tier 2 on, a level opens once every earlier level of its tier **bar one** is done; and a tier opens when 4 of the tier before it are done.
- **Save v2:** `progress.cfg` gains a `[level.<id>]` section per level with `done`, `best_creates`, `stars` and `shard`, plus `save_version = 2`.
  - Keying by level id rather than index means reordering doesn't corrupt saves.
  - The old `unlocked=N` migrates to "tutorial levels 1…N+1 done".

---

## 6. Solvability and uniqueness checks

The tester found the shipped level 5 can't be won (BUG-02). `test_gameplay` had passed it because it teleported the player into the pan and ignored the rim. The fix is that **no level ships without a replayed solution driven by real input.**

**a) Stored solution, replayed headless.** This is the main check.
- **Suite:** a new `devtools/qa_levels.tscn` loads every level in the catalogue and plays its `[solution]` through `Input.action_press`.
- **Aim:** comes from injected `InputEventMouseMotion`, the tester's proven method. Nothing writes `aim_dir` or teleports the player.
- **Verbs are closed-loop where possible**, so a physics tweak doesn't break 50 replays:
  - `walk_to x` walks until the player arrives.
  - `wait_land` waits for the block to freeze.
  - `wait_phase N1 0.2` waits for a point in cannon N1's cycle.
  - `beam_until_gone K2` beams until the target is destroyed.
  - Raw frame counts are allowed only for the precision moments a level is actually about.
- **Pass:** the door is entered within a time limit, with Creates ≤ budget and = par, and without dying.
- **Output:** each level's difficulty factors (§3) for the curve check.

**b) Grid checker.** This is cheap, needs no physics, and runs on the `.lvl` text.
- **Barrier proof:** a breadth-first search over cells with the player's real step and gap limits (2-tile step, 3-tile gap) proves the door is **unreachable** without the level's mechanic. For example, with 0 Creates it's unreachable, and with the crate removed it's unreachable. This catches levels that can be skipped.
- **Wedge lint:** flags any 1–15 px gap between a solid and a pan, crate or gate rest position. This is exactly the BUG-01 class of softlock.
- **Rim lint:** checks that anything the solution boards has its *top edge* below the jump apex, with at least 4 px to spare, not just its floor. This is the BUG-02 class.

**c) A full physics solver:** not recommended. The state space (continuous throws, rigid bodies) is too large to search usefully. (a) and (b) together catch what matters: "can it be won", "can it be skipped" and "can you get stuck".

**"No two levels identical"** is checked by `devtools/check_levels.gd`, which reports a table:
1. **Map similarity:** the solid-cell sets of every pair of levels are compared at the best overlap. Any pair over **80%** overlap fails.
2. **Idea tag:** each level's `idea =` must be unique.
3. **Solution signature:** the solution compressed to its verb sequence (for example `C C J B push C`) plus its mechanic set. A pair with the same signature is flagged for a human to look at, since two different rooms can share one.

Checks 1 and 2 are hard failures, and check 3 is a warning. Human review still makes the final call, but the checker makes sure nobody misses a near-copy.

---

## 7. The current levels and the open bugs

| Current level | What happens to it |
|---|---|
| 1 First Steps | Kept as new **level 1**, with the Create-step room added from the current hints |
| 2 The Ditch | Its ideas (block sets where it lands, build out of a ditch) move into new **level 2** |
| 3 Unmake | Becomes new **level 3**, absorbing old level 4 "Down" (drop through a cracked floor) |
| 4 Down | Merged into level 3 |
| 5 The Long Way | Split. The scale goes to new **level 4** (redesigned below). The cannon and guard go to new **level 5**. |

| Bug | Fix |
|---|---|
| **BUG-01** wedge between pillar and lowered tray | The redesign leaves no gap under 16 px around a pan (the wedge lint enforces this). Add terminal velocity (BUG-06) and in-level restart [D5], so a future wedge can't trap the player. |
| **BUG-02** raised tray can't be boarded | Board from **above** (drop into the raised pan from a ledge), or set the step so the apex clears the **rim** by ≥ 4 px. The rim lint checks this, and the replay boards with a real jump, so the teleport test can no longer hide it. |
| **BUG-03** tray blocks stack into a wall | In the tutorial, load the pan with **crates** dropped from a ledge (one tile each, no leaning column). Where blocks are used, the pan is 3 tiles wide and the route doesn't pass over the pile. |
| **BUG-05** tray loadable from one spot only | Load from a ledge above the pan (a drop rather than a lob), and point the hint at that ledge. The replay uses the throw the hint teaches. |
| **BUG-07** hidden room can't be entered | **[D8]** Recommended: make it enterable. Give the corridor 3 tiles of headroom, put the door on the far side of a 1-tile lip, and put a shard inside. The alternative is to drop it. *As built: the secret now sits behind a cracked wall beside the route, before the door, so it can't be cut off by the exit at all; the replay picks up its shard.* |
| BUG-04, 06, 08 (minor) | Fix them in the same pass. They're small and touch the same flows: deadzone input, a fall-speed cap, and the icon while guarding. |

---

## 8. Code changes and new art

**Code changes,** in build order. Size: S ≈ < 1 day, M ≈ 1–3 days, L ≈ more.

| # | Change | Needed by | Size |
|---|---|---|---|
| 1 | `.lvl` format + `LevelLoader` + `catalogue.cfg`, with `GameFlow` reading the catalogue | everything | M |
| 2 | `qa_levels` solution replay (real input) + `check_levels` (barrier, wedge, rim, uniqueness, curve) | everything | M |
| 3 | In-level restart (key + touch button) [D5] | all | S |
| 4 | Per-level Create budget + HUD pips + par tracking | tier 2+ | S |
| 5 | Stars and shards + save v2 with migration [D4] | level select | S–M |
| 6 | Paged level select (10 tiers) + unlock rule [D7] | 50 levels | S–M |
| 7 | Per-level overrides: block cap, start energy, regen on/off, Create/beam switches | 14, 32, 47, 48 | S |
| 8 | Bug fixes: BUG-04, 06, 08; redesign of tutorial levels 3–5 (BUG-01/02/03/05/07) | tutorial | S |
| 9 | Parried shots damage destructibles and crystals [D2] | tier 7 | S |
| 10 | **Pressure plate + gate** (plate weighs loose bodies the way the scale does; gate is a sliding solid, optional close delay) [D9] | tier 8 | M |
| 11 | **Rope** (a destructible segment chain holding a crate, or nothing; cutting any segment drops it) [D9] | tier 9 | S–M |
| 12 | **Crystal switch** (`disintegrate()` toggles linked gates; also hit by parried shots) [D9] | tier 9 | S |
| 13 | Health reset per level, potions removed from levels [D10] | all | S |
| 14 | Retire enemy-gated doors from puzzle levels (code kept) [D1] | all | S |

**New art, as nice-to-haves for the designers:**

| Asset | Needed by | Notes |
|---|---|---|
| Pressure plate (up / down) | tier 8 | 16×4 or 32×4 |
| Gate (closed / opening / open) | tier 8 | 16×48, slides vertically |
| Rope segment, anchor, hook | tier 9 | segments must read as cuttable |
| Crystal switch (off / lit) | tier 9 | |
| Shard collectible + star icons (empty / full) | [D4] | |
| Budget pip icon for the HUD | tier 2+ | matches the HUD frame style |
| Restart button (touch) | [D5] | joins the touch-UI work (N1) |
| Level-select tier page and level tile | §5 | 10 tier headers |
| Tier tile variants (for example moss, iron, crystal) | visual progression | optional. One recolour of `tileset_stone` per tier pair would do. |
| Lob cannon (mortar) variant | 28 | optional. Today it's the same cannon with gravity on. |

---

## 9. Decisions for you

| # | Decision | Recommendation |
|---|---|---|
| D1 | Enemies in the 50 levels? | **Remove them.** Cannons are the only hostile, and the enemy code stays in the sandbox. |
| D2 | Keep cannons and parry, with parried shots damaging what they hit? | **Yes** |
| D3 | Resource limit | **Optional per-level Create budget**, plus occasional cap and ability switches |
| D4 | Par and stars | **3 stars:** finish / at or under par Creates / shard (in ~10 levels). No time stars. |
| D5 | In-level instant restart | **Yes** (reverses the sandbox comment's rule) |
| D6 | Level format | **One `.lvl` text file per level, built at runtime, with a catalogue** |
| D7 | Unlock rule | **Next tier opens at 4 of 5 done** |
| D8 | Level 3 hidden room (BUG-07) | **Make it enterable, with a shard inside** |
| D9 | New pieces for tiers 8–9: plate + gate, rope, crystal | **Approve all three.** Without them, levels 36–45 get redesigned from the existing kit, with more repetition. |
| D10 | Health | **Reset each level, no potions** |
| D11 | The 50-level list in §4 | Approve as is, or mark levels to change |
| D12 | Tutorial order (levels 1–5 as in §4) | Approve. It teaches one idea per room, in the order the verbs arrive. |

---

## 10. Build log

### Checkpoint 1: foundation and tutorial (2026-11-26)

**Built:** code changes 1–8 and 13–14 from §8, and levels 1–5. Nothing is committed.

| Piece | Where |
|---|---|
| `.lvl` format, parser | `scripts/level_data.gd` |
| Runtime builder (reuses `Level`'s painter, fence, bounds) | `scripts/puzzle_level.gd`, `scenes/puzzle_level.tscn` |
| Catalogue (play order) | `levels/catalogue.cfg`, `levels/data/*.lvl` |
| Save v2, records, stars, unlock rule, restart, no health carry | `scripts/game_flow.gd` |
| Create budget, block cap, start energy, regen, ability switches, terminal velocity (BUG-06) | `scripts/player.gd` |
| Budget pips, restart button, Disintegrate icon only lit while the beam is really out (BUG-08) | `scripts/hud.gd`, `scripts/budget_pips.gd` |
| Death/victory deadzone holds for Enter and Space too (BUG-04) | `scripts/death_screen.gd`, `scripts/victory_screen.gd` |
| Shard (third star) | `scripts/shard.gd`, `scenes/shard.tscn` |
| Paged level select (one page per tier, stars) | `scripts/level_select.gd` |
| Replay suite (real input) | `devtools/qa_levels.tscn` |
| Static checks (barrier, wedge, rim, uniqueness, difficulty) | `devtools/check_levels.tscn` |
| Level screenshots | `devtools/level_shots.tscn` → `level_shots/` |

**Changes to the plan made while building:**
- **Level 4** no longer has "push a crate into a pit". Pushed into a pit, the crate ends against the near wall with the player on the wrong side of it to push it on, so it can't work. The crate lesson is now "push it to the foot of a wall and climb it". The stack lesson became cutting the cracked ledge that holds two crates over a pan. The crate start is also four tiles from the wall: `check_levels` showed that from closer, the player could jump from the crate where it stood to the wall top without pushing it at all.
- **Level 4's scale** gets a 48 px weighing column (a new `load_height` scale parameter), because the default 96 px column also weighed the crates resting on the ledge above the pan.
- **Level 5's** parry lesson funds the climb itself: it starts with 25 energy and no regen, so it takes two parries to afford the two blocks.
- **The unlock rule** is as written under §5.
- **The level 3 secret** is beside the route rather than past the door (§7, BUG-07).
- **The old five scenes** stay on disk as test fixtures (`GameFlow.LEGACY_LEVELS`), because `test_gameplay`, `qa_tutorial` and `qa_probes` assert mechanics against their exact layouts. They are no longer reachable in play.

### Placeholder art (for the designers, when the user decides)

| Piece | Placeholder now | Used by |
|---|---|---|
| Shard | cyan diamond drawn in code (`shard.gd`) | levels with a secret (level 3 so far) |
| Stars | *(replaced)* the level select now uses `star.png`, `shard.png` and the rest of FX & UI Designer's nine sprites | level select |
| Budget pip | 5×5 amber/grey squares drawn in code (`budget_pips.gd`) | HUD, levels with a budget |
| Restart button | a plain themed "R" button | HUD |
| Pressure plate | a 12×3 amber slab on a dark 16×1 base, drawn in code (`pressure_plate.gd`); pressed, it flattens to a 12×1 strip | levels 36–40 |
| Gate | a dark 16-wide panel with three grey bars and amber top and bottom edges, drawn in code (`gate.gd`); open, a faint amber outline | levels 36–40 |
| Rope | a tan 2 px cord in 4 px links with a dark 6×2 anchor plate, drawn in code (`rope.gd`); cut, a frayed 2×4 stub stays on the anchor | levels 41, 44, 45, 46, 47, 48, 50 |
| Crystal | a purple five-sided gem on a dark socket, drawn in code (`crystal.gd`); dark (muted purple) or lit (bright, with a white glint) | levels 42, 43, 45, 47, 48, 50 |
| Ability switch | none needed: the HUD hides the switched-off ability's icon | levels 47, 48 |

**Checkpoint 1 results:**
- `qa_levels`: 5 of 5 replayed to the exit with real input, each at par (1, 5, 0, 0 and 2 Creates). Level 3's replay also picks up its shard.
- `check_levels`: 0 failures, 0 warnings.
  - Every level fails the walk-only reach test, so none can be skipped.
  - Level 4's pans have no wedge gaps and can be boarded with 32 px over the rim.
  - The most similar pair of maps is 54% (the limit is 80%).
  - The difficulty scores are 5, 10, 14, 8 and 13; the tier 1 average is 10.0.
- **Existing suites, all at the baseline:**
  - `check_project`: 0 failures
  - `test_gameplay`: 0 failures
  - `qa_tutorial`: 35 pass
  - `qa_sandbox`: 24 pass
  - `qa_probes`: 16 CLEAR
- **Suite edits:** `test_gameplay`, `qa_metrics` and `qa_shots` now read `GameFlow.LEGACY_LEVELS`. One `qa_tutorial` assertion now counts the exit it walked into, rather than reading `GameFlow.current`, because the level the exit loads shares the old level's coordinates.
- **Not run:** `qa_runner`, which needs an autoload added to `project.godot` and isn't in the baseline set.


### Checkpoint 2: tier 2, "Builder" (levels 6–10)

**Built:** levels 6–10 (`levels/data/06_*` to `10_*`), added to the catalogue. No new game code was needed. Tool changes:
- `check_levels` signatures are run-length encoded (`throw*4 wait_energy throw`), so two Create-only levels with different shapes no longer read as duplicates.
- A hint line without a `col,row` is now reported as a parse error instead of crashing the parser.
- `qa_levels` prints the aim frame and x position of every throw.

**Changes to the plan:**
- **Level 6** has two pits (9 and 7 wide), not one, and par 8. With one pit it scored below tier 1, and the "build at the pool's pace" lesson needs more than one refill to land.
- **Level 9 "Long Throw" became "One Shot".** A long throw at the edge of range is always shortened by sticking a block to the near edge first and throwing from there (the trick level 2 teaches). So "you can only reach it with a high arc" could not be made true without walling off the near edge. Its pit is also identical to level 2's pit B. "One Shot" keeps the precision idea: a budget of one block and a single aim frame that works (`angles = 1`, confirmed by the replay; the probe also suggested frame 0, but the real replay puts that one a row too low).
- **Level 10** drops the mid-cliff lip. The hanging wall alone gives the zigzag the plan described.

**Results:**
- **`qa_levels`:** 10 of 10 replayed to the exit at par. Tier 2 used 8, 3, 6, 1 and 5 Creates.
- **`check_levels`:** 0 failures, 0 warnings.
  - All 10 levels fail the walk-only reach test, so none can be skipped.
  - Tier 2 has no scales, so the wedge and rim lints don't apply.
  - The closest pair of maps is 61% similar (levels 1 and 7, limit 80%).
- **Difficulty scores for tier 2:** 14, 10, 13, 8 and 11, for an average of 11.2 against tier 1's 10.0.

**Found while building (not fixed, not in this tier's scope):** a created block freezes one deferred physics step after its first contact (`created_block.gd`, `_on_body_entered` → `_land.call_deferred`). A fast throw can therefore travel one more cell before it snaps, and freeze floating, touching nothing. The level 6 replay showed this: one exact stance put an edge throw at (16, 8) with (15, 8) empty. No level relies on it. Because blocks can sometimes land a cell further than they should, a player might beat par in a bridging level. Worth a separate fix: snap to the contact point, not to where the block is one frame later.


### Checkpoint 3: the floating-block fix, and tier 3, "Make and Unmake" (levels 11–15)

**Floating-block fix (`scripts/created_block.gd`):**
- **The test came first.** `qa_levels` now starts with a regressions section. Its first case replays level 6's stance through real input: three bridge blocks, the player at x=232, aim frame 27. It asserts that the frozen block touches something. Before the fix it failed: the block froze at (16, 8) touching nothing.
- **Cause.** The block spawns a few pixels inside the end of the bridge, physics pushes it out, and the contact is only reported once it is clear. Recording the position at contact (tried first) wasn't enough, because the contact itself is late.
- **Fix.** `_land()` now snaps through a new `_settle_cell()`, which picks the nearest cell to the contact point that is free and shares a face with terrain or a landed block. Plain rounding is still tried first, so a normal landing doesn't change. The block now freezes at (15, 8), and the regression passes.
- **It changed one level.** Level 8's old solution only worked because of the bug. Its first left-wall anchor sat beside the doorway, where there is no wall, held up by the drift. The zigzag now starts one row higher, still 6 blocks at par. No other level changed.

**Changes to the plan:**
- **13 "Burn the Bridge" was replaced by "Island Hatch".** Every layout tried had an equally cheap route that never needs the bridge cut:
  - beam the target before building;
  - jump into the opening from a lip;
  - walk off the end of the bridge.
  
  A free, unlimited beam makes "you must unmake your own bridge" impossible to force without new code. "Island Hatch" forces both hands: you can't reach the island without blocks, or get in without cutting.
- **14 "Short Memory" was replaced by "Carve".** With a free beam, the block cap's automatic removal of old blocks is always matched by simply beaming the block, so the cap never decides anything in a level. "Carve" uses the beam's "first cell in line" rule as the puzzle.
- **11** uses a window rather than a lattice. With a lattice, a one-tile hole through it lets the beam reach the seal from the floor.
- **12** uses its cracked traps as the "don't cut the ledge you need" idea.

**Results:**
- **`qa_levels`:** the regression passes, and all 15 levels replay to the exit at par. Tier 3 used 3, 0, 5, 0 and 4 Creates.
- **`check_levels`:** 0 failures, 0 warnings.
  - All 15 levels fail the walk-only reach test, so none can be skipped.
  - The closest pair of maps is 61% similar (levels 1 and 7, unchanged; limit 80%).
  - All 15 idea tags are unique.
- **Difficulty scores for tier 3:** 14, 11, 17, 14 and 19, for an average of 15.0 against tier 2's 11.2.
- **A note on Carve's barrier line:** it says "the beam alone is not enough" because that check models beaming *every* cracked cell away. Carve is solved by beaming only some of them.


### Checkpoint 4: tier 4, "Crates" (levels 16–20)

**What crates actually do,** found while building. These decided the designs:
- **Pushed off a ledge,** a crate falls straight down against the face it left, with the player landing on the far side of it. So a crate pushed into a pit can never be pushed on across it, which rules out "push a crate into a pit to cross" (the old 16).
- **Pits under a low ceiling can be escaped** unless they are three deep: inside the pit there is more headroom than outside. A one-wide gap can be hopped even under a ceiling two tall.
- **A "half step" under a low ceiling can't exist.** No single ceiling height stops a 32px jump but allows two 16px hops (the crate, then the step). This rules out "crates as stairs where blocks can't go, under a low roof".
- **Crates snag on the seam between two separate bodies,** such as a tilemap cell and a cracked wall. Pushed onto a row of cracked tiles they stop dead, so in level 19 the crate is pushed along stone and cracked tiles are only where it should fall.
- **A crate slides straight over a hole exactly its own width.** Level 19's hole is two tiles wide.

**Changes to the plan:**
- **16 "Crate Bridge" was replaced by "Crate and Block",** following the first finding.
- **18 "Push Order"** keeps its name but not its sokoban corridor. Pushing in a two-tall corridor fails on the second and third findings. The push-order idea is now about stacking: one crate has to be under the other before the cut.
- **19** cuts a hole and pushes the crate into it, rather than cutting under a crate already standing on cracked tiles.
- **20** drops the low-roof crate stair (third finding).
- **All five levels have two to four rooms.** With one idea per room, crate levels score below tier 3: a push is one step, and budgets are small. So each level pairs its crate idea with a pit and a gate.

**Tool changes:**
- `check_levels`' jump model now caps a jump to a one-tile hop under a ceiling two tall. Before this, it claimed corridors could be jumped across that can't be. All 15 earlier levels still pass the skip check.
- `qa_levels -- v` prints crate positions after every step.

**Determinism:** the tier 4 replays were run four times in separate processes. All four logs, every step's player position, energy and crate cells, are byte-identical, and all pass. No flakiness was seen.

**Results:**
- **`qa_levels`:** the floating-block regression passes, and all 20 levels replay to the exit at par. Tier 4 used 1, 1, 2, 1 and 2 Creates.
- **`check_levels`:** 0 failures, 0 warnings.
  - All 20 levels fail the walk-only reach test, so none can be skipped.
  - The closest pair of maps is 63% similar (levels 1 and 16; limit 80%).
  - All 20 idea tags are unique.
- **Difficulty scores for tier 4:** 16, 19, 19, 17 and 17, for an average of 17.6 against tier 3's 15.0.


### Checkpoint 5: tier 5, "Weight" (levels 21–25)

**New code (small):**
- **`span` scale parameter** (`puzzle_level.gd`): how far each pan sits from the post (64 in the scene). At 64 the other pan is out of throwing range, which was half of BUG-05. At 48 a pan can be loaded by a throw from the post or the other pan. Levels 21 and 25 use 48.
- **`check_levels` pan lints:**
  - The wedge lint now checks every pan position in 2 px steps, not just the three end positions; a part-loaded scale rests in between.
  - The lints and the reach model read `span`.
- **`qa_levels -- v`** prints each scale's load (`L2/R1`) after every step. On failure it lists the player's blocks, showing whether each is frozen or loose.

**What the scale does that the designs had to respect** (the BUG-01/02/03/05 family):
- **Boarding.** A pan's rim top is 39 px above the floor it rises from, exactly a jump's apex, so a pan boarded from beside it at the same height fails. That is BUG-02. Every pan here is boarded from a step or post at least 16 px higher than the rim, or dropped into from above. The rim lint confirms it, and every boarding is a real jump in the replay.
- **Wedges.** Every pan is flush (0 px) against the ledge or wall beside it, or at least a tile clear. The lint checks this at every position for all 14 pans.
- **Loading.** Pans are loaded by cutting crates down from above, or by throwing blocks from close and above. A flat throw from a raised pan either clips that pan's own rim or overshoots the next pan, so level 25 uses a high lob (aim frame 6). Beaming down out of a pan always hits its own rim, because the hand is only about 5 px above it. So level 23's crates sit in your own pan, cut level with you.
- **Loose blocks in a pan don't collide with the player** (their mask is terrain and landed blocks only). Two blocks that overshot a pan settled in the gap beside it and walled the player in. Every level is laid out so the thrown blocks land inside the pan, and the player doesn't drop onto loose blocks. **Worth a follow-up:** in-pan blocks probably should collide with the player.
- **Unweighting.** The player only weighs on a pan while standing on it, so jumping out of a balanced pan lifts it. Level 23's exit is a hop *up* from the pan at rest, so the rising pan helps rather than hurts.
- **Pits under pans** are one tile deep wherever the travel allows. That's enough for the pan, and a player who walks into one can hop out (two-deep pits under a resting pan trapped the player).

**Changes to the plan:**
- **21** loads with thrown blocks instead of crates. Level 4 already teaches cutting crates into a pan, and "energy as weight" is what the scale was built for.
- **22 "Hold It There" was replaced by "Seesaw".** Holding a raised pan with a wedged block needs the block to sit just under the pan's raised height in its own column. With the 16 px grid and the pan's 3 px floor offset, the block either stops it well short of raised or overlaps it. A free beam also always undoes the alternative. "Seesaw" keeps the "weigh the far side first" idea from the plan's level 24 instead.
- **23** puts the crates you remove in your own pan (the beam-out-of-a-pan finding).
- **24** keeps "your weight is the counterweight" as "the weight must outweigh you": the far pan is the bridge you stand on.

**Determinism:** the tier 5 replays were run four times in separate processes. All four logs are byte-identical, including every step's player position, crate cells and scale loads, and all pass. No flakiness was seen.

**Results:**
- **`qa_levels`:** the regression passes, and all 25 levels replay at par. Tier 5 used 3, 1, 1, 2 and 2 Creates.
- **`check_levels`:** 0 failures, 0 warnings.
  - The wedge lint passes for all 14 pans at every position, and every pan is boardable (rim lint).
  - The closest pair of maps is 69% similar (levels 21 and 24; limit 80%).
  - All 25 idea tags are unique.
- **Difficulty scores for tier 5:** 19, 17, 20, 20 and 18, for an average of 18.8 against tier 4's 17.6.
- **A note on the rim lint:** it reports the best boarding margin over all positions and nearby surfaces, so it is generous. The strict check is the replay, which boards every pan the solution uses with a real jump.


### Checkpoints 6–8: tiers 6, 7 and 8 (levels 26–40), built in one run (2026-11-28)

These three tiers were built without a review stop, on the "review every 20 levels" cadence. Every tier passed its own checks before the next began.

**New code:**
- **Parried shots break things (tier 7, plan item 9).** `projectile.gd` marks a shot `parried` for good once it is turned around. A parried shot that hits anything with `disintegrate()` that isn't an enemy deals `PARRIED_BREAK` (60): enough for a cracked wall or a crate. Cannons still take ordinary, parry-boosted damage (×1.5), so one parried 100 shot kills a 60 hp cannon.
- **Cannon `hp` parameter** (`N1 hp=600`): a cannon a level needs to keep can be made too tough to break by accident. Level 5 now uses it. Its cannon is the one you parry for energy, and one parried shot would otherwise have destroyed it and soft-locked the level.
- **Tilemap physics quadrant 128** (`puzzle_level.tscn`). With the default 16 the ground was split into separate bodies every 256 px, and a pushed crate snagged on the seam at x=256 (level 30). After the change all levels were replayed again, three runs each, identical.
- **Pressure plate and gate (tier 8, plan item 10)**: `pressure_plate.gd` and `gate.gd`, created by `puzzle_level.gd` from the map.
  - **The map:** `P` is a plate on the floor below that cell. `|` marks gate cells, and each vertical run of them is one gate. Both are numbered in reading order: plates by cell, gates by top cell.
  - **Parameters:** `P1 gate=2 need=1 hold=0`. `gate` names the gates the plate drives (`1,2` for several, default: the gate with the plate's own number). `need` is the weight that presses it. `hold` is how many seconds its gates stay open after the weight comes off.
  - **What has weight:** the plate weighs exactly what the scale weighs: the player standing on the floor, a crate, a loose block. A frozen block is terrain and weighs nothing. A scale pan that comes down on the plate presses it fully.
  - **The plate isn't solid,** so a crate slides onto it like any floor.
  - **Gates:** a gate is terrain while shut, so it stops the player, crates, blocks, shots and the beam. It opens when any of its plates is active, and closes when none is, but never onto a body in the doorway. That's the scale pans' no-crush rule (BUG-01 family), for the same reason.
  - **Checks:** `check_levels` treats a gate as solid in both reach tests, so no level can be walked past one. `qa_levels -- v` prints each plate's weight (`Plate1(1*)`, where `*` means active) and each gate's state.
- **Replay verbs:** `wait_fired NODE [S]`, `parry_until F NODE [now]` and `guard_to C`. `_beam` now reports the player's death rather than "still stands".
- **Regressions:** a new `qa_levels -- reg` check (`_regression_gate`) uses level 36 with its cannon stopped. It checks three things: the player's own weight opens the gate, a gate whose plate is released stays open while the player stands in it, and it shuts once the doorway is clear.

**Changes to the plan:**
- **27 Cover as You Go:** advancing behind cover is done by leapfrogging blocks thrown ahead.
- **28 Mortar:** "a roof under a ledge" became a lid over a one-wide well.
  - A roof needs exact control of where shells land, and every plug-the-gap version was flaky.
  - The well's cracked floor is two tiles deep, so you have to stand under the lid while you dig.
- **30 Crossfire:** the crate is pushed as a moving shield, as planned. This is the level that found the quadrant-seam snag.
- **33 "Bank Shot" was replaced by "Shield Up"** (same tier).
  - A narrow band of parry angles into a high diagonal target can't be told apart from a miss. The verb would be "try angles until one works".
  - Guard had no level of its own yet. "Shield Up" is a stream too dense to parry, walked through at guard speed. Unguarded, the walk kills.
- **34 Turn the Gun:** a dense floor stream from a cannon out of beam range. You parry a slow cannon's shot down into it from the ledge.
- **35 Duel:** you drop into a corridor between two cannons that fire alternately, and parry each one's shot into the other.
- **36–38** were built as planned, each paired with modules. 38's gate holds 4.1 s, and the replay needs at least 3.75 s.
- **37 Terrain Weighs Nothing:** the scale's pan hangs over the plate, so the "loose weight" the plate needs is a block in that pan. A block thrown at the plate itself sets and does nothing.
- **39 "Pan on a Plate" was replaced by "Outweigh"** (same tier).
  - "Load the scale from the far side of the gate" needs a throw over or through the gate wall. A lob rises at most about 34 px (two tiles), so it can't clear a wall.
  - A window doesn't work either: a 16 px block can't pass a one-tile window, and any gap a block fits through also fits the 10×20 player.
  - "Outweigh" keeps "the lowered pan presses the plate". The far pan holds a crate behind the gate wall where the beam can't reach, so one block in the near pan only balances it, and it takes two.
- **40 Interlock** puts the cannon on the clifftop where you'd land, so it has to die. Its shutter hangs in mid-air across the line of fire, above the walking route, and you parry from a perch while the crate holds the shutter's plate. The exit's plate is the dead end at the cliff's foot, where the crate is also the step up.
  - **Order matters:** a crate put on the exit plate first never comes back.
  - **And the shortcuts don't work:** your own weight on the shutter plate leaves you out of the line of fire, and a thrown block on it weighs nothing.
- **Scores:** levels from tier 6 on pair their idea with module rooms (crate step, pit, cracked gate, parry tunnel), as tiers 4–5 did, to keep each tier's average above the last.

**Bugs found and fixed:**
- **Crate snag at x=256** (tilemap quadrant seam): fixed with quadrant size 128.
- **Level 5 soft-lock:** with parry damage, its energy cannon could be destroyed by a parry. Fixed with `hp=600`.
- **Stray parried shots:** a parried shot that misses flies on and breaks whatever cracked wall is down the line. In 31, 36 and 38 the cracked gate after the cannon is laid out (or cut top-first) so this can't strand the player.
- **A buried cannon muzzle** (level 32): when the muzzle sits inside a wall, the cannon's shot spawns inside it. The cannon was moved onto a pedestal.
- **The jump under a gate wall is capped by its ceiling:** a scale post right behind a gate couldn't be jumped (level 39). The gate wall was moved off the post.

**Determinism:** each tier's replays ran three times in separate processes. The pass/fail summaries were identical every time.

**Results (after tier 8):**
- **`qa_levels`:** 42 of 42 pass (40 levels, each at par, plus 2 regressions).
- **`check_levels`:** 0 failures, 0 warnings.
  - All 40 idea tags are unique.
  - The closest pair of maps is 27 and 39 at 78% (limit 80%).
- **Suites at baseline:** `check_project` 0 failures, `test_gameplay` 0, `qa_tutorial` 35 pass, `qa_sandbox` 24 pass, `qa_probes` 16 CLEAR.
- **Difficulty:**
  - Tier 6: 23, 20, 20, 22, 25 (average 22.0)
  - Tier 7: 23, 32, 20, 25, 27 (average 25.4)
  - Tier 8: 28, 24, 28, 22, 33 (average 27.0)
- **Screenshots:** `level_shots/` has every level from 00 to 40.

### Checkpoints 9–10: tiers 9 and 10 (levels 41–50) and the new level select, built in one run (2026-12-05)

Built without a review stop (the every-20 rule); each tier passed its own checks before the next began.

**New code:**
- **Rope (`rope.gd`, map `R`)**: an anchor with a rope of 16 px segments down to a crate (`K` below it), held frozen until a segment is cut by the beam or a parried shot. Frozen, the crate weighs nothing to plates and pans.
- **Crystal switch (`crystal.gd`, map `X`)**: the beam or a parried shot flips it; it drives gates like a plate. `invert=true` makes its gates follow "dark"; `once=true` makes the first flip final (42, 43, 45, 47, 50 use it for the mistake that sticks).
- **Ability switches**: header `beam = false` / `create = false` turn an ability off for the level (47, 48). The HUD already hid a disabled ability's icon.
- **Level select**, built from `blender/project-alpha/level-select/SPEC.md` (see below).
- **GameFlow**: `LEVEL_BUDGET` (the header's `budget`, -1 for no limit), `has_par_star(i)` (done, and best ≤ par; a level with no par gives it for finishing; an unknown best from a v1 save doesn't) and `has_shard_found(i)`.
- **Input actions** `ui_tier_prev` (Q, PageUp, LB) and `ui_tier_next` (E, PageDown, RB).
- **Suites**: `qa_levels -- reg` gains `_regression_crystal_rope` (a plain crystal flips twice, a `once` crystal stays lit; a hanging crate doesn't press its plate, a cut one does). New `devtools/qa_level_select` (74 checks) and `devtools/level_select_shots` (windowed pictures). The legacy `qa_runner` reads the new level select instead of the old button list.

**Changes to the plan:**
- **41 Cut the Rope** was re-laid: the first layout was 81% like 36 (limit 80%).
- **42 Spark** dropped "shield the wrong crystal with a block". A block in front of the crystal also blocks the right line. The wrong crystal is a `once` crystal on the straight line instead, and the right one is reached at an angle.
- **43 Long Spark**: the crystal opens a floor plug into a lower corridor, rather than a gate in the hall.
- **44 Special Delivery**: one rope crate and one block instead of two ropes. The second rope added nothing but length.
- **46 Less Is More**: one hidden stone step behind a cracked face, rather than a whole room to carve. Every bigger carve had a walk-around.
- **47 No Beam**: the rope sits on the climb, and both the rope and the crystal are hit by parried shots.
- **48 No Hands**: a crate climb replaces the notch bridge, which needed a block.
- **49 Clockwork**: two ceiling cannons and a held plate, without a scale. The scale added a second clock nobody could read.

**Bugs found and fixed:**
- **A rope cut by a parried shot didn't drop its crate.** The cut happens inside a physics callback, where a body's `freeze` can't change. `rope.cut()` now defers it.
- **A crystal masked by a nearer stone corner.** The beam stops at the first collision, and the crystal's box is inset, so a corner 2 px nearer wins. Levels keep the cell in front of a crystal open.
- **No UI sounds exist**, so the level select's "deny" sound for a locked tile is left out; the tile shakes instead.

**Level select** (FX & UI Designer's spec, approved):
- One tier at a time: ten tabs, a header, five tiles and a details panel, all drawn on the 480×270 canvas at the spec's positions.
- **Keyboard:** arrows, Q/E or PageUp/PageDown, Enter, Esc. **Gamepad:** D-pad or left stick, LB/RB, A, B. Godot's built-in `ui_accept`/`ui_cancel` carry no gamepad buttons, so A and B are read in the level select itself.
- **Mouse:** hover focuses, a click starts (or shakes a locked tile), the wheel over the tiles changes tier; tabs, arrows, PLAY, GO TO and Back are clickable. **Touch:** the first tap focuses, a second tap starts; a swipe of 24 px over the tiles changes tier; the hint line hides.
- Two fits the spec doesn't cover: a tier or level name too wide for its space drops from 16 px to 8 px, and the GO TO button grows to the left for a long tier name ("GO TO MAKE AND UNMAKE").
- **Sprites:** the nine from `level-select/v001/` imported with `import_art.py` (dry run first), listed in `assets/handmade.txt`. Running `pixelforge.py` afterwards changed no file.

**Determinism:** all 50 levels plus 3 regressions replayed three times in separate processes, identical each time.

**Results (after tier 10):**
- **`qa_levels`:** 53 of 53 pass (50 levels, each at par, plus 3 regressions).
- **`check_levels`:** 0 failures, 0 warnings. All 50 idea tags are unique. The closest pair of maps is still 27 and 39 at 78%.
- **Suites:** `check_project` 0 failures, `test_gameplay` 0, `qa_tutorial` 35 pass, `qa_sandbox` 24 pass, `qa_probes` 16 CLEAR, `qa_level_select` 74 pass.
- **Difficulty:**
  - Tier 9: 31, 24, 28, 24, 35 (average 28.4)
  - Tier 10: 28, 32, 28, 29, 41 (average 31.6)
  - All tier averages: 10.0, 11.2, 15.0, 17.6, 18.8, 22.0, 25.4, 27.0, 28.4, 31.6.
- **Screenshots:** `level_shots/` has every level from 00 to 50, and `select_part_done`, `select_locked_tier`, `select_locked_long_name` and `select_fresh_save`.

### Fix pass: The Tester's level report (2026-12-05)

Every finding in `tester/TEST_REPORT_LEVELS.md` was addressed. Each bug got a regression in `qa_levels` (or the new `qa_controls`) that failed before its fix.

**Level changes:**
- **L5 Under Fire:** the cannon's shots live 4.5 s (`life=4.5`), so they reach the parry hint and the ledge wall.
- **L7 Three Blocks:** first hint now says a bridge would need five and the pit can be used any way; the tester's pit-anchor-plus-stack route is accepted as an equal answer at par 3.
- **L19 Drop Zone:** a stone at (22, 7) stops the shelf run, and the slot is three wide (columns 20–22), so the crate must be dropped; beaming the hole open no longer skips it.
- **L21 Counterweight:** solution throws are now 16, 14, 15 (pan rims can no longer be stood on, so two blocks are not enough).
- **L24 Heavier Than You:** map unchanged; the rim and rider rules close the one-block skip.
- **L25 Two Scales:** a wall at column 22 (rows 9–12) between the scales, so scale 2 can only be loaded from scale 1's raised pan.
- **L32 Borrowed Energy:** the gun fires every 1.4 s (was 1.0), so the jumps across its line have about 0.7 s of room instead of 0.3.
- **L33 Shield Up:** the cannon fires heavy shots (`heavy=1`: darker, larger, cannot be parried, only blocked). The hint says so.
- **L34 Turn the Gun:** the hint adds "send them down from the very lip".
- **L38 Closing Time:** gate hold 5.10 s (was 4.10; 4.70 after the first pass). The tester's best line reaches the gate at 4.27 s, so that leaves 0.83 s of slack.
- **L40 Interlock:** each gate and its plate or crystal show matching coloured pips.
- **L49 Clockwork:** gate hold 3.4 s (was 2.8).
- **Parry window:** 0.22 s (was 0.18) everywhere; the `window` header of the twelve 0.18 levels says 0.22.
- **Pars and budgets:** unchanged for all 50 levels.

**Rules added to the game:** created blocks in flight are not scale load; a player who stood on a pan still weighs on it while hopping; pan rims cannot be stood on (you slide off); a crate square on a pressed plate needs a 0.6 s held push to leave it; a pushed crate rides over a 1–2 px floor seam; the beam is stopped by terrain along its centre line only; a refused Create says why; a level that can no longer be finished shows a "Lost" banner; Esc / Start leaves a puzzle level for the level select; full gamepad bindings (A and B are now in `ui_accept`/`ui_cancel`, so the level select no longer reads them itself).

**Results (after the fix pass):**
- **`qa_levels`:** 61 of 61 pass, which is all 50 levels at par plus 11 regressions. The regressions include 14 skip routes for L19, L21, L24, L25 and L33, and none of them gets through. Three separate runs gave identical output and took 15.6, 16.2 and 15.8 s. Launched without `--fixed-fps`, it now relaunches itself with that flag instead of playing in real time.
- **`check_levels`:** 0 failures and 0 warnings. The tier averages are unchanged: 10.0, 11.2, 15.0, 17.6, 18.8, 22.0, 25.4, 27.0, 28.4, 31.6. The closest pair of maps is still 27 and 39, at 78%.
- **Suites:**
  - `check_project`: 0 failures
  - `test_gameplay`: 0 failures
  - `qa_tutorial`: 35 pass
  - `qa_sandbox`: 24 pass
  - `qa_probes`: 16 CLEAR
  - `qa_level_select`: 74 pass
  - `qa_controls` (new): 27 pass

**Recheck follow-up (2026-12-05):**
- **Pan rims:** the rim check now asks the physics space what is under the feet on every frame. The old check used slide collisions, which only report the floor on the frame you land. Standing on rim shapes alone slides you into the tray at 3 px a frame, which is faster than walking against a wall pushes back, and blocks jumping. The new `qa_levels` regression `rim` plays the tester's `rc_rim.gd` inputs (direction held, full-height jumps) on L21, L24 and L25 with one block short of par. It failed on all three before the fix.
- **Steep throw from a ledge lip:** the block now settles only on the side it was thrown towards. If that side has nothing to rest against, it is let go once to fall that way, nudged away from the player. A down-right throw at frames 25–31 used to settle behind the player on L24.
- **L40 pips:** now 4 px with a dark outline (were 2 px).
- **L50:** the long jump past the middle post is kept as a fair failure. See the fix-pass report.
- **Results:**
  - `qa_levels`: 62 of 62, three identical runs.
  - `check_levels`: 0 failures, 0 warnings; tier curve unchanged.
  - Suites unchanged: 35, 24, 16 CLEAR, 74, 27.

**Recheck round 3 (2026-12-05):**
- **Pan bounce (L24, L25 one block under par):** a jump from a pan that is still sinking now starts with the speed it would have from the pan's resting height (`player._launch_velocity()`, using `BalanceScale.sink_remaining()`). An early second jump can no longer use the height the pan is about to lose. Jumps from still ground, still pans and rising pans are unchanged. New regression `pan bounce` (12 bounces, k = 0–12 frames, L24 and L25).
- **Rim hole (L25, jump 2 frames after re-landing on a rim):** the rim check now reads the feet the same frame (pans in a 10.6 px band, other ground in 9.0 px), so a re-landing is never a frame stale. The `rim` regression gained 7 late-jump timings.
- **L24 tray throw:** a block thrown down off a ledge lip that brushes the ledge face with a pan below slides past the face instead of freezing to it. The second block now goes in at aims 25–28 (was 25 only). Elsewhere blocks still freeze on contact. Solution: `throw 30, wait 1.2, throw 26` (centre of the window).
- **L21 pan throws:** solution now throws block 2 at 13 from x=408 (window 11–13) and block 3 at 13 from x=416 (`walk_to 25.5`, window 11–15). The old 14/15 sat on the edges of split windows. New regression `par margins` throws every aim in each window.
- **Pars and budgets:** unchanged.
- **Results:** `qa_levels` 64 of 64, three identical runs; `check_levels` 0 failures, 0 warnings, tier curve unchanged; suites 35, 24, 16 CLEAR, 74, 27, `check_project` and `test_gameplay` 0 failures.
