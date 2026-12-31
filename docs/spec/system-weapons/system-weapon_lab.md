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


## 9. Panel layout (user, 2026-12-29; new layout from Figma, user, 2026-12-30)

Design: Figma file "UI", page "Weapon Lab" (4 frames).

The lab uses the environment of the game, `data/space_environment.tres` (also in `Main.tscn`). Glow is the same in both.

- **Right panel:** Save and Reset, then three tabs. **Weapons**: weapon, modules, weapon values. **Projectiles**: projectile, its effects, its triggers and results (§12), its values. **Effects**: §10.
- **Left block:** the stats, then **Kill target**, then **Lab settings** (target, supply, automatic run). Kill target and Lab settings are closed at the start. They open and close.
- **Kill target (user, 2026-12-30):** a damage type, a ship size (`small`, `medium`, `large`) and a button. The target goes away and the death explosion of `../system-vfx/system-effects.md` §6 plays at its place, through the same function as in the game. The scale is the mean `explosion` scale of the ship classes of that size. The target is back after `kill_hide_s` (`data/weapon_lab.tres`). It is a look at the effect only: no damage, no numbers.
- The weapon button opens a side drawer with search and filters for tier, type and hardpoint size.
- Each section is a box. Its arrow is on the right: up when open, down when closed.
- A value change builds new targets and a new weapon. It does not build the panel again.
- A reticle of 4 hairs (`ui/SpreadReticle.gd`) shows the weapon spread at the aim point, with the spread in degrees. Pellet spread is not in it.
- **Save** writes every file with an edit since the last Save or Reset, also files that the panel does not show now. **Reset** loads the same files again from disk.

## 10. Effects tab (user, 2026-12-30)

Edits the effects of the loaded projectile (`../system-vfx/system-effects.md` §4 Overrides).

- **Effects of this projectile:** one row per slot: muzzle flash, body, trail, beam, the effect on impact per surface, and effects of other triggers. A click selects the row.
- **Override on this projectile:** the effect (from the composite drawer) and the slot values.
- **Timeline (user, 2026-12-30):** one block per layer of the effect. The atom name, its times, a bar on a shared time axis, and the timing (delay, stop, offset, scale) always show. The stop time shows only for a sustained layer; a beam, a body and a streak have only the scale. A dim bar to the right edge runs until stop.
- **Tuning:** a closed section in each layer: the atom values as this layer plays them, the attractor, and the atom values. Its header counts the values that the layer changes. An edit makes an override on the layer.
- **Source:** each value names its level: `atom`, `effect` or `projectile`. `default`: no level sets it. A click on `effect ×` or `projectile ×` removes that override. A layer value that the projectile overrides is read-only until then.
- **Shared data:** a warning names the use of a shared effect (number of projectiles and ships, default of a surface) and of a shared atom (number of effects). A trigger that serves more than one surface also has a warning.
- **Body and streak (user, 2026-12-30):** the slot shows length, width, colours and scale (a body of an arc: only the colours). When the chosen composite has
  no layer that shows in that place, a warning says so. A layer that does not show there has the note `not used here`. The view of a composite without a
  projectile (§11) says that a weapon must fire it: PLAY does not show it.
- **All working fields** of an atom are here. A field that does nothing in this place is hidden (for example the end size of a sustained light). Curves and gradients have a small editor: click to add a point, drag to move it, right click to remove it, double click to set its colour (gradient). A particle layer can have an attractor (on / off and its values). `material` is a list of the shared effect materials.
- An edit shows on the next shot.

`--shots` saves a picture of each tab, of the drawer, and of each death explosion at several times (`death_<family>_<size>_<ms>.png`). It also edits a slot and an atom, fires, and resets them. `test/EffectDataCheck.tscn` (headless) checks the joined values.

## 11. Composites (user, 2026-12-30)

The user can edit each composite in the lab, also those that no projectile uses (death, impact, ship, warp).

- **ALL COMPOSITES** at the top of the Effects tab opens a drawer like the weapon drawer: search, and a filter for the first word of
  the id. A click opens that composite in the tab. **BACK TO PROJECTILE** goes back to the slots of the projectile.
- **Play:** fires the composite without a weapon. `at`: `target` (the side of the target that faces the ship, as a hit) or `point`
  (an empty place between the ship and the target). `direction`: `forward` or `up`. **Loop** plays it again when it ends. A sustained
  composite runs until **STOP**. An edit shows at the next play; a sustained one starts again at once.
- **Layers:** in the timeline each layer has up, down, duplicate and remove. The list `atom` changes its atom. The overrides that
  the new atom does not have go away; the material and the attractor go away with another kind of atom. **ADD LAYER** adds one with
  the atom of the list next to it. These controls are in both views.
