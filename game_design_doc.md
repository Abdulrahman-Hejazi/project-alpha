# Alchemist RPG — POC Game Design Document

## Overview
A 2D side-view action RPG about a mage who fights using two alchemical hand abilities inspired by *Fullmetal Alchemist*-style transmutation circles: one hand **creates**, the other **disintegrates**. The player battles both normal humans (melee/gun users) and elemental mage enemies while unlocking new abilities as they level up. Story and end goal (e.g. gathering artifacts) are not finalized yet — this POC focuses on proving the core combat/ability loop.

**Engine:** Godot
**Perspective:** 2D, side-view
**Scope:** Proof of Concept — 5 levels, core mechanics only (no full story, inventory, or artifact systems yet)

---

## Core Mechanics

### General Input Model
- Both hands aim using an **8-directional system**: horizontal, vertical, and diagonal.
- Aim direction is derived from movement/directional input at the moment an ability is triggered.

### Left Hand — Create
- **Trigger type:** Press (instant trigger, not held)
- **Effect:** Spawns a wall/floor object at the hand, then **throws it** in the aimed direction as a physics object (gravity-affected, arcs depending on angle).
- **On landing/impact:** The object becomes **permanent** terrain (wall or floor), usable for cover, platforming, or blocking enemy paths/projectiles.
- **Design considerations for later tuning:**
  - Since objects are permanent, unlimited creation could break level design (staircase-over-obstacle cheese, screen clutter). **Decided: resource cost.** Create spends from a regenerating *transmute energy* pool (100 max, 25/block, +22/s), so blocks stay permanent and uncapped while the *rate* is limited. A simultaneous-object cap survives only as a performance ceiling, far above what the pool allows. Staircase cheese is answered separately by a per-level ceiling and camera bound rather than by the limiter.
  - Thrown objects need collision detection with existing level geometry so they land cleanly rather than clipping or landing at awkward angles.

### Right Hand — Disintegrate
- **Trigger type:** Hold (continuous, not a discrete strike)
- **Effect:** Fires a **continuous beam (laser-like, hitscan)** from the hand in the aimed direction while the button is held.
- **On contact:** Destroys/damages anything flagged as damageable or destructible — enemies, projectiles, obstacles, or created walls/floors.
- **Releasing the button:** Stops the beam immediately.
- **Aiming:** Uses the same 8-directional system as Create (horizontal/vertical/diagonal).

### Design Asymmetry (intentional)
| | Create (Left Hand) | Disintegrate (Right Hand) |
|---|---|---|
| Trigger | Press (instant) | Hold (continuous) |
| Behavior | Physics object, thrown, gravity-affected | Instant beam, hitscan, no travel time |
| Result | Permanent terrain | Destroys damageable/destructible targets |
| Theme | Making | Unmaking |

---

## Enemy Types

### Normal Humans
- **Melee** — rush/close-distance attack patterns, tests player's ability to use Create for cover or block their approach.
- **Gunner** — ranged attacks; tests using Disintegrate to counter/clear incoming projectiles or using Create for cover.

### Mage Enemies (Elementals)
- Ranged, elemental-themed casters (fire/water/earth/wind-style, specifics TBD).
- Designed to pressure the player at range, encouraging defensive use of Create (walls/cover) while closing distance to use Disintegrate effectively.

---

## Level Structure (POC — 5 Levels)

1. **Tutorial / First Fight** — Introduce Create (cover/platform usage) against a single melee human enemy.
2. **Gunners** — Introduce Disintegrate as a counter to ranged attacks from gun-wielding humans.
3. **Mixed Squad** — Melee + gunner enemies together; player must combine both abilities under pressure.
4. **First Mage Enemy** — Single elemental mage; ranged elemental attacks, terrain-based tactical fight using Create for cover/positioning.
5. **Boss Level** — Combined mage + human squad encounter; tests the full kit built up across the POC.

---

## Progression
- Player levels up and unlocks new circle-based abilities over the course of the game (specific ability list TBD — not yet finalized beyond the core Create/Disintegrate pair).
- POC should prove at least one unlockable ability beyond the base two hands to validate the progression hook feels satisfying.

---

## Godot Node Structure (Suggested Starting Point)

```
Player (CharacterBody2D)
├── AnimatedSprite2D
├── LeftHandCreate (Node2D or Marker2D — spawn point for thrown objects)
├── RightHandDisintegrate (Node2D + RayCast2D or Line2D for beam)
├── CollisionShape2D

Enemies/
├── HumanMelee (CharacterBody2D)
├── HumanGunner (CharacterBody2D)
├── ElementalMage (CharacterBody2D)

CreatedObjects/
├── ThrownWall (RigidBody2D → becomes StaticBody2D or freezes on landing)
├── ThrownFloor (RigidBody2D → becomes StaticBody2D or freezes on landing)
```

