# Weapons & Projectiles System
*Tier 2 — System Spec. No code. No internal variable names.*

> **Changed 2026-12-29 (user). Phase 1 built 2026-12-29:** weapon and projectile data. `system-weapon_data.md` and `system-projectile_data.md` are the authority for the data, triggers, guidance and damage. This spec keeps hardpoints, heat, power, shields and the pools. Not built: one energy supply (§7), the finer `size` scale (§5).

---

## 1. Overview

A data-driven weapon system built around hardpoints on ships, weapons with projectile data,
a dual heat/power resource model, and a high-performance projectile pipeline. Everything
that controls how a weapon behaves — damage, fire rate, heat, power draw, guidance mode
— lives in `.tres` Resource files. No weapon behavior is hardcoded.

The system operates fully in 3D. All simulated positions and velocities are `Vector3` with Y = 0
enforced at all times. Projectiles inherit the firing ship's 3D velocity at spawn.
Detection and trigger volumes use `Area3D`. One exception, for looks only: a shot is drawn
from the real muzzle height (§5, Muzzle Height). The simulation stays on the plane.

**Design Goals:**
- Weapons and projectiles feel meaningfully different to use
- Hardpoint type and fire group assignment create real tactical decisions
- Heat and power create interesting tradeoffs under sustained fire
- Damage types reward mixed loadouts and punish lazy ones
- All tunable values live in Resource files — no recompile for balance passes
- Weapon models are visually present on ships, positioned at hardpoint empties
- Each weapon is a self-contained folder — adding a new weapon requires no code changes

---

## 2. Architecture

```
Ship (RigidBody3D)
    └── ShipVisual (Node3D)
            ├── [hull part MeshInstance3D]
            │       └── HardpointEmpty_{part}_{id}_{size} (Node3D)   ← baked by artist
            │               ├── HardpointComponent.gd                ← type, arc, heat, damage state
            │               └── WeaponModel (MeshInstance3D)         ← from content folder
            │                       └── Muzzle (Marker3D)            ← projectile spawn point
            └── [other part MeshInstance3D]
                    └── HardpointEmpty_{part}_{id}_{size} (Node3D)

ProjectileManager.cs        ← C# — `coast` pool and `instant` resolution
GuidedProjectilePool.gd     ← GDScript — runs the `thrust` projectiles (Missile bodies)
```

`HardpointComponent.gd` is the behavioral owner of each hardpoint. It knows the type
(fixed, gimbal, partial turret, full turret), fire arc, current heat, damage state,
and which fire groups it belongs to. `WeaponComponent.gd` is attached to the weapon
model and owns the firing logic — it reads stats from the weapon's Resource and
coordinates with `ProjectileManager` or `GuidedProjectilePool` via its instance `LocationEventBus`.

The player ship and AI ships share identical hardpoint and weapon infrastructure. There
is no separate player weapon path or AI weapon path.

---

## 3. Content Structure

Each weapon and each projectile has its own folder. The folder name is the id.

```
/content/weapons/<id>/weapon.tres           + model GLB
/content/projectiles/<id>/projectile.tres
/data/surfaces/<id>.tres, /data/damage_types/<id>.tres
```

`ContentRegistry.gd` scans both content folders at startup. It reports an id that differs from the
folder name, a missing default projectile and each error of `ProjectileDefinition.errors()`.
Files with `test_data = true` (names `test_*`) hold test numbers: one example of each feature.

**Adding a new weapon requires only creating a new content folder with a `weapon.tres` file
and its model. No code changes.**

---

## 4. Resource Model

`WeaponDefinition` (`system-weapon_data.md` §2) and `ProjectileDefinition` with `ProjectileTrigger` and
`ProjectileResult` (`system-projectile_data.md`). All values are typed `@export` fields. There is no
`stats` dictionary, no `weapon_id` field and no `archetype`.

---

## 5. Hardpoints

### What a Hardpoint Is

A hardpoint is a named empty node (`Node3D`) baked into a ship part mesh at authoring
time in Blender and exported with the GLB. Its name follows the convention defined in
the Ship spec:

```
HardpointEmpty_{part}_{id}_{size}
```

