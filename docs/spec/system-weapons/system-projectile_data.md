# Projectile data

**Status: DRAFT, 2026-12-29. Not approved. Not built. Do not write code from this spec before the user approves it.**
Parent: `system-weapons_and_projectiles.md`. Related: `system-weapon_data.md`, `system-guided_missiles.md`.

## 1. Scope

A projectile controls everything after a shot starts. It is a data file. A beam is a projectile that hits at once. A new projectile needs no code. A new condition or result needs code one time, then all projectiles can use it. No condition or result is only for one faction.

## 2. Identity

`id`, `display_name`, `description`, `faction` (optional), `tier`, `ammo_type` (empty for a weapon that cannot change its projectile), `price` and `volume` per round, `model`, `icon`.

## 3. Movement

| Field | Type | Content |
|---|---|---|
| `movement` | `instant`, `coast`, `thrust` | Instant: a beam. Coast: keeps its launch speed (shell, hook). Thrust: has an engine (missile, swarm). |
| `launch_speed` | number | The ship speed is added. |
| `range` | metres | Beam length. Instant only. |
| `mass` | number | Coast and thrust. The push on a hit comes from mass and speed. |
| `impact_force` | number | Instant only. The push of a beam. Can be 0. |
| `thrust` | number | Engine force. |
| `burn_time` | seconds | The engine stops, then the projectile coasts. |
| `turn_torque` | number | Turn force. |
| `max_speed` | number | Limit for thrust. |

A projectile has no lifetime field. A `time` or `distance` trigger ends it.

## 4. Guidance (thrust only)

| Field | Type | Content |
|---|---|---|
| `guidance` | `none`, `cursor`, `target` | `target`: the ship's selected target. |
| `lock_cone` | degrees | |
| `guidance_delay` | seconds | Flies straight first. |
| `lost_target` | `straight`, `reacquire`, `self-destruct` | |
| `jam_resistance` | 0 to 1 | 1: cannot be jammed. |

## 5. Triggers

A trigger is one condition and a list of results.

| Condition | Value |
|---|---|
| `impact` | `surface`: `any` or a surface id. A trigger for one surface replaces the `any` trigger. |
| `time` | seconds |
| `distance` | metres |
| `proximity` | metres |
| `destroyed` | none (shot down) |
| `interval` | seconds, repeats |

| Result | Does |
|---|---|
| `damage` | Damages the object that was hit. Values: `amount`, damage type. The damage type sets what the amount does (§9). |
| `explode` | Damages all objects in a radius. |
| `spawn` | Creates other projectiles. Value: `count`. |
| `attach` | Stays on the object, with or without a cable. |
| `mine` | Takes ore. Values: `mine_rate`, `mine_tier`. |
| `effect` | Plays a visual effect and a sound. |
| `reflect` | Bounces. |
| `pierce` | Goes through and continues. |
| `end` | Removes the projectile. |

Rules:
1. Each coast and thrust projectile has a `time` trigger with `end`.
2. Spawning stops at a fixed depth.

## 6. Defense

| Field | Type | Content |
|---|---|---|
| `hit_points` | number | 0: cannot be hit. |
| `hit_radius` | metres | |
| `signature` | number | How easy turrets and sensors see it. |
| `hits_projectiles` | bool | Its `impact` and `proximity` triggers also act on projectiles. |
| damage multipliers per damage type | | For example, a nanite swarm is weak against EMP. |

## 7. Ammunition and cost

| Field | Type | Content |
|---|---|---|
| `uses_ammo` | bool | False for energy projectiles. |
| `power_multiplier` | number | Multiplies the weapon `shot_power`. |
| `heat_multiplier` | number | Multiplies the weapon `shot_heat`. |
| `pellet_count` | int | Projectiles that one round releases. |
| `pellet_spread` | degrees | |

One shot uses one round.

## 8. Effects

Look, trail, muzzle flash, fire sound. The muzzle flash and fire sound are projectile data (confirmed). Impact effects are `effect` results (confirmed).

## 9. Surfaces and damage

- A surface (shield, hull, rock, later others) is a data file: name and default effect.
- Each damage type file has one multiplier per surface: today `vs_shields` and `vs_hull`, new `vs_rock` and `vs_systems`. `vs_systems` is the disruption added per point of damage, and applies only with no shield up (EMP: 0.01). Disruption goes to all systems. A `target_system` value on `damage` is a later idea. A mining damage type is strong against rock and weak against ships.
- Each asteroid has a `hardness` tier. It gives ore only if `mine_tier` is equal or higher. A module can raise `mine_tier`.

## 10. Examples

- **Grapple:** `impact shield`: effect, reflect. `impact hull` and `impact rock`: effect, attach.
- **Proximity shell:** `proximity 30`: explode, end. `time 3`: explode, end.
- **Nanite swarm (Null attack):** thrust, target guidance, hit points, weak against EMP. `impact shield`: damage, end. `impact hull`: attach. `interval 1`: damage (a disruption damage type).

## 11. Open

- A beam or hook with `mine_tier` below `hardness`: no ore and show the needed tier (suggested), or a slow rate.
- Whether nanite equipment of the Null shares one supply.
- The ship take-over, decoys and nanite clouds are not designed here.

Saved state: none.
