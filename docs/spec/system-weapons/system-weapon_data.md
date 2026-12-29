# Weapon data

**Status: DRAFT, 2026-12-29. Not approved. Not built. Do not write code from this spec before the user approves it.**
Parent: `system-weapons_and_projectiles.md`. Related: `../system-loadout/`, `system-guided_missiles.md`.

Items marked are Claude's choices. The user has not confirmed them.

## 1. Scope

A weapon controls how and when a shot starts. A projectile controls everything after that. This draft defines the weapon data and the weapon module data. Projectile data: `system-projectile_data.md`.

One general, data-driven system extends `WeaponDefinition`, `ModuleDefinition` and the two projectile pools. It does not add a second system. A new weapon or module is a data file.

Hardpoints stay as in the parent spec (§5), with built-in turrets that hold many hardpoints. A weapon has one muzzle. Rotating barrels are animation only. A multi-barrel cannon is a turret with several hardpoints.

## 2. Weapon data

A weapon has no type or archetype. The projectile sets the type.

### 2.1 Identity

| Field | Type | Required | Content |
|---|---|---|---|
| `id` | String | yes | The only name in code. Equal to the folder name. Replaces `weapon_id`. |
| `display_name` | String | yes | |
| `description` | String | yes | |
| `faction` | faction id | no | No faction: any shop can sell it. |
| `tier` | int | yes | Code never reads a tier from a name or an id. |
| `size` | number | yes | Finer scale than small / medium / large. Values are not set (§5). |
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

`module_slots`: a list of `{id, type}`. A slot has no size.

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

## 5. Open

- The values of the weapon `size` scale. Hardpoints and ship parts must use the same scale.
- Projectile data: see `system-projectile_data.md`.

## Saved state

The loaded projectile per hardpoint: see `../system-saving/system-saving.md` §3.