`{size}` is a size name (`OMF120`, `C4`, `SX`): see `system-weapon_data.md`, "Hardpoint sizes". LEGACY: `small`, `medium`, `large` in older models mean OMF120, OMF200, OMF320.

The empty's world transform defines both position and base muzzle facing direction.
Forward (`-transform.basis.z`) is the muzzle direction. No position or orientation data
belongs in any Resource — the artist bakes it into the node's transform.

### Hardpoint Types and Fire Arcs

| Type | Arc | Behavior |
|---|---|---|
| Fixed | 4° (±2°) | Ship must aim. Cant only: the weapon turns up to ±2° toward the aim point. |
| Gimbal | 25° | Auto-tracks aim point within arc. Compensates heading lag. |
| Partial Turret | 120° | Cannot fire directly behind. |
| Full Turret | 360° | Any direction. |

The hardpoint type comes from `ShipDefinition.hardpoint_types` (default `fixed`). The arc per
type is a literal in `ShipFactory` (kept per N-19, D-27).

Turret and gimbal tracking use the same algorithm — both rotate the weapon model in
local space toward `input_aim_target`, clamped to their respective arc limits. On heavy
ships, gimballed weapons can stay on target even when the ship's heading has not fully
caught up. AI ships benefit from gimbal tracking identically to the player.

As built (Q7): `HardpointComponent` (not on replicas) sets `aim_yaw` each physics tick for every
non-`fixed` hardpoint with a weapon = signed angle (about world up) from the hardpoint's base forward
to `get_aim_direction()`, and turns the weapon model by it about the hardpoint's local axis that
points to world up (rest basis kept from assembly). The model has no traverse speed limit yet (it
snaps to the arc-clamped aim). Replicas take `aim_yaw` from the weapon-state message
(system-netcode.md §5.1.3).

### Built-in Turrets (decided 2026-12-14, built)

A ship part can carry a turret: a `turret_<name>` node (mesh) built into the ship's parts file,
with its hardpoint empties as children (system-ship.md §5, Turret Nodes). The idea is in
docs/ideas/turrets.md.

- `ShipFactory` attaches one `TurretComponent` to each `turret_` node that has hardpoints under it.
- All hardpoints on one turret share one aim. The turret node turns, not the weapon models. Weapon
  models on a turret hardpoint keep their rest pose (`aim_yaw` stays 0, `turns()` is false).
- Aim: `TurretComponent` (not on replicas) sets `yaw` each physics tick = signed angle (about world
  up) from the turret's rest forward to `input_aim_target`, measured from the turret centre (the
  node origin). The rest forward is the forward (-Z) of its first hardpoint in the rest pose. The yaw
  is clamped to ± half the arc (`full_turret`: no clamp). It turns the turret node about its local
  axis that points to world up (rest basis kept from assembly). No traverse speed limit (it snaps
  to the clamped aim, the same as a hardpoint).
- Arc: the hardpoint type of the turret's hardpoints (`ShipDefinition.hardpoint_types`), with the
  arc literal from `ShipFactory`, unless `ShipDefinition.turret_arcs` (`{ hardpoint id: degrees }`) names the
  hardpoint (user 2026-12-14). The arc is centred on the turret's rest facing, which the ship model sets.
  All hardpoints on one turret must have the same type. If not,
  `ShipFactory` warns and the turret uses the type of the first (sorted by hardpoint id).
- Shot direction: `get_aim_direction()` of a turret hardpoint returns the hardpoint's current
  forward (it rides the turret, which is already clamped).
- Replicas take the turret yaw from the weapon-state message (system-netcode.md §5.1.3).
- Hardpoints that are not under a turret do not change. Collision, damage and loadout data do not
  change.

### Fixed Cant (decided 2026-12-12, built)

A `fixed` hardpoint gets a small cant: it turns the weapon model, and the shot direction, toward
`input_aim_target`, clamped to half its arc (±2°). It uses the same yaw tracking as `gimbal`
(`HardpointComponent.get_aim_direction`, `aim_yaw`, `turns()`). `fixed` no longer returns the base
forward unchanged. The arc stays a literal in `ShipFactory`. Replicas get `aim_yaw` for fixed
hardpoints too (system-netcode.md §5.1.3). Reason: the user likes how the Axum gimbal hardpoints
look, and wants the same life in fixed weapons (idea: docs/ideas/weapon-height-and-cant.md).