- **New, Duplicate, Delete:** a new id has only `a-z`, `0-9` and `_`, and is not in use. A copy has its own layers and overrides, and shares the atoms.
  Delete first shows a warning with the names of all users, and asks again. It does not change the users.
- **Used by N:** a warning with names shows above the timeline before the first edit: projectile slots, projectile defaults, surfaces, ships, ship
  deaths, and files in `gameplay/`, `data/` and `content/sites/` that hold the id.
- **Save and Reset:** as for other data. The registry of the running lab has a new or deleted composite at once; the files change at Save.
  A deleted folder goes to the system trash. Reset brings back what was not saved.
- The value levels and the atom member rules stay (`../system-vfx/system-effects.md` §3, §4).

## 12. Effects and triggers of a projectile (user, 2026-12-30)

The projectile owns its effect slots and its triggers. The user edits both in the Projectiles tab.

- **Effects of this projectile:** one box for each slot that this movement uses (muzzle flash, body, trail or beam): the composite and the
  slot values. They are the same fields as in the Effects tab (§10), also with the source and its reset.
- **Composite:** the button opens the drawer of §11. Its first row is `none` for a slot, and `default` for an `effect` result
  (`../system-vfx/system-effects.md` §6).
- **Triggers:** one box per trigger, with its condition, its surface or value, its results, and **REMOVE TRIGGER**. **ADD TRIGGER** adds
  an `impact` trigger on `any` surface without results.
- **Results:** one box per result, with its kind, the values of that kind, and **REMOVE RESULT**. **ADD RESULT** adds an `end` result. An `effect`
  result has the composite and the slot values. An `attach` result has a `cable` switch.
- **From the data classes:** the conditions, the kinds and the fields that show come from `ProjectileTrigger` and `ProjectileResult`. The lists
  of surfaces, damage types and projectiles come from `ContentRegistry`.
- **Another condition or kind:** values that it does not use go back to their default, so the file does not keep them. A condition that
  needs a value starts with 1.
- **Errors:** the text of `ProjectileDefinition.errors()` shows as a warning above the triggers. It does not stop Save.
- A trigger for one surface replaces the `any` triggers on that surface. A note says this.
- An edit shows on the next shot. **Save** writes added and removed triggers and results. **Reset** brings the file back.
- `sound` has no control: the project has no weapon sounds.

`test/WeaponLabEditCheck.tscn` (headless) presses these controls, reads a saved copy again, and checks Reset.

## 13. Library of projectiles and weapons (user, 2026-12-30)

The chain stays: a weapon loads a projectile, a projectile owns its effects. The list `projectile` holds only what the loaded weapon
takes. The drawers hold everything.

- **ALL PROJECTILES** in the Projectiles tab opens a drawer: search (name, id), and filters for movement, ammunition type and tier.
- **A picked projectile** is edited, and the lab loads a weapon that takes it: the loaded weapon when it can, else a weapon with this
  default projectile, else one with the same `ammo_type`. Weapons that are not test data come first.
- **No weapon takes it** (for example a fragment): it is still edited, with a note. The lab then fires the loaded projectile. The same
  is true when an edit of `ammo_type` takes it away from the loaded weapon. **LOAD A WEAPON FOR IT** shows when another weapon takes it.
- **Used by N:** weapons that take it, projectiles that spawn it, and files that hold its id. The delete warning also names the test scripts.
- **New, Duplicate, Delete** are at the bottom of the weapon drawer and of the projectile drawer, and work on the selected item. An id has `a-z`,
  `0-9`, `_` and `-`. The rules of Save, Reset, delete warning and trash are those of §11. The trash gets the whole folder, also a model in it;
  the warning names the weapons that use a file of that folder.
- **A new weapon** takes from the loaded one only what it needs to fire: type, size, fire mode, default projectile, ammunition type and the path of the model
  (shared, not copied). The rest is the default of the class.
- **A new projectile** takes the movement, the ammunition type and the end after a time of the loaded one. It keeps a copy of the `body` slot, so the shot can be seen. It has no damage and no other effects.
- **Duplicate** copies all values. Triggers, results and slots are own objects.
- **Not in the game yet:** each new or copied item has `test_data` on and price 0, because the faction loadout tables draw every weapon of a type
  and size that is not test data. The lab does not change a loadout table. To give the weapon to ships, switch `test_data` off.
- **What a weapon lacks:** a note in the Weapons tab names errors (`ContentRegistry.weapon_errors()`, no model) and, for test data, the
  empty values. A weapon with an error cannot fire: the lab shows no weapon until it is repaired.
- `type`, `size` and `default_projectile` of a weapon are pick lists.

Saved state: none.
