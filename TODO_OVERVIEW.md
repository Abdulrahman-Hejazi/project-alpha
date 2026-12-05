# project-alpha — everything still to do (overview)

Compiled 2026-11-20 from every source in the repo and the Blender asset spec.
This is an **overview**. `TODO.md` is still the detailed authority for game
work, and `../blender/project-alpha/ASSET_SPEC.md` is the authority for art.
Where this file and those disagree, they win.

> Why a separate file: the request was to save this as `TODO.md`, but that file
> already exists. It is the project's 1,700-line task record and has uncommitted
> edits, so overwriting it would have destroyed that history. Rename this file
> over it only if that is really what you want.

**Sources scanned:**
- `TODO.md`, `HANDOFF.md`, `game_design_doc.md`, `assets/ASSETS.md`
- every `.gd`, `.tscn`, `.py`, `.tres` and `.cfg` file (there are **no
  TODO/FIXME/HACK comments** in code; the only "TODO" mentions point back to
  `TODO.md`)
- `git status` on `feature/phase_2`
- the five test suites (all green as of today)
- `ASSET_SPEC.md`

**Priority:** **P1** = do next or it blocks other work · **P2** = this phase ·
**P3** = later or only if it comes up.

| Group | Items |
|---|---|
| Decisions needed from the user | 19 |
| Code / gameplay | 12 |
| Bugs, untested cases and stale docs | 6 |
| Art / assets | 43 Blender + 5 not yet designed + 2 non-Blender |
| Polish / nice-to-have | 5 |

---

## 1. Decisions needed from the user (19)