### Muzzle Height (decided 2026-12-12, built for dumb projectiles)

Ship parts can carry hardpoints above or below the play plane (for example the four-lobe Sol engines,
1.2 to 1.6 m). The muzzle may sit off the plane. The simulation does not.

- **Simulation:** every projectile, beam and hitscan ray stays at Y = 0. Hit checks, guided
  missiles, beams, snapshots and netcode do not change. `muzzle_pos.y = 0` in
  `WeaponComponent` stays for the simulation.
- **Visual:** the shot is drawn from the real muzzle height `h` (world Y of the `Muzzle` marker,
  sent as `position.y` of the spawn request). Its drawn height falls in a straight line at
  `muzzle_converge_pitch_degrees` (GameplayBalance, 2°) and stays 0 once it reaches the plane.
  A muzzle 1.6 m high reaches the plane after 46 m. A shot that hits sooner is still above or
  below the plane when it hits. This is accepted: it is only a look. Muzzle flash and beam start
  use `h` with no change.
- **Hits:** a hit is a plane hit. The impact effect is drawn at Y = 0 on the target.
- **Signals:** no new argument. The spawn request's `position.y` carries `h` (it was always 0).
  `ProjectileManager` draws from it and zeroes it for the simulation. Server and client both use
  it, so the snapshot and the fire events do not change. Built for dumb projectiles. Guided
  missiles have no pool visual yet (missile spec); hitscan and beams already draw from the muzzle.
- **Missile fan (later, own spec):** a barrage leaves the launcher in a spread pattern, then turns
  toward the target from a wide angle. Not part of this section.

**Open (Claude, not decided):** should a shot ever hit by its real height (a shot from the upper lobe
missing a thin ship)? This spec says no. It makes every hit fair. If the user wants real-height
hits, then ProjectileManager, the guided pool, beams and snapshots all need a Y check.

### Fire Groups

Weapons are organized into fire groups. The player fires an entire group simultaneously:

| Group | Index | Default Input |
|---|---|---|
| Primary | 0 | Left click |
| Secondary | 1 | Right click |
| Tertiary | 2 | TBD |

Hardpoints use a many-to-many mapping — a single hardpoint can belong to multiple
groups and fires when any of its assigned groups is active. Fire group assignment
belongs in the `fire_groups` map of `ShipDefinition.default_loadout` (merged with a loadout
override at spawn). It is not a field on any weapon Resource. See the Ship spec.

### Heat Ownership

Thermal infrastructure is split between the weapon and the hardpoint:

| Property | Owner | Source |
|---|---|---|
| `heat_per_shot` / `heat_per_second` | WeaponComponent (reads from weapon Resource) | Weapon Resource |
| `heat_capacity` | HardpointComponent | `GameplayBalance` default (D-27) |
| `passive_cooling` | HardpointComponent | `GameplayBalance` default (D-27) |
| `overheat_cooldown` | HardpointComponent | `GameplayBalance` default (D-27) |

`WeaponComponent` reports how much heat each firing event generates. `HardpointComponent`
owns the thermal state, applies the heat, and manages lockout. The weapon is unaware of
the hardpoint's thermal capacity.

### Hardpoint Damage States

> **Not built yet (todo, user 2026-11-28, review D-4).** All hits are hull hits now:
> `DamageResolver` finds no hardpoint at the hit position, so no hardpoint takes damage,
> no damage state changes and `hardpoint_destroyed` is never emitted. The rules below are the
> design for the later item (`docs/todo.md`). The code paths stay in place for it.

Hardpoints are damageable components with their own HP. When a hit position falls within
a hardpoint's collision region, `component_damage_ratio` (from the weapon Resource) splits
damage between hull HP and hardpoint HP.

| State | HP% | Effect |
|---|---|---|
| Nominal | 100–60% | Full performance |
| Damaged | 59–25% | Reduced fire rate; increased heat generation |
| Critical | 24–1% | Chance to misfire per shot |
| Destroyed | 0% | Weapon non-functional until repaired |

`hardpoint_destroyed` is emitted on the instance `LocationEventBus` when HP reaches 0.

### Weapon Model Assembly

