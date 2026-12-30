# Weapon data

**Status: APPROVED for build, 2026-12-29 (user). §2 BUILT, phase 1 (2026-12-29). §3 and §4 BUILT, phase 2 (2026-12-29, §4b).**
Parent: `system-weapons_and_projectiles.md`. Related: `../system-loadout/`, `system-guided_missiles.md`.

Items marked are Claude's choices. The user has not confirmed them.

## 1. Scope

A weapon controls how and when a shot starts. A projectile controls everything after that. This draft defines the weapon data and the weapon module data. Projectile data: `system-projectile_data.md`.

One general, data-driven system extends `WeaponDefinition`, `ModuleDefinition` and the two projectile pools. It does not add a second system. A new weapon or module is a data file.

Hardpoints stay as in the parent spec (§5), with built-in turrets that hold many hardpoints. A weapon has one muzzle. Rotating barrels are animation only. A multi-barrel cannon is a turret with several hardpoints.

## 2. Weapon data

A weapon has a `type` (user, 2026-12-29; see Weapon types). The projectile still sets what a shot does.

### 2.1 Identity

| Field | Type | Required | Content |
|---|---|---|---|
| `id` | String | yes | The only name in code. Equal to the folder name. Replaces `weapon_id`. |
| `display_name` | String | yes | |
| `description` | String | yes | |
| `faction` | faction id | no | No faction: any shop can sell it. |
| `tier` | int | yes | Code never reads a tier from a name or an id. |
| `type` | weapon type id | yes | What the weapon is (see Weapon types). |
| `size` | size name | yes | A hardpoint size name (see Hardpoint sizes). |
| `model` | file | yes | |
| `icon` | file | yes | |

### 2.2 Ship fit

| Field | Type | Required | Content |
|---|---|---|---|
| `mass` | number | yes | Adds to the ship mass. |
| `price` | number | yes | |
| `volume` | number | yes | Cargo hold space. Its own number, not derived from `size`. |

A weapon has no constant energy draw and no `power_draw`.

### 2.3 Firing

| Field | Type | Content |
|---|---|---|
| `fire_mode` | `single`, `automatic`, `burst`, `continuous` | `continuous` is a beam that stays on. |
| `fire_rate` | number | Shots per second. In burst mode, bursts per second. |
| `burst_count` | int | Burst mode only. |
| `burst_interval` | seconds | Between shots in a burst. |
| `charge_time` | seconds | Delay before the shot. A release before the end cancels the shot. On `automatic`, it applies once, before the first shot. |
| `partial_charge` | bool | On: a release before the end fires a weaker shot (see Charge). Off: it cancels. |
| `min_charge` | 0 to 1 | `partial_charge` only. A release below this share of `charge_time` cancels the shot. |
| `fire_duration` | seconds | `continuous` only. 0: the beam is on while the trigger is held. More: the beam is on for this time (see Charge). |