### Implementation Notes
- **Disintegrate beam:** Use `RayCast2D` (or a small set of raycasts, one per active direction) from the hand position, enabled while the button is held. On hit, check if the target is in a "destructible" group or has a `take_damage()` / `disintegrate()` method, then apply the effect. Pair with a `Line2D` or stretched sprite for the visual beam, synced to raycast length.
- **Create throw:** Use `RigidBody2D` with an impulse/velocity applied in the aimed direction at spawn. On collision with solid geometry, convert to a static/frozen state so it behaves as permanent terrain (e.g. switch to `StaticBody2D` or freeze the `RigidBody2D`).
- **8-directional aiming:** Read input via `Input.get_vector()` or manual 8-way checks, snap to the nearest of 8 directions at the moment of trigger (Create) or continuously while held (Disintegrate).

---

## Decided Since

- **Limiter for Create** — resource cost (transmute energy). See §Left Hand above.
- **Elemental mage attack patterns** — fire: three-round burst down one line.
  Water: a three-shot fan released at once. Earth: one heavy lobbed boulder that
  arcs over cover. Wind: paired fast darts. Implemented as `Enemy.PATTERNS`,
  keyed by shot type.
- **First-pass stats** — player 100 HP, beam 70 DPS over 190px. Melee human 45 HP /
  12 dmg, gunner 40 HP / 8 dmg, mages 60-80 HP, boss 280 HP. Tuned so a gunner
  takes ~0.6s of sustained beam and the boss ~4s. Still a first pass, not balanced
  against a real playtest.
- **Death handling** — the death screen offers *Retry level* or *Back to menu*. The
  level is the unit you replay; no checkpoints.

## Open Questions / Not Yet Decided
- Full story and overarching goal (artifact-gathering theme mentioned but not finalized).
- Specific unlockable ability list and leveling curve. The POC still proves only
  the base two hands — the doc's "at least one unlockable ability" is not built.
- Whether the elemental roster stays at four, and how elements map to levels beyond
  the POC's five.

## Superseded by the build (2026-10-11)

This document records decisions as they were taken, so the text above is left as
written rather than edited to match the code. Where the build has since moved,
the change is recorded here instead. `TODO.md` carries the reasoning in full.

- **8-directional aiming is now 32-directional.** Three places above specify 8
  (Create, Disintegrate, and the implementation note about snapping "to the
  nearest of 8 directions"). The step is 11.25°. The reason is Disintegrate:
  at the 190px beam range an 8-way step skipped roughly 145px of arc between
  adjacent angles, so targets sat in the gaps the player could not aim into.
  Create gained less, because a landed block snaps to the 16px grid regardless.

- **Transmute energy regen is 14/s, not +22/s.** The decision above — resource
  cost over cooldown or object cap — stands, and so do the pool size (100) and
  the per-block cost (25). Only the refill rate moved, to make the pace after
  the opening burst of four a real constraint: ~1.8s a block rather than 1.1s.

- **A third hand ability exists: Block.** Not in this document at all. Holding
  the guard slows movement and occupies both hands; a hit inside the first
  0.18s is a perfect block, which takes no damage, refunds transmute energy and
  parries an incoming shot back along the player's aim. It is the third answer
  to enemy fire alongside this doc's two (wall it off, or dodge).

- **The project is turning toward a physics puzzle game on mobile.** The
  five-level combat structure above is Phase 1 and is built. Phase 2 reframes
  combat as one obstacle among several, adds cannons (fixed emplacements that
  fire on a clock) and health potions, and targets Android. That direction is
  not a decision this document took, and it is recorded in `TODO.md`.

- **The level structure above is gone** (2026-10-20). Tutorial / Gunners /
  Mixed Squad / First Mage / Boss were five encounters behind sealed doors. The
  five levels are a puzzle tutorial now, with no enemies in them at all: First
  Steps, The Ditch, Unmake, Down, The Long Way, one idea each. The exits are
  not gated on clearing anything, because there is nothing to clear - what
  stands between the player and the door is the route.

  This is the first thing in the build to follow the Phase 2 reframe all the
  way through rather than alongside it. The gating mechanism, the enemy
  archetypes and the boss bar all still work and are still tested; they are
  waiting for the levels that come after the tutorial.

- **Secrets exist** (2026-10-20). Level 3 has a room behind a breakable wall,
  past its exit, greyed out until the wall comes down. Nothing in this document
  anticipates optional content — the structure above is five rooms you walk
  through in order — and it is the first thing in the game that rewards
  curiosity rather than solving.

- **There is a machine in the game now** (2026-10-20). A balance: two trays on
  an arm, in level 5. Nothing in this document anticipates one — the world here
  is terrain you make and unmake, and a balance asks a different question about
  a created block, which is what it *weighs*. Four blocks in one tray lift the
  player standing in the other.

  It also puts the first dent in the rule that a created block freezes into
  terrain on impact: in a tray it stays an object, because terrain cannot be
  weighed or carried. That is a narrower version of the loose-crate proposal
  recorded in `TODO.md`, taken only as far as this one machine needed.

- **A level is a drawing, not a list of rectangles** (2026-10-20). The
  implementation note above describes levels as data expanded at load. The five
  tutorial levels carry their own tiles in the scene instead, so a level can be
  opened and read in the editor. `solid_rects` still works, and is still what
  the sandbox uses.