`ShipFactory.gd` assembles the weapon layer at spawn time: it discovers hardpoint
empties in the part tree, attaches `HardpointComponent` and `WeaponComponent` nodes,
and instances the weapon model from the loadout's `weapon_id`. Full assembly steps,
node naming convention, and `Muzzle` marker requirements live in the Ship spec.

### Weapon Colorization

Weapon models use the same shared material instance as the ship hull. The weapon
artist paints the same vertex colour codes as ship parts (R primary, G secondary,
R+G glow, B engine; system-ship.md §Faction colour scheme). When the ship's faction
colours are applied, weapons inherit them automatically.

---

## 6. Weapon types

A weapon has no type. Its projectile sets how a shot moves (`instant`, `coast`, `thrust`) and what it does.
The converted weapons keep their numbers of 2026-12-28:

| Weapon | Projectile | Movement |
|---|---|---|
| `autocannon-small`, `-medium`, `-large` | `autocannon_shell-small`, `-medium`, `-large` | coast |
| `beam_laser-small` (`continuous`) | `laser_beam-small` | instant |
| `pulse_laser-small` | `laser_pulse-small` | instant |
| `emp_pulse-small`, `-medium` | `emp_pulse-small`, `-medium` | instant |
| `mining_beam-small` (`continuous`) | `mining_beam-small` | instant |
| `torpedo_launcher-small` | `rocket-small` | coast |
| `grapple-small`, `grapple_electric-small` | `grapple_hook-small`, `grapple_hook_electric-small` | coast, with a cable |
| `tractor_beam-small` | none (`TractorData`, until phase 2) | |

A `continuous` weapon sends one hitscan per physics tick. Its hit has `scale` = the physics tick, so 1 s of
beam gives the `amount` before the multipliers (D-3).

---

## 7. Resource Systems

### Heat System

Heat is tracked per hardpoint — not per ship. `HardpointComponent` is the owner of all
thermal state. The behavioral model:

- Each firing event (or each second for beams) applies heat to the hardpoint's current
  level, scaled by the hardpoint's damage state modifier — damaged hardpoints run hotter
  (damage states not built yet, §5: the modifier is always 1)
- When heat reaches capacity, the hardpoint enters overheat lockout for `overheat_cooldown`
  seconds
- Passive cooling drains heat at all times, also during the lockout (D-1, 2026-11-28). At
  the end of the lockout the heat is below capacity, so the weapon fires again with the
  trigger held
- A critical-state hardpoint can trigger spontaneous overheat mid-burst (not built yet, §5)

Heat capacity, passive cooling rate, and overheat cooldown are properties of
`HardpointComponent.gd`, set from `GameplayBalance` (`default_heat_capacity`,
`default_passive_cooling`, `default_overheat_cooldown`) for every hardpoint (D-27). They are
not weapon properties. There is no per-hardpoint-type heat resource.

**Timing implementation:** See `phase-heat_power_timing.md` for the framerate-independent
`_physics_process` integration of heat, power, cooldowns, and beam damage ticks.

### Power System

Power is tracked per ship via a shared pool in `Ship.gd`. All energy draws compete
against the same pool:

| Consumer | Draw Type |
|---|---|
| `continuous` weapons | `shot_power` × `power_multiplier` per second while active |
| Other weapons with `shot_power` | Per-shot draw |
| Shield regen | Continuous per second while regenerating |
| Engine boost (deferred) | Spike draw |

**Brownout behavior:** When the ship's power pool reaches zero, energy weapons cannot
fire and shield regen pauses. A weapon with `shot_power` 0 is unaffected. This is the
natural consequence of an all-energy loadout under sustained fire — no explicit brownout
flag is needed. `WeaponComponent` checks available power before firing and suppresses
the shot if the draw cannot be satisfied.

### Shield System

Shields are owned by `Ship.gd` as part of the ship's stat block. Their behavior:

- Shield HP absorbs incoming damage before hull takes any
- After taking any hit, on the shield or on the hull, the delay timer resets before regen
  can begin (D-2, user 2026-11-28: `DamageResolver` resets it for a shield hit, `Ship.apply_damage`
  for a hull hit)
- Regen draws from the ship's power pool per second; if power is insufficient,
  regen pauses
