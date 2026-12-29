# Weapon lab

**Status: DRAFT, 2026-12-29. Not approved. Not built. Do not write code from this spec before the user approves it.**
Related: `system-weapon_data.md`, `system-projectile_data.md`. Same method as `test/AsteroidLab.tscn` (a settings panel with Save and Reset).

Items marked **(proposed)** are Claude's choices. The user has not confirmed them.

## 1. Goal

Test and balance weapons fast. The user plays with a weapon. Claude reads the automatic table and writes balance reports.

The new weapon and projectile data is built first, then the lab **(proposed)**. The data fields are typed `@export` fields, not a `stats` dictionary, so the panel shows them without code per field **(proposed)**.

## 2. Scene (`test/WeaponLab.tscn`)

- The weapon is fixed at one point and aims. In play mode the user aims with the mouse.
- No enemy fire.
- Choose the weapon, projectile and modules.
- Change a value in the panel: the next shot uses it. Save or reset.

The lab uses the game's own weapon, projectile and damage code, so that its numbers match the game **(proposed)**.

## 3. Target settings

| Setting | Content |
|---|---|
| surface | shield, hull, rock |
| size | |
| movement | still, straight line, circle (tests homing) |
| speed | |
| distance | |
| count | number of targets |

## 4. Energy and heat **(proposed)**

There is no ship, so the lab has its own energy supply and heat limit. Presets: one small, one medium and one large ship.

## 5. Numbers on screen **(proposed)**

Damage per second per surface, time to destroy the target, percentage of hits, energy and heat per second, time until the weapon stops.

## 6. Automatic run

- Runs without a window and aims by itself.
- Tests each weapon and projectile against a fixed set of targets and distances.
- Writes one CSV table **(proposed)**. Claude reads it to write balance reports.
- Same settings give the same result (fixed seed) **(proposed)**, so two reports compare.
- It aims ahead of a moving target. The table states the aim method **(proposed)**.

## 7. Open

- The fixed set of targets and distances for the automatic run.

Saved state: none.
