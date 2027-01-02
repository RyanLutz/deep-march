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

Design: Figma file "UI", page "Weapon Lab" (frames "6 New" to "9 New", user 2027-01-01).

The lab uses the environment of the game, `data/space_environment.tres` (also in `Main.tscn`). Glow is the same in both.

- **Left panel: what the lab fires.** The weapon button and the projectile button, the modules of the weapon, the stats, **Kill target**,
  **Lab settings** (with its own Save and Reset) and **EFFECTS LAB** (§11). Kill target and Lab settings are closed at the start.
- **Right panel: the editors.** Two tabs, **Weapons** and **Projectiles** (a flat row, an accent line below the open one). Each tab edits
  the selected item of the left panel: its name, **Save** and **Reset**, **New**, **Duplicate** and **Delete** (§13), its values. The
  Projectiles tab also has the effects (§10) and the triggers (§12). A change of tab does not change what fires.
- **Save and Reset work on one item:** the selected weapon with its fitted modules, or the selected projectile, and the deletes of that
  kind. An edit of another item stays until that item is selected and saved.
- The weapon button and the projectile button open a side drawer beside the left panel. The weapon drawer has search and filters for
  tier, type and hardpoint size. The projectile drawer lists only what the loaded weapon takes, with search and filters for movement,
  ammunition type and tier.
- **Test weapon** (first row of the weapon drawer): lab only, no file, not in game lists. It takes each projectile and fires once per
  second, with no spread, heat, energy, magazine or modules. For a beam, **beam** chooses `pulse` (damage per shot) or `held` (damage per second).
- **Kill target (user, 2026-12-30):** a damage type, a ship size (`small`, `medium`, `large`) and a button. The target goes away and the death explosion of `../system-vfx/system-effects.md` §6 plays at its place, through the same function as in the game. The scale is the mean `explosion` scale of the ship classes of that size. The target is back after `kill_hide_s` (`data/weapon_lab.tres`). It is a look at the effect only: no damage, no numbers.
- Each section is a box. Its header has an icon button: `expand_more` when closed, `expand_less` when open. A section that can be removed
  has a `delete` icon button before it (`../system-ui/system-ui_design.md`, "Expandable, deletable entry").
- **Form rows (user 2027-01-01):** label (takes the rest), field (one width in the whole panel), and in effect slots a last column of one
  width for the source or the icon button. Number fields have no arrows (type, wheel or drag), so each field box has the same edges.
- A value change builds new targets and a new weapon. It does not build the panel again.
- A reticle of 4 hairs (`ui/SpreadReticle.gd`) shows the weapon spread at the aim point, with the spread in degrees. Pellet spread is not in it.

## 10. Effect slots of a projectile (user, 2026-12-30; Effects tab removed, user, 2026-12-31)

The Projectiles tab edits the slots of the loaded projectile (`../system-vfx/system-effects.md` §4 Overrides). The composites
themselves are edited in the effects lab (`../system-vfx/system-effects_lab.md`).

- **Slot:** the composite (from the composite drawer: search, and a filter for the first word of the id) and the slot values. A slot that is off (no composite and no default) shows only the composite button. A beam is the exception: it draws without a composite (user 2027-01-01).
- **Open in effects lab:** the `open_in_new` icon button beside the composite button.
- **Source:** each value names its level: `atom`, `effect` or `projectile`. `default`: no level sets it. An own value shows the word `projectile` with the reset icon; a click removes that override.
- **Body and streak (user, 2026-12-30):** the slot shows length, width, colors and scale (a body of an arc: only the colors). When the chosen composite has
  no layer that shows in that place, a warning says so.
- A field that does nothing in this place is hidden. A color opens the popover of the effects lab (`system-effects_lab.md` §5).
- An edit shows on the next shot.

`--shots` saves a picture of each tab, of the drawers, and of each death explosion at several times (`death_<family>_<size>_<ms>.png`). `test/EffectDataCheck.tscn` (headless) checks the joined values.

## 11. Effects lab and changed files (user, 2026-12-31)

- **EFFECTS LAB** at the bottom of the left panel starts the effects lab. Both labs can be open at the same time.
- A composite, weapon or projectile that changes on disk is loaded again. When this lab has an edit of the same file, Save does not write it: the user
  chooses. Rules: `../system-vfx/system-effects_lab.md` §6.
- **Users of a composite:** projectile slots, projectile defaults, surfaces, ships, ship deaths, and files in `gameplay/`, `data/` and `content/sites/`
  that hold the id.

## 12. Effects and triggers of a projectile (user, 2026-12-30)

The projectile owns its effect slots and its triggers. The user edits both in the Projectiles tab.

- **Effects of this projectile:** one box for each slot that this movement uses (muzzle flash, body, trail or beam): the composite and the
  slot values (§10), with the source and its reset.
- **Composite:** the button opens the composite drawer (§10). Its first row is `none` for a slot, and `default` for an `effect` result
  (`../system-vfx/system-effects.md` §6).
- **Triggers:** one box per trigger, with its condition, its surface or value, its results, and a delete icon in its header. **ADD TRIGGER** adds
  an `impact` trigger on `any` surface without results.
- **Results:** one box per result, with its kind, the values of that kind, and a delete icon in its header. **ADD RESULT** adds an `end` result. An `effect`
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

The chain stays: a weapon loads a projectile, a projectile owns its effects. The projectile drawer holds only what the loaded weapon
takes; the test weapon (§9) takes everything.

- **A projectile that the loaded weapon does not take** (a new copy, or an edit of `ammo_type`): the lab loads a weapon that takes it
  (a weapon with this default projectile first, else one with the same `ammo_type`, weapons that are not test data first). When no
  weapon takes it (for example a fragment), the lab loads the test weapon.
- **Used by N:** weapons that take it, projectiles that spawn it, and files that hold its id. The delete warning also names the test scripts.
- **New, Duplicate, Delete** are in the Weapons and Projectiles tabs, and work on the selected item. An id has `a-z`,
  `0-9`, `_` and `-`. A delete warning names all users and asks again; it does not change them. The files change at Save, and a deleted folder goes to the system trash. Reset brings back what was not saved. The trash gets the whole folder, also a model in it;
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