- Continuous incoming damage keeps the delay timer reset, preventing recovery
- Energy weapons are the ideal suppression tool — high shield damage keeps regen
  permanently interrupted

Shield stats (`shield_max`, `shield_regen_rate`, `shield_regen_delay`,
`shield_regen_power_draw`) are in `ShipDefinition.base_stats` / `part_stats` and the shield
module (Ship spec). They are not weapon properties.

---

## 8. Projectile Management

### ProjectileManager (C#)

Handles all `coast` and `instant` projectiles. C# is used here for the tight update loops.

- **Coast:** a pre-allocated pool of structs. Each step moves the shot, runs its `time`, `distance`, `interval`
  and `proximity` triggers, and sweeps a ray from the last position to the current one. Y is always 0.
- **Instant:** a ray from the muzzle up to `range`, resolved in the next physics step. Every shot emits
  `hitscan_resolved`; the firing `WeaponComponent` draws the beam to its end point.
  A `beam_width` above 0 casts a sphere of that width along the beam, in place of the ray.
- **Hits:** `projectile_impact` for a hit, `projectile_triggered` for the other conditions. `DamageResolver` runs
  the results. The pool itself does `end`, `pierce` (up to 8 bodies per step) and `reflect`.
- **Projectiles as targets:** a projectile with `hits_projectiles` meets those with `hit_points`, in both pools.
- The projectile data is cached per id. The `changed` signal of the resource empties the cache (weapon lab).

### GuidedProjectilePool (GDScript)

Runs the `thrust` projectiles. Each one is a `Missile` (`gameplay/weapons/Missile.gd`), a `SpaceBody` that moves
by force and torque only. The pool exists on the server only. Clients get missiles as replicated bodies
(`system-netcode.md` §5). Details: `system-guided_missiles.md`.

### ArcProjectilePool (GDScript)

Runs and draws the `arc` projectiles (`system-projectile_data.md` §3a). `ProjectileManager.BodiesOnLine` does the shape queries.
On a client it only draws.

---

## 9. Missile Guidance

`guidance` in the projectile data: `none`, `cursor` or `target` (`system-projectile_data.md` §4, §9a).

---

---

## 10. Damage Resolution Pipeline

When a projectile or hitscan hit registers on a ship, damage flows through a
resolution pipeline: shield absorption → hull multiplier → hardpoint component split
(not built yet, §5: all hits are hull hits) → HP application. The pipeline is signal-driven — `ProjectileManager` emits
`projectile_impact`, and a `DamageResolver` listens and performs all math.

**Implementation detail:** See `phase-damage_resolution.md` for the full algorithm,
file structure, signal wiring, and success criteria.

---

## 11. Damage Type Matrix

All values are placeholder starting points. Tune after first combat playtest. Each row is
a `DamageTypeData` file in `/data/damage_types/`.

| Damage type | vs Shields | vs Hull | Design Intent |
|---|---|---|---|
| Ballistic | 0.4× | 1.5× | Kinetic energy dissipates on shield surfaces |
| Energy beam | 1.8× | 0.5× | Heat absorbed by armor plating |
| Energy pulse | 1.5× | 0.6× | Slightly less extreme than continuous beam |
| Missile (explosion) | 0.6× | 1.4× | Full hull damage only after shields are stripped |
| EMP (`emp`) | 2.5× | 0× | Drains shields; `vs_systems` 0.01 disrupts systems without a shield |
| Heat (`heat`) | 0.3× | 1.6× | Strong on the hull; `weapon_heat` 0.2 heats the weapons of a ship without a shield |
| Mining (`mining`) | 0.1× | 0.1× | `vs_rock` 3.0; test data |

`vs_rock` of the other types equals their `vs_hull`: rocks take the same damage as before.

---

## 12. Signals

All weapon signals are on the instance `LocationEventBus` (`system-game_event_bus.md`).

