# Projectile data

**Status: APPROVED for build, 2026-12-29 (user). BUILT, phase 1 (2026-12-29).**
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

## 9a. Build rules (phase 1, 2026-12-29)

These rules fill the gaps of §2 to §9. Code: `core/resources/ProjectileDefinition.gd`, `ProjectileTrigger.gd`, `ProjectileResult.gd`, `CableData.gd`, `SurfaceData.gd`.

- **Files:** `content/projectiles/<id>/projectile.tres`, `data/surfaces/<id>.tres`, `data/damage_types/<id>.tres`.
- **`range` (deviation):** for `coast` and `thrust` it is the useful range that the AI and the screen use. It does not end the projectile. Reason: AI ships need a distance to engage, and the life of a shell is longer than its useful range today.
- **Surface of an object:** active shield, then `shield`. A rock that is not a wreck or a structure, then `rock`. Else `hull`. `projectile` is the surface of another projectile.
- **End of a flight:** an impact ends the projectile unless its results have `reflect` or `pierce`. `attach` with a `cable` gives the hook to `TetherService`. `attach` without a cable keeps a record on the object: its `time` and `interval` triggers then count from the attach. Nothing draws such a projectile yet, and it cannot be shot down.
- **`damage`** hits only the object of the trigger. **`explode`** gives the full `amount` to each object in `radius`, also to the launcher and to projectiles. It has no falloff.
- **`spawn`:** `projectile`, `count`, `spread` (degrees around the flight direction). A child keeps the speed of a parent in flight. A child of an impact starts at the surface and leaves it. `spawn_depth_max` in `GameplayBalance` is the fixed depth.
- **`effect`:** a composite id, a scale and a sound. No id: the default effect of the surface.
- **`continuous` weapon:** `amount` and `mine_rate` are per second.
- **`proximity`:** a ship of another faction, or a projectile when `hits_projectiles` is on. It fires one time per projectile.
- **Projectile against projectile:** a shot meets a projectile inside the sum of both `hit_radius` values. The damage is the attacker's `impact` damage times the target's `damage_multipliers`. A shot does not hit projectiles of its own owner or faction.
- **`target` guidance:** ships have no selected target yet. The projectile takes the ship of another faction nearest to its flight direction in `lock_cone`. `cursor` follows the aim point of the launching ship.
- **`jam_resistance`:** one roll per projectile, when the launcher had no sensor lock or at the first hostile jammer in range. A failed roll ends the guidance.
- **`lost_target`:** a projectile that never had a target flies straight. `reacquire` looks again at a fixed interval.
- **Push on a hit:** mass × relative speed as a force for one physics tick. The converted projectiles have mass 0 and `impact_force` 0, so nothing changes today.
- **`reflect` of a `coast` shot:** the shot ends at the surface and a new one starts there with the mirrored velocity. It uses the approved spawn lines of `ProjectileManager`.
- **`mine` and `damage` in one trigger:** a rock that still has ore takes no `damage` from that trigger, also when it is too hard (`../system-mining/system-mining.md` §5: a mining beam does not damage ore). A rock with no ore takes it.
- **`mine_tier` below `hardness`:** no ore, and the screen shows the needed tier (user, 2026-12-29). `data/mining_config.tres` gives the hardness per asteroid type; `look.hardness` overrides it.
- **`signature`** is stored. Nothing reads it yet.
- **Test data:** a file with `test_data = true` has placeholder numbers, price 0 and no shop.

Systems protocol: more conditions, results, surfaces and damage types will come, so all are data (first use: the converted weapons). The two pools, `DamageResolver` and `TetherService` existed already and are extended.

## 10. Examples

- **Grapple:** `impact shield`: effect, reflect. `impact hull` and `impact rock`: effect, attach.
- **Proximity shell:** `proximity 30`: explode, end. `time 3`: explode, end.
- **Nanite swarm (Null attack):** thrust, target guidance, hit points, weak against EMP. `impact shield`: damage, end. `impact hull`: attach. `interval 1`: damage (a disruption damage type).

## 11. Open

- Whether nanite equipment of the Null shares one supply.
- The ship take-over, decoys and nanite clouds are not designed here.

Saved state: none.
