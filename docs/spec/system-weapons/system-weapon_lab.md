# Weapon lab

**Status: APPROVED for build, 2026-12-29 (user). BUILT, phase 3 (2026-12-29, §7).**
Related: `system-weapon_data.md`, `system-projectile_data.md`. Same method as `test/AsteroidLab.tscn` (a settings panel with Save and Reset).

## 1. Goal

Test and balance weapons fast. The user plays with a weapon. Claude reads the automatic table and writes balance reports.

The new weapon and projectile data is built first, then the lab. The data fields are typed `@export` fields, not a `stats` dictionary, so the panel shows them without code per field.

## 2. Scene (`test/WeaponLab.tscn`)

- The weapon is fixed at one point and aims. In play mode the user aims with the mouse.
- No enemy fire.
- Choose the weapon, projectile and modules.
- Change a value in the panel: the next shot uses it. Save or reset.

The lab uses the game's own weapon, projectile and damage code, so that its numbers match the game.

## 3. Target settings

| Setting | Content |
|---|---|
| surface | shield, hull, rock |
| size | |
| movement | still, straight line, circle (tests homing) |
| speed | |
| distance | |
| count | number of targets |

## 4. Energy and heat

There is no ship, so the lab has its own energy supply and heat limit. Presets: one small, one medium and one large ship.

## 5. Numbers on screen

Damage per second per surface, time to destroy the target, percentage of hits, energy and heat per second, time until the weapon stops.

## 6. Automatic run

- Runs without a window and aims by itself.
- Tests each weapon and projectile against a fixed set of targets and distances.
- Writes one CSV table. Claude reads it to write balance reports.
- Same settings give the same result (fixed seed), so two reports compare.
- It aims ahead of a moving target. The table states the aim method.

## 7. Build rules (phase 3, 2026-12-29)

Code: `test/WeaponLab.tscn` (`WeaponLab.gd`, `WeaponLabRig.gd`, `WeaponLabPanel.gd`), `core/resources/WeaponLabConfig.gd`, `WeaponLabTarget.gd`, `WeaponLabSupply.gd`, `data/weapon_lab.tres`. These rules are Claude's choices. The user has not confirmed them.

- **Weapon mount:** a frozen `axum-fighter-1` with one hardpoint as a full turret. It has no shield. It draws only the `power_draw` of the weapon modules.
- **Targets:** a ball with the radius `size_m`. `shield` and `hull` are ships of another faction, so guidance and proximity work. `rock` is an asteroid with no ore. A target never dies. Forces hold its place, line or circle.
- **Supply:** `small` 160 power / 40 per second, `medium` 280 / 55, `large` 420 / 70. All three have the game's hardpoint heat values (100, 15 per second, 2 s).
- **Aim:** `lead_linear` for a `coast` or unguided `thrust` shot: the point where the shot meets a target that keeps its velocity. A circle target therefore gets an approximate lead. `direct` for a beam or a guided projectile. With more targets, the aim is on the first target that is not destroyed.
- **`single` fire mode:** the lab releases the trigger for one tick after each shot.
- **Ammunition:** the hold has no limit.
- **Numbers:** `dps` is all damage to all targets / the time with the trigger held. `time_to_destroy_s`: from the first trigger until each target took `target_hp` damage. Empty: not in this run. `hit_pct`: muzzle projectiles that hit a target, or that explode near a target, / muzzle projectiles. Each pellet counts. Spawned projectiles do not count, so `test_shell_cluster` can show 0 % with damage. The maximum is 100. `heat_per_s`: heat that the shots add. `time_to_stop_s` and `stop_reason`: the first `overheat`, `energy` or `magazine` stop.

## 8. Automatic run

`Godot --headless --fixed-fps 60 --path . res://test/WeaponLab.tscn -- --auto [--out <file>] [--only <weapon id part>]`

The table goes to `build/weapon_lab.csv`. Each case has a new instance and the seed `auto_seed`. It fires 15 s, then waits 8 s for the shots in flight. Supply: `auto_preset` (`small`). About 2 minutes.

Cases: each weapon with each compatible projectile, and with each single weapon module (default projectile), against each target of `auto_targets`:

| Target | Surface | Radius (m) | Movement | Distance (m) | Count |
|---|---|---|---|---|---|
| `hull_near` | hull | 15 | still | 200 | 1 |
| `shield_near` | shield | 15 | still | 200 | 1 |
| `rock_near` | rock | 15 | still | 200 | 1 |
| `hull_far` | hull | 15 | still | 600 | 1 |
| `hull_line` | hull | 15 | line, 100 m/s, 300 m long | 400 | 1 |
| `hull_circle` | hull | 15 | circle, 100 m/s, radius 100 m | 400 | 1 |
| `hull_group` | hull | 10 | still | 400 | 5 |

Each target has `target_hp` 500. A weapon whose range is less than the distance shows 0.

Saved state: none.

## 9. Panel layout (user, 2026-12-29)

- Two tabs: **Weapon** (weapon, projectile, modules, their values) and **Lab** (target, supply, automatic run). Save and Reset are above the tabs.
- The weapon button opens a side drawer with search and filters for tier and type.
- Each section is a box. Its arrow is on the right: up when open, down when closed.
- A value change builds new targets and a new weapon. It does not build the panel again.