| Signal | Payload | Description |
|---|---|---|
| `request_spawn_dumb` | position, velocity, depth, projectile_id, owner_id, scale | `DamageResolver.launch` → `ProjectileManager.cs` (`coast`) |
| `request_fire_hitscan` | origin, direction, range_val, projectile_id, owner_id, hardpoint_id, scale, depth | the same (`instant`) |
| `request_spawn_guided` | position, ship_velocity, depth, projectile_id, owner_id, heading, scale | the same → `GuidedProjectilePool` (`thrust`) |
| `request_spawn_arc` | position, ship_velocity, depth, projectile_id, owner_id, heading, scale | the same → `ArcProjectilePool` (`arc`) |
| `hitscan_resolved` | origin, end, hit, projectile_id, owner_id, hardpoint_id, scale | `ProjectileManager.cs` → `WeaponComponent`, `TetherService`, `SnapshotServer` |
| `weapon_fired` | ship, weapon_id, position | `WeaponComponent` on each shot (`continuous`: on start) |
| `projectile_impact` | position, projectile_id, owner_id, target, normal, velocity, scale, depth | Pools → `DamageResolver`, `TetherService` |
| `projectile_triggered` | position, projectile_id, trigger, owner_id, target, velocity, depth, scale | Pools → `DamageResolver` |
| `projectile_hit` | position, normal, effect_id, overrides, sound | `DamageResolver` (`effect` result) → `EffectsService` |
| `missile_launched` | missile | `GuidedProjectilePool` → `SnapshotServer` |
| `projectile_loaded` | ship, hardpoint_id, projectile_id | `WeaponComponent` (server) → replica |
| `weapon_charge_changed` | ship, hardpoint_id, charging | `WeaponComponent` (server) → replica |
| `mining_too_hard` | ship, hardness | `DamageResolver` → `PilotHUD` |
| `hardpoint_destroyed` | ship node, hardpoint_id | Not emitted in play (hardpoint damage not built, §5) |

Local signals within a ship scene (between `Ship.gd` and its components) use Godot
signals directly and do not route through the bus.

---

## 13. Performance Instrumentation

| Metric | Name |
|---|---|
| Dumb projectile pool update | `ProjectileManager.dumb_update` |
| Guided projectile pool update | `ProjectileManager.guided_update` |
| Projectile collision checks | `ProjectileManager.collision_checks` |
| Active dumb projectiles (count, summed over instances) | `ProjectileManager.dumb_active_count` |
| Active guided projectiles (count, summed over instances) | `ProjectileManager.guided_active_count` |
| Hit detection / component resolve | `HitDetection.component_resolve` |
| Weapon component update (per weapon, P7) | `Weapons.update` |

`HitDetection.component_resolve` wraps `DamageResolver._on_projectile_impact` (one call per
hit; summed per frame, R1a 2026-11-28).

`Weapons.update` wraps `WeaponComponent._physics_process` (cooldown, beam visuals, fire
decision); summed per frame through `PerformanceMonitor.get_total_ms` (P7).
The dumb pool holds `DumbPoolCapacity` = 4096 projectiles per instance (P7: 250 ships opening
fire together overflowed 1024). An exhausted pool drops the projectile and warns once per
instance. Collision sweeps cost about 4 µs per active projectile (P7 measure).

`ProjectileManager.dumb_update` wraps the full dumb pool update loop.
`ProjectileManager.guided_update` wraps the full guided pool update loop.
`ProjectileManager.collision_checks` wraps the collision sweep pass.
`ProjectileManager.dumb_active_count` and `ProjectileManager.guided_active_count` are kept by
each pool with `add_count` (each instance adds its share, N-07).

---

## 14. Files

```
/core/resources/
    WeaponDefinition.gd, TractorData.gd
    ProjectileDefinition.gd, ProjectileTrigger.gd, ProjectileResult.gd, CableData.gd
    DamageTypeData.gd, SurfaceData.gd
    GameplayBalance.gd, default_balance.tres   ← heat and missile defaults

/gameplay/weapons/
    ProjectileManager.cs                ← C# only; per-instance service
    GuidedProjectilePool.gd             ← per-instance service, server only
    Missile.gd                          ← one `thrust` projectile
    DamageResolver.gd                   ← per-instance service (phase-damage_resolution.md)
    WeaponComponent.gd                  ← firing logic; attached to the weapon model node
    HardpointComponent.gd               ← type, arc, heat, damage state, fire groups
    TurretComponent.gd                  ← built-in turret: one aim for its hardpoints (§5)

/gameplay/effects/
    BeamRenderer.gd, MuzzleFlashPlayer.gd   ← local weapon visuals

/content/weapons/<id>/weapon.tres + model GLB   (§3)

/data/damage_types/<id>.tres            ← DamageTypeData
```