| # | Decision | Source | Pri |
|---|---|---|---|
| D1 | ~~How Blender art gets into the game.~~ **DONE 2026-11-20:** `assets/handmade.txt` manifest + `assets/tools/import_art.py` (see ASSETS.md). Was: `pixelforge.py` overwrites `assets/**.png` on every run. Options: (a) stop generating the files that have been replaced, (b) move hand-made art to a new folder and repoint the scenes, (c) deliver to `blender/project-alpha/<name>/export/` and copy the files in by hand | ASSET_SPEC §9 Q1; TODO.md:1191 | **P1** |
| D2 | **Should enemies move to 32×32** to match the player? They now read about 25% smaller than the player | ASSET_SPEC §9 Q9 | **P1** |
| D3 | **Commit and push `feature/phase_2`.** It is unpushed, and its working tree holds uncommitted work: the crate, the door hint, the player/enemy collision, the level 5 cannon, and the 32×32 player | `git status`; HANDOFF.md:11 | **P1** |
| D4 | **Touch control scheme for Android.** There is none yet; it's "Phase 2's central design problem" (drag-to-place vs. porting the keyboard controls) | TODO.md:983-989 | **P1** |
| D5 | Name the game. It gates the Android package name, which is permanent once published. Deferred until a store release | TODO.md:954; TODO.md:27 | P2 |
| D6 | Unlockable ability beyond the two hands: block sizes, Create making crates, or drop the requirement | TODO.md:1657; TODO.md:29 | P2 |
| D7 | Phone aspect ratio: `aspect="expand"` shows more world on 20:9 phones, which may reveal puzzle solutions | TODO.md:998 | P2 |
| D8 | Keep the balance (weight) mechanic? The sandbox has no balance to prototype weight puzzles with | TODO.md:864 | P2 |
| D9 | Per-level restart: TODO says "failure has to be cheap", but `sandbox_controls.gd` says levels must not get a free restart | TODO.md:229; scripts/sandbox_controls.gd:14 | P2 |
| D10 | Is the 40-colour palette fixed, or may Blender renders extend it? | ASSET_SPEC §9 Q3 | P2 |
| D11 | Redraw enemy art now, or wait? No puzzle level contains an enemy | ASSET_SPEC §9 Q2 | P2 |
| D12 | Should the left hand ever *make* crates? | TODO.md:119 | P3 |
| D13 | Should a created block that lands on a crate stay loose, the way one in a balance pan does? | TODO.md:950 | P3 |
| D14 | Breakable walls: should enemy and cannon fire break them? Should they fall when the floor goes? | TODO.md:461; TODO.md:506 | P3 |
| D15 | Health potions in levels: where, and how much they heal (only the sandbox has them) | TODO.md:42 (#14); TODO.md:335; TODO.md:1212 | P3 |
| D16 | Unused generated art (`created_floor`, `tileset_earth`, enemy aim arms, enemy jump/block poses): redraw or drop? | ASSET_SPEC §9 Q4 | P3 |
| D17 | Should the crate get damage stages (cracks) like the breakable wall? | ASSET_SPEC §9 Q5 | P3 |
| D18 | Textured buttons and panels, or keep the flat theme? | ASSET_SPEC §9 Q6 | P3 |
| D19 | Logo and icon: keep the current hand-made ones, or redesign? | ASSET_SPEC §9 Q7 | P3 |

## 2. Code / gameplay (12)

| # | Task | Source | Pri |
|---|---|---|---|
| C1 | **Build what comes after the tutorial:** a crate puzzle and one of the no-new-code puzzles, prototyped in the sandbox, to find out which is fun | TODO.md:48-56; TODO.md:177 | **P1** |
| C2 | ~~Wire the art pipeline~~ **DONE 2026-11-20** with D1; was: wire the pipeline chosen in D1, so Blender exports land in the game without `pixelforge.py` overwriting them | follows D1 | **P1** (after D1) |
| C3 | Implement touch controls for the scheme chosen in D4 | TODO.md:972; follows D4 | **P1** (after D4) |
| C4 | Android export preset and `.apk`: Android SDK, debug and release keystores (back up the release keystore!), ETC2 textures, package name | TODO.md:972-1002 | P2 (after D5, D4) |
| C5 | Make the Godot MIT licence notice reachable from inside the app; required for the `.apk` | TODO.md:999-1003 | P2 |
| C6 | Playtest and balance pass. `beam_dps = 70` and the energy numbers are guesses that nothing has been tested against | TODO.md:1235 (#2) | P2 |
| C7 | Put a balance in the sandbox so the next weight puzzle can be prototyped (if D8 = keep) | TODO.md:864 | P2 |
| C8 | If D2 = yes: move enemies to 32×32 (`enemy.tscn` offset, `size=` in pixelforge, health-bar height), keeping their 10×20 hitbox | ASSET_SPEC §9 Q9 | P2 |
| C9 | Thrown blocks pass through enemies (`collision_mask = 9`), so "drop a block on a melee enemy" doesn't work. It needs a wider mask plus damage on impact | TODO.md:214-227; scenes/created_block.tscn:11 | P3 |
| C10 | Block-size mechanic, the brainstorm's lead candidate (and a candidate for D6) | TODO.md:121 | P3 |
| C11 | A single balance table instead of numbers spread across level scenes and exports | TODO.md:1238-1240 | P3 |
| C12 | Enemy cover is opportunistic, not planned (they can back into dead ends) | TODO.md:1665 (#4) | P3 |

## 3. Bugs, untested cases and stale docs (6)

`TODO.md` records **no open defects**. Every bug found so far is fixed and tested.
What's left:

| # | Item | Source | Pri |
|---|---|---|---|
| B1 | **Untested:** creating straight down while standing on the floor should be refused with no energy spent. Add a test case | TODO.md:1473; TODO.md:1578 | P2 |
| B2 | **Stale doc:** the art-replacement entry still says 24×24 canvas, shoulder (16, 11) and "8-frame" arm overlays. The player is now 32×32, shoulder (21, 15), with 32-frame arms | TODO.md:1183-1189 | P2 |
| B3 | Stale doc: the stat pass still quotes 22/s regen (now 14/s) and "level 5 puts five enemies in one room" (level 5 is now a puzzle) | TODO.md:1244-1247 | P3 |
| B4 | Stale doc: the design doc still describes 8-directional aim (now 32) | game_design_doc.md:15-17 | P3 |
| B5 | `qa_tutorial` logs `ERROR: Can't take value from empty array.` The suite still passes and the error predates today's changes | devtools/qa_tutorial.gd (run log) | P3 |
| B6 | `qa_probes` logs `3 resources still in use at exit`. It predates today's changes | devtools/qa_probes.gd (run log) | P3 |

## 4. Art / assets

All 43 rows are **[Blender]** work for the Blender Designer session, as specced
in `ASSET_SPEC.md`. Sizes and layouts are in the spec. The player is now
**32×32** (frame offset (−16, −32), shoulder (21, 15), arm cells 24×24 in a
768×24 sheet).

### 4a. Must-have (25) — [Blender]
| # | Asset | Spec § | Pri |
|---|---|---|---|
| A1 | player-body (idle, run, jump, hurt, cast, block; 32×32) | 2.1 | **P1** |
| A2 | player-arm-create (32 × 24×24) | 2.2 | **P1** |
| A3 | player-arm-disintegrate (32 × 24×24) | 2.3 | **P1** |
| A4 | crate | 3.1 | P1 |
| A5 | created-block (form + wall) | 3.2 | P1 |
| A6 | breakable-wall (4 stages) | 3.4 | P1 |
| A7 | cannon | 3.5 | P1 |
| A8 | door | 3.7 | P1 |
| A9 | scale (post, pan, beam) | 3.8 | P1 |
| A10 | tileset-stone (4×4 bitmask) | 4.1 | P1 |
| A11 | bg-brick | 4.3 | P1 |
| A12 | transmute-circle | 5.1 | P2 |
| A13 | beam-core | 5.2 | P2 |
| A14 | beam-muzzle | 5.3 | P2 |
| A15 | beam-impact | 5.3 | P2 |
| A16 | debris | 5.4 | P2 |
| A17 | bullet | 6.1 | P2 |
| A18 | hud-bar-frame | 7.1 | P2 |
| A19 | hud-hp-fill | 7.2 | P2 |
| A20 | hud-energy-fill | 7.3 | P2 |
| A21 | hud-icon-create | 7.4 | P2 |
| A22 | hud-icon-disintegrate | 7.5 | P2 |
| A23 | pixel-font (really font-tool work rather than Blender; see TODO.md:1194) | 7.7 | P2 |
| A24 | game-logo (check D19 first) | 7.10 | P3 |
| A25 | app-icon (plus an Android launcher icon) | 7.11 | P3 |

### 4b. Nice-to-have (18) — [Blender]
| # | Asset | Spec § | Pri |
|---|---|---|---|
| A26 | enemy-human-melee | 2.4 | P3 (D2, D11) |
| A27 | enemy-human-ranged | 2.5 | P3 |
| A28 | enemy-mage-fire | 2.6 | P3 |
| A29 | enemy-mage-water | 2.7 | P3 |
| A30 | enemy-mage-earth | 2.8 | P3 |
| A31 | enemy-mage-wind | 2.9 | P3 |
| A32 | enemy-arm-overlays (nothing uses them) | 2.10 | P3 (D16) |
| A33 | created-floor (nothing uses it) | 3.3 | P3 (D16) |
| A34 | potion | 3.6 | P3 (D15) |
| A35 | tileset-earth (nothing uses it) | 4.2 | P3 (D16) |
| A36 | muzzle-flash | 6.2 | P3 |
| A37 | orb-fire | 6.3 | P3 |
| A38 | orb-water | 6.4 | P3 |
| A39 | orb-earth | 6.5 | P3 |
| A40 | orb-wind | 6.6 | P3 |
| A41 | enemy-hp-bar | 7.6 | P3 |
| A42 | ui-button (9-slice set) | 7.8 | P3 (D18) |
| A43 | menu-title-art | 7.9 | P3 |

### 4c. Not yet designed (5); these need a decision before any art
| # | Item | Source | Pri |
|---|---|---|---|
| N1 | Android touch-control UI (joystick or aim pad, hand buttons, guard, jump, pause) | ASSET_SPEC §8; follows D4 | P1 (after D4) |
| N2 | Boss art. There is no boss now, but the HUD keeps a boss bar | ASSET_SPEC §8; TODO.md:1172 | P3 |
| N3 | Unlockable-ability effects | ASSET_SPEC §8; follows D6 | P3 |
| N4 | Pause / settings screen (Esc goes straight back to the menu) | ASSET_SPEC §8 | P3 |
| N5 | Audio. There is none at all; this is not Blender work | TODO.md:1674 (#7) | P2 |

### 4d. Non-Blender asset work (2)
| # | Item | Source | Pri |
|---|---|---|---|
| X1 | Replace the generated 5×7 UI font (ASCII only, no kerning) | TODO.md:1194 (#6) | P2 |
| X2 | Sound effects and music (same as N5; needs a sound source or designer) | TODO.md:1674 | P2 |

## 5. Polish / nice-to-have (5)

| # | Item | Source | Pri |
|---|---|---|---|
| P1 | Front-page README with a pitch, a screenshot and the name. It waits on D5 | TODO.md:1095 (#9) | P3 |
| P2 | Refresh the README and `ASSETS.md` screenshots and `preview_all.png` once the real art lands | follows A1–A25 | P3 |
| P3 | Code-sign the Windows exe (SmartScreen warns; noted as not planned for the POC) | README.md "Download" | P3 |
| P4 | Melee enemies have one move. This was ruled deliberate; revisit only if a level needs more | TODO.md:1672 | P3 |
| P5 | Fold the 32×32-player numbers into `HANDOFF.md` at the next handoff | HANDOFF.md | P3 |

---

## Top 5 to do next
1. ~~**D1:** decide how Blender art lands in `assets/`.~~ Done 2026-11-20 (`import_art.py`).
2. **D3:** commit `feature/phase_2`. A lot of finished, tested work (crate, door, 32×32 player) exists only in the working tree.
3. **A1–A3:** the Blender session draws the 32×32 player body and the two 24×24-cell arms. Everything else is anchored to them.
4. **C1:** design the first post-tutorial puzzle levels (crate plus a no-new-code puzzle) in the sandbox.
5. **D4:** decide the touch-control scheme. It gates the Android build (C3, C4), the touch UI art (N1), and how puzzles are designed.