**Charge (user, 2026-12-29).** Any weapon can use these fields.
- At full charge the shot starts by itself. A beam with a `fire_duration` stays on for the full time, also after a release.
- A partial shot has the share `charge / charge_time`. The share multiplies the damage. It does not change the duration.
- The share also multiplies the energy and the heat of the shot (Claude's choice).
- A held beam (`fire_duration` 0) has no partial shot.
- A trigger that stays held charges again after the beam ends.
- Overheat, no energy, disabled weapons, a broken hardpoint or a projectile change stop the charge and the beam.
- The charge shows as a glow at the muzzle: `charge_glow` of the projectile. `weapon_charge_changed` gives it to clients.
- An AI ship holds the trigger until the charge ends, also when its aim leaves the target for a moment (`../system-ai/system-ai_behavior.md` §7).

### 2.4 Accuracy

| Field | Type | Content |
|---|---|---|
| `spread` | degrees | Angle of the first shot. |
| `spread_max` | degrees | Largest angle during continued fire. |
| `spread_per_shot` | degrees | Added by each shot. |
| `spread_recovery` | degrees per second | Return to `spread`. |

Aim speed is not weapon data. The hardpoint and turret set it.

### 2.5 Supply

| Field | Type | Content |
|---|---|---|
| `magazine_size` | int | 0: no magazine. |
| `refill_type` | `reload`, `recharge` | |
| `reload_time` | seconds | Fills the whole magazine. Also the time to change the projectile. All weapons set it. |
| `recharge_rate` | shots per second | `recharge` only. |

One shot uses one round. The pellet count is projectile data (`pellet_count`, `pellet_spread`).

Extra ammunition is in the cargo hold. The projectile states whether it uses ammunition (energy projectiles do not) and the hold space per round. With no ammunition in the hold, the weapon cannot refill. A weapon has no reserve of its own.

### 2.6 Cost per shot

| Field | Type | Content |
|---|---|---|
| `shot_power` | number | Energy from the capacitor per shot. `continuous`: per second. |
| `shot_heat` | number | Heat per shot. `continuous`: per second. |

The projectile has `power_multiplier` and `heat_multiplier`. Only the loaded projectile's multipliers apply, and a spawned projectile costs nothing.

### 2.7 Output

| Field | Type | Required | Content |
|---|---|---|---|
| `default_projectile` | projectile id | yes | |
| `ammo_type` | String | no | A detailed type with the bore, for example `shell_30mm`. Equal to the projectile's `ammo_type`. Empty: the weapon always uses its default projectile. |

The player can change to a compatible projectile in flight. The change takes `reload_time`. The loaded projectile is ship data per hardpoint, not weapon data. A laser has one beam for now.

Muzzle flash and fire sound are projectile data. So is speed.

### 2.8 Modules

The weapon type lists the module slots: `{id, type}`. All weapons of a type have the same slots. A slot has no size.

## 3. Weapon module data

| Field | Content |
|---|---|
| `id`, `display_name`, `description` | |
| `faction` | optional |
| `tier` | |
| `type` | Matches the slot `type`, for example barrel, magazine, cooling, trigger. |
| `mass` | Can be negative. |
| `price`, `volume` | |
| `power_draw` | Constant energy per second while on. Can be 0. |
| `changes` | List of `{value, operation, amount}`. |

- A change can touch any weapon value, also a text value. One module can have several changes, good and bad.
- Operations: `set`, `add`, `percent`. Order over all modules: `set`, `add`, `percent`.
- Modules change only at a station. A module can be switched off in flight; its changes then stop.

Example, a burst module: `set fire_mode = burst`, `set burst_count = 3`, `percent reload_time +25`.

## 4. Changes to the current game

- **Energy:** one supply. The core makes energy, the capacitor stores it, parts that are on draw a constant amount, shots take extra. The `fit_power` budget is removed. When the energy is empty, weapons cannot fire and modules stop. The user sees `fit_power` as an oversight.
- **Module size:** ship modules and ship module slots also lose `size` and use `tier`. The ship part restricts a module: a slot has a module type, and small ships have no parts with the slot types for large equipment.
- **Tractor beam:** not a weapon. It is a ship module that applies force to the selected target ship, with no cursor aim. The grapple stays a weapon.
- **Names:** `weapon_id` and `archetype` are removed. Ship loadouts need the new ids.
- **Beams:** a beam is a projectile that hits at once.

## 4a. Build rules (phase 1, 2026-12-29)

Code: `core/resources/WeaponDefinition.gd`, `gameplay/weapons/WeaponComponent.gd`.

- **`size` placeholder:** small 1, medium 2, large 3 (user, 2026-12-29), until the scale is defined. `Fit.size_number` is the only place with this map.
- **`single`:** one shot per press. **`continuous`:** one round per activation, when the projectile uses ammunition.
- **Magazine:** a new ship starts with a full one. It reloads when it is empty. At the end of the reload, rounds of a projectile with `uses_ammo` leave the hold. With `magazine_size` 0, each shot takes one round from the hold. AI ships use the same rule.
- **Change of projectile:** `request_ship_setting("projectile:<hardpoint id>", projectile id)`. The server checks the owner and the `ammo_type`. The loaded rounds go back to the hold when they fit, then `reload_time` runs. The same id is a manual reload.
- **A short crew** reloads slower, as for the fire rate.

## 4b. Build rules (phase 2, 2026-12-29)

Code: `gameplay/entities/Fit.gd` (`modded`, `weapon_module_slots`), `core/resources/ModuleDefinition.gd`, `Ship.has_power`.

- **Weapon module:** a `content/modules/<id>/module.tres` with `changes` (`[{value, operation, amount}]`). Its `category` is the module type of §3. It fits a weapon slot of the same type. Tier does not restrict a fit.
- **Changes:** `value` is a `WeaponDefinition` property name. `add` and `percent` need a number; `set` takes any value. Several `percent` changes of one value multiply. Whole-number values are rounded. The weapon file is not changed: the ship gets a changed copy.
- **Loadout:** `weapon_modules` is `{"<hardpoint id>/<slot id>": module id}`; `off` holds the same keys. The fit place is `wmod:<hardpoint id>/<slot id>`. A change or removal of the weapon moves its modules to storage.
- **In flight:** `request_ship_setting("wmod:<hardpoint id>/<slot id>", on)`. A smaller magazine returns the extra rounds to the hold.
- **Mass and draw:** a weapon module adds its `mass` (also negative) and, while on, its `power_draw` to the ship stats.
- **Test modules** (`test_data`, price 0): `test_burst_trigger`, `test_drum_magazine`, `test_light_barrel`. `test_railgun` and `test_burst_rifle` have the slots `barrel`, `trigger`, `magazine`.
- **Energy:** see `../system-loadout/system-loadout.md` §5.

## 5. Open

- Projectile data: see `system-projectile_data.md`.

## Hardpoint sizes (user, 2026-12-29)

Built 2026-12-29. The names are seen in game. OMF means ordnance mounting frame; the number is the mount diameter in cm. C4 to C0 are capital mounts, C0 the largest.

| Size | Mount diameter | Barrel limit from the mount centre (3 x diameter) | Before |
|---|---|---|---|
| OMF60 | 0.6 m | 1.8 m |  |
| OMF90 | 0.9 m | 2.7 m |  |
| OMF120 | 1.2 m | 3.6 m | small |
| OMF160 | 1.6 m | 4.8 m |  |
| OMF200 | 2 m | 6 m | medium |
| OMF250 | 2.5 m | 7.5 m |  |
| OMF320 | 3.2 m | 9.6 m | large |
| C4 | 4 m | 12 m |  |
| C3 | 5 m | 15 m |  |
| C2 | 6.4 m | 19.2 m |  |
| C1 | 8 m | 24 m |  |
| C0 | 10 m | 30 m |  |
| SX | set by each ship model | set by each ship model | |

SX is the spinal mount for super weapons: part of the hull, fixed (the ship aims), at most one per ship, only on the largest ships, never on a turret.

A hardpoint accepts only a weapon of its own size (user, 2026-12-29).

A turret is a ship part, custom modeled for its ship, that carries hardpoints (user, 2026-12-29). Its hardpoints use the sizes above. The turret has its own physical size, set by its model, not by this scale.

**Build (2026-12-29).**
- The list, the mount diameters, the barrel limit and the spinal name are data: `data/hardpoint_sizes.tres` (`HardpointSizeConfig`).
- A size name is in `WeaponDefinition.size`, in `part_stats.*.hardpoints` and at the end of the `HardpointEmpty_` name.
- LEGACY: models built before the scale end in `small`, `medium`, `large`. `ShipFactory` reads them as OMF120, OMF200, OMF320. The models are not rebuilt for this.
- `Fit.check` refuses another size with `wrong_size`. A part swap sends a weapon of another size to storage. `ShipFactory` does not mount one.
- **Default loadouts:** there is one default weapon per hardpoint id, but the mount size changes with the fitted part. `ShipFactory.resolve_loadout` takes a weapon of the mount size from the same `type`. It takes a weapon that needs no ammunition first, and never test data. No weapon: the mount is empty. A default loadout arms player-owned ships (new game, escorts, bought ships). An AI ship gets its weapons from the faction loadout table. The pulse lasers at OMF200 and OMF320 and the new electric grapple have the stats and price of the small ones (placeholder, to confirm).
- **SX:** `ShipFactory` refuses a second spinal mount, one that is not `fixed`, and one on a turret.
- The UI shows the size name on each mount and after each weapon name.

## Basic weapon set (user approved the table, 2026-12-29)

49 weapons: each cell of the approved size table has one data file and one grey-box model.

- **Source:** `assets/blender/weapons/make_weapons.py` writes the weapon files, projectile files and models. Change numbers there and run it again. Do not edit the generated files.
- **Scaling rule:** value = anchor x (mount diameter / anchor diameter) ^ exponent. Each type has its own anchor and exponents in the script. The anchors are the existing autocannons (OMF200, OMF320) and lasers (OMF120).
- **Ids:** `<type>-<size>`, for example `gun-omf60`. The weapons that existed before keep their ids.
- **Types:** see Weapon types. `autocannon-small` is a gun. `autocannon-medium` and `-large` are cannons.
- **Ammunition:** an `ammo_type` has the calibre or the size, for example `shell_30mm`, `torpedo_c4`. Lasers, bolt shooters and plasma use none.
- **Old autocannons:** their shells have an `ammo_type` but `uses_ammo` is off, so default ship loadouts keep firing. Open.
- **Rocket pod at OMF120:** `torpedo_launcher-small` (before: a single "Dumb Rocket").
- **Models:** the barrel is inside 3 x the mount diameter. The script stops if it is not.
- **Open:** no station screen sells ammunition yet. A new ammunition weapon fires one magazine, then needs rounds in the hold.

## Weapon types (user, 2026-12-29)

A type says what a weapon is. It is a data file: `content/weapon_types/<id>/type.tres` (`WeaponTypeDefinition`). `WeaponDefinition.type` names it. It replaces `family`. A hardpoint checks only the size.

| Field | Content |
|---|---|
| `id`, `display_name` | |
| `module_slots` | Slots of all weapons of the type. |
| `ammo_class` | First word of each `ammo_type`. Empty: no ammunition. |
| `utility` | Behaviour depends on the weapon (EMP, grapples, mining beam). A default loadout pins it. |
| `spawn_factions`, `spawn_places` | Placeholders for spawn rules. Empty: no limit. Nothing reads them yet. |
| `visual_notes` | Hints for the model. |

| Type | Ammo class | Module slots |
|---|---|---|
| `gun`, `cannon` | `shell` | barrel, trigger, magazine |
| `bolt` | | barrel, trigger, cooling |
| `plasma` | | barrel, cooling |
| `pulse_laser` | | trigger, cooling |
| `beam_laser`, `emp`, `mining_beam` | | cooling |
| `fusion_beam`, `solar_flare` | | barrel, cooling |
| `missile_rack` | `missile` | magazine |
| `rocket_pod` | `rocket` | trigger, magazine |
| `torpedo_tube` | `torpedo` | magazine |
| `grapple`, `electric_grapple` | | none |

The slot lists are Claude's choice. The user has not confirmed them.

## Fusion beam and solar flare (user approved, 2026-12-29)

Two weapon types of the Sol faction. The generator `make_weapons.py` writes them. All behaviour is data. No code names a type or a faction.

| Type | Sizes | Behaviour |
|---|---|---|
| `fusion_beam` | OMF320 to C0 | A wide `continuous` beam with `charge_time`, `fire_duration`, `partial_charge` and `min_charge` 0.25. `heat` damage. |
| `solar_flare` | OMF250 to C3 | An `arc` projectile (`system-projectile_data.md` §3a). `emp` damage first, then `heat` damage. |

- **Faction:** the weapons and projectiles have `faction = "sol"`. The types have `spawn_factions = ["sol"]`. Nothing reads these fields yet. Only the loadout table of Sol names the types, so only Sol ships spawn with them.
- **Sol table:** a modest weight in the rows `default` and `striker`.
- The numbers, weights and module slots are Claude's first values. To balance.
- Check: `test/ProjectileTriggerCheck.tscn`.

Systems protocol: more charged beams, wave weapons and damage types can come. So charge, beam width, `arc` and `weapon_heat` are fields for any weapon. They extend `WeaponDefinition`, `ProjectileDefinition`, `DamageTypeData` and `DamageResolver`.

## Faction loadout tables (user approved, 2026-12-29)

One table per faction gives the weapons of its AI ships. It is data: `loadout_table` in `data/factions/<id>.tres` (`FactionData`).

```
loadout_table = {
"default": {"gun": 3.0, "pulse_laser": 2.0, "cannon": 3.0, "beam_laser": 1.0},
"screen": {"gun": 4.0, "bolt": 1.0},
}
```

- A row is `default` or a ship role (`ShipDefinition.roles`). A row is weapon type -> weight. No mount names.
- **Row of a ship:** the first of its roles that has a row. No row: `default`.
- **Draw:** one weighted draw for each mount size of the ship. All mounts of that size get that weapon (turret and fixed alike).
- Only types with a weapon of the size take part. Test data never takes part. The role row has none: use `default`. That has none: the mount is empty.
- **Pins:** a mount with a `utility` weapon in the default loadout keeps it. A pin wins over the table.
- **Who draws:** ships that the world spawns (location spawn tables, traffic, raids, ambushes). Player-owned, new-game and bought ships do not draw. They use their default loadout or the player's loadout.
- **Seed:** the pilot seed of the spawn (galaxy seed, place, spawn number) with the size. The same seed gives the same loadout.
- **Persistence:** the drawn weapons stay with the ship (`Ship.npc_loadout`). The ship transfer record, the client spawn message and the raid record carry them. No second draw.
- **Ammunition:** an AI ship with a drawn loadout and no owner takes no ammunition from its hold. A captured ship needs ammunition.
- A faction with no table: its ships use the default loadout.
- The weights are Claude's first values. To balance.
- Check: `test/ShipSpawnDataCheck.tscn`.

## Saved state

The loaded projectile per hardpoint: see `../system-saving/system-saving.md` §3. The drawn loadout of an AI ship: the same register.