---

## 15. Dependencies

- `PerformanceMonitor` registered before any weapon system initializes
- `ContentRegistry` loaded before any ship spawns — indexes weapon Resources and
  provides lookup by weapon ID
- `Ship.gd` from the Physics spec — exposes `linear_velocity`, `power_current`,
  and the unified input interface (`input_fire`)
- `ShipFactory.gd` from the Ship spec — handles hardpoint empty discovery and
  `WeaponComponent` attachment
- `GameplayBalance` (`default_balance.tres`) — heat and missile defaults
- `HitDetection` system (deferred spec, not built; todo) — provides component region lookup at
  hit position for step 2 of the damage pipeline
- Effects system (`system-vfx/system-effects.md`) — impact, muzzle and explosion effects
- `LocationEventBus` defines all signals in Section 12

---

## 16. Assumptions

- All damage values and multipliers are placeholder starting points; tune after first
  combat playtest
- Heat values are one set of `GameplayBalance` defaults for every hardpoint; tune in-editor
- Weapon model GLBs are placeholder geometry until the art pass; `Muzzle` marker
  placement is what matters for correct projectile origin
- AI lead prediction lives in AI profiles (AI spec), not in weapon Resources
- `HitDetection` region mapping is stubbed during development — treat all hits as
  hull hits until that spec is implemented

---

## 17. Success Criteria

- [ ] Ballistic, beam, pulse and dumb rocket weapons fire and deal damage; a guided missile hits
      and damages a ship (`test/GuidedHitCheck.tscn`)
- [ ] Weapon models appear positioned correctly at hardpoint empties on assembled ships
- [ ] Gimbal, fixed, partial turret, and full turret hardpoints correctly constrain
      fire arc
- [ ] Fire groups work correctly — left click fires group 0, right click fires group 1
- [ ] A hardpoint in multiple groups fires when any of its groups is activated
- [ ] Damage type matrix visibly affects combat — energy strips shields faster,
      ballistic chews hull
- [ ] Continuous beam drains power — an all-energy loadout is starved under sustained
      fire
- [ ] Overheat lockout occurs and is visible to the player
- [ ] Shield regen starts after delay, pauses when taking hits, competes for power
- [x] A guided missile turns to its target and hits it (`test/GuidedHitCheck.tscn`)
- [x] Every trigger condition and result works (`test/ProjectileTriggerCheck.tscn`)
- [ ] A hardpoint in damaged state exhibits reduced fire rate and increased heat (not built yet, §5)
- [ ] A destroyed hardpoint is non-functional; `hardpoint_destroyed` emitted (not built yet, §5)
- [x] Heat cools during the overheat lockout; the weapon fires again after it with the trigger
      held (`test/CombatRulesCheck.tscn`, D-1)
- [x] A shield-only hit resets the shield regen delay (`test/CombatRulesCheck.tscn`, D-2)
- [x] 1 s of beam deals `amount` × vs_hull within 5 % (`test/CombatRulesCheck.tscn`, D-3)
- [ ] All simulated projectile positions and velocities maintain Y = 0 at all times (drawn height is visual only, §5 Muzzle Height)
- [ ] A fixed hardpoint turns up to ±2° toward the aim point
- [ ] A shot from a hardpoint off the plane is drawn from the real muzzle height and reaches Y = 0 after `h / tan(2°)` metres
- [ ] Projectiles inherit firing ship velocity at spawn
- [ ] 200+ simultaneous dumb projectiles run within frame budget at 60 fps
- [ ] All weapon stats are editable in the Godot Inspector without opening a script
- [ ] A new weapon can be added by creating a `/content/weapons/<id>/` folder with a
      `weapon.tres` and its model — no code changes required
- [ ] Weapon Resources loaded via `ContentRegistry` — no hardcoded asset paths in
      GDScript
- [ ] `ProjectileManager.dumb_update`, `guided_update`, `collision_checks`,
      `dumb_active_count` and `guided_active_count` are visible in the performance overlay
