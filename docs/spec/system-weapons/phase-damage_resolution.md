# Weapons — Damage Resolution Pipeline
*Tier 3 · Implementation Spec*

> **Changed 2026-12-29 (user), built 2026-12-29.** The resolver runs the results of projectile triggers (`system-projectile_data.md` §5, §9a). `component_damage_ratio` is gone.

## Overview

The damage resolution pipeline is the system that converts a raw projectile hit into
final HP changes on the target ship. It sits between projectile collision detection
(ProjectileManager.cs, GuidedProjectilePool.gd) and ship HP modification (Ship.gd).

**Status:** Implemented (`gameplay/weapons/DamageResolver.gd`). Rewritten as built 2026-11-28 (R3, D-6 / D-7).
Collision, part and ram damage built 2026-12-28 (D-4, §Collision, part and ram damage).

**Design goals:**
- Damage type multipliers must visibly affect combat (energy strips shields, ballistic punches hull)
- Shield absorption happens before hull damage
- Each ship part has armor and its own hit points; a broken part stops the systems it carries (§Part damage, D-4)
- One damage path serves weapon hits, hazards, collisions and rams (§One damage path)
- The pipeline is signal-driven — no direct cross-system calls
- All tunable values live in `.tres` Resources

---

## Architecture

```
ProjectileManager.cs          GuidedProjectilePool.gd
    │                                   │
    └─ projectile_impact (instance LocationEventBus)
              │
              ▼
    ┌──────────────────────────────┐
    │  DamageResolver.gd             │  ← one node per LocationInstance
    │  (per-instance service)        │
    └──────────────────────────────┘
              │
              ▼
    Ship.apply_damage()   →   ship_damaged / shield_hit / shield_depleted / ship_destroyed
                              (emitted by DamageResolver on the instance bus)
```

**Key design decision:** `DamageResolver` is a per-instance service node (under each
`LocationInstance`, `system-instance_isolation.md §5`; a scene with no instance gets one on first
use). It connects to its own instance bus (`LocationEventBus.of(self)`) and performs all damage
math. Its only state is the list of attached projectiles. As the sole subscriber to `projectile_impact` in its instance, it must
be in the tree or no weapon damage resolves in that instance.

---

## Algorithm

> **As built, R1a 2026-11-28** (see `system-weapons_and_projectiles.md` §5, §6, §7):
> - Steps 3, 7, 9: replaced by part damage (§Part damage, built 2026-12-28). The old hardpoint lookup and
>   `component_damage_ratio` split are removed.
> - Step 4: a hit the shield absorbs also resets the target's shield regen delay
>   (`time_since_last_hit = 0`, D-2); a hull hit resets it in `Ship.apply_damage`.
> - The whole handler is wrapped in `HitDetection.component_resolve` (D-26).

When `projectile_impact` fires (on the server, in one instance):

1. Skip a null / freed / queued-for-deletion target (it died earlier this frame).
2. `ContentRegistry.get_projectile(projectile_id)` → `ProjectileDefinition` (null → return). The surface of the
   target picks the `impact` triggers. Each result runs in order; steps 3 to 10 are a `damage` result.
   `raw_damage = amount × scale` (`scale` = the physics tick for a `continuous` weapon, D-3).
3. Part: on a `Ship`, the part nearest to the hit point (§Part damage, "Which part is hit").
4. Damage type: `ContentRegistry.get_damage_type(damage_type)` → `DamageTypeData`
   (`data/damage_types/<id>.tres`). Missing → multipliers 1.0. While the target's shield system is off
   (disruption), the shield counts as 0; its value is kept.
5. Shield absorption (no bleed-through, N-01): if shield > 0 and `vs_shields` > 0,
   `absorbed = min(raw × vs_shields, shield)`, `remaining = max(0, raw − absorbed / vs_shields)`,
   new shield = shield − absorbed; reset the target's shield regen delay
   (`time_since_last_hit = 0`, D-2; a hull hit also resets it in `Ship.apply_damage`); emit
   `shield_hit(target, hit_position_local)`; emit `shield_depleted(target)` when the shield
   reaches 0.
6. Hull damage = `remaining × vs_hull` (a rock: `vs_rock`). A type with `vs_systems` that hits a ship
   with no shield adds `raw × vs_systems` disruption to all its systems
   (`system-equipment/system-tethers_and_disruption.md` §4), resets the shield regen delay and emits
   `ship_damaged` also with amount 0. A type with `weapon_heat` that hits a ship with no shield adds
   `raw × weapon_heat` heat to each of its weapon hardpoints, by the same size factor (`Ship.heat_weapons`).
7. Part armor and part HP (§Part damage): `hull = hull × (1 − armor)`; the part loses the same amount.
8. `target.apply_damage(hull_damage, owner_id)` when > 0. The attacker is resolved from
   `owner_id` (`net_id`) through the instance `EntityRegistry`. Emit
   `ship_damaged(target, attacker, shield_absorbed + hull_damage)` when the sum > 0 (also for a
   hit the shield absorbs fully, F5).
9. A part that reaches 0 HP breaks: `part_destroyed`, and `hardpoint_destroyed` for each hardpoint on it.
10. If the target hull ≤ 0, emit `ship_destroyed(target, position, faction, damage_type)`. `damage_type` is the type of
    the hit that took the last hull point (user, 2026-12-30), `collision` for a collision, empty for a hazard. It selects
    only the look of the explosion (`../system-vfx/system-effects.md` §6 Death explosion).

The whole handler is wrapped in `HitDetection.component_resolve` (D-26).

**Shield bleed-through (N-01, decided 2026-11-24):** there is no bleed-through. While shields
hold, the hull takes no damage. A hit that strips the shield passes only its unabsorbed raw
damage to the hull. A per-weapon bleed stat may be added later.

---

## Collision, part and ram damage (D-4, user 2026-12-28)

User request (2026-12-28): ram damage is one part of a general collision damage build. Damage depends on
the impact location: a ramming ship takes much less damage on its ram than on its other parts. Per-part
damage comes back. Approved plan: each part has an armor value and its own hit points; a ram prow has high
armor; a broken part stops its system through the disruption system; one damage path serves weapons,
collisions, rams and asteroids; ramming is a part with high armor, not a separate feature. Boarding is not
in scope.

**Systems protocol.**
1. Could there be more things like this later? Yes: other contact damage (wrecks, debris, station hulls,
   mines that touch), more part kinds (armor plates, reactors), more ram users. So collision damage and part
   damage are general and data-driven. Ramming is only a part with high armor plus one doctrine flag.
2. Is there a similar system already? Yes: the damage resolver (shield, damage types, hull), the system
   disruption component (systems on / off, HUD, warp rule), the hardpoint `damage_state`
   (`destroyed` already stops fire and ends a tether), the ship transfer record (hull through warps and
   docking) and station module hit points (`StationModuleDefinition.hull_hp`). Part damage extends these.
   It adds no second damage system: the part `hp` is the same number that `part_stats` already gives each
   part and that already sums into the ship hull.

### One damage path

Every damage source goes through `DamageResolver._apply` on the server, in this order:

1. Shield: `absorbed = min(raw × vs_shields, shield)`; no bleed-through (N-01). `shield_hit`,
   `shield_depleted`. A source with `bypass_shields` (radiation) skips this step.
2. Hull damage = `remaining × vs_hull`.
3. Part (a `Ship` and a known part only): armor cuts the hull damage; the part loses the cut damage;
   at 0 HP the part breaks (§Part damage).
4. `apply_damage(hull)`; `ship_damaged(target, attacker, absorbed + hull)`; `ship_destroyed` at hull 0.

| Source | raw | damage type | part | attacker |
|---|---|---|---|---|
| Projectile (`projectile_impact`, `projectile_triggered`: `damage`, `explode`) | `amount` × `scale` | `damage_type` of the result | nearest to the hit point | owner ship |
| Hazard (`hazard_damage`) | zone amount | none (1.0 / 1.0) | none | none |
| Collision (`ship_collided`) | §Collision damage | `collision` (`data/damage_types/collision.tres`) | the part whose collision shape touched | none **(proposal)** |

A collision has no attacker **(proposal)**: a bump with a friend must not start a fight (escort stance and AI
take `ship_damaged` attackers as enemies). It still interrupts a warp charge like any damage.

### Collision damage

- Source: physics contacts of the ship body (Jolt), read in `Ship._integrate_forces` on the server. Read only:
  no code writes position, rotation or velocity. A replica reads nothing.
- Closing speed of one contact = `(own velocity − collider velocity) · (−contact normal)`, both at the contact
  point. Jolt reports the pre-impact velocities in the first contact step; a resting or pushing contact has a
  closing speed near 0, so it does no damage. Per collider and step only the contact with the largest closing
  speed counts.
- Threshold: below `collision_min_speed_mps` nothing happens. Docking, formation flight and light bumps stay
  below it.
- Impact = `reduced mass × (closing speed − collision_min_speed_mps)` (an impulse, kg·m/s). Reduced mass =
  `m1 m2 / (m1 + m2)`; a static, frozen or non-rigid collider (station, structure, frozen rock) counts as
  infinite mass, so the reduced mass is the ship's own mass. Both ships of a ship-ship contact get the same
  impact (equal and opposite impulse). **(proposal)**: impulse, not energy, so both sides start equal and only
  armor makes the difference.
- `raw = impact × collision_damage_per_impulse`, then the one damage path with damage type `collision`.
- The ship emits `ship_collided(ship, other, part, closing_mps, reduced_mass)` [I] on its instance bus; the
  DamageResolver is the only listener.
- Only ships take collision damage **(proposal)**. Asteroids, stations and structures take none (an asteroid
  still breaks only by weapon fire or mining).
- A cruising ship does not collide (system-cruise.md), so it takes no collision damage.

### Part damage

**Data.** A part is one entry of the ship's variant `parts` (category → part node). Its values:

| Value | From | Fallback |
|---|---|---|
| `hp` | `part_stats[<part>].hp` (the number that already sums into the ship hull) | `damage_config.part_hp_default` |
| `armor` (0 to 1: share of hull damage the part stops) | `part_stats[<part>].armor` | the longest `damage_config.part_armor` prefix that the category starts with, else `part_armor_default` |
| `systems` | `part_stats[<part>].systems` (list of system names) | derived, below |

`armor` and `systems` are part keys (`Fit.PART_KEYS`): they never sum into the ship stats. No ship needs hand
editing: the category prefix table gives every `ram` and `plow` its armor; a per-part key overrides it.

**Systems a part carries (derived, proposal).**
- `engines` when its `part_stats` add a stat in `damage_config.stat_systems` (`thruster_force`).
- A module slot on the part whose category is in `damage_config.module_systems` (`shield` → `shields`,
  `sensor` → `sensors`).
- Its hardpoints: every `HardpointComponent` under the part node (grapple, tractor, guns, mining beams).

**Which part is hit.**
- Collision: the contact's own collision shape. `ShipFactory` builds one convex shape per part
  (`CollisionShape3D_<category>`, meta `part_category`).
- Weapon hit: the part whose collision outline (the XZ convex outline of its collision shape, ship space) is
  nearest to the hit point; a point inside counts as negative distance, so of overlapping parts the deeper one
  wins. A shot stops at the outer surface, so a part that lies fully inside another one in XZ (a bridge on top of
  the hull) is hit only by contact, not by shots on the plane. **(proposal, ceiling)**: an XZ outline test, not
  the exact 3D shape the projectile touched. A ship with no part shapes takes hull damage only.

**Rules.**
- A hit on a part: `hull damage × (1 − armor)` goes to the hull, and the part loses the same amount.
- A part at 0 HP is broken. It stays broken until a repair. A broken part keeps its armor; later hits on it go
  to the hull only.
- The ship hull is unchanged: the ship dies at hull 0, also with whole parts. A broken part never kills a ship
  by itself.
- A broken part stops its systems through the disruption component (`system-tethers_and_disruption.md` §3):
  a system breaks when **every** part that carries it is broken **(proposal)**. A broken system is off (state
  `broken`), with no recovery over time and no sporadic pulses. Disruption cannot turn it on.
- A broken part also destroys each hardpoint on it (`damage_state` `destroyed`): the weapon stops, a turret
  under it does not fire, and a tether from it ends (reason `lost`, tethers spec §5).
- A broken system does not stop a warp charge **(proposal)**: a ship with a broken part must still be able to
  leave and reach a repair. Disruption states (sporadic, disabled) still do.

**Repair.** Part HP lives on the live ship and in the ship transfer record (`"parts"`: category → missing HP),
so it survives warps, docking and carrier bays like the hull. A station repair (full hull) and a finished
carrier repair (hull back to full) clear `"parts"`: every part is whole again and its systems come back on
undock. A part swap at outfitting keeps the record; the new part takes the old missing HP up to its own max.
Saved state: none (like the hull, system-saving.md §3 row "Ship part damage").

**Client.** Server authoritative. A broken system reaches the owner as `system_state_changed(ship, system,
&"broken")` (existing owner mirror). `part_destroyed(ship, part)` [I+M] and `hardpoint_destroyed` go to all
peers. HUD (minimal, the larger UI update is on the todo): the tether / systems panel lists `ENGINES BROKEN`
in the danger colour, and a toast `<PART> DESTROYED` for the own ship.

### Ramming

- A ram is a whole part with armor at least `damage_config.ram_armor_min` (`Ship.has_ram()`). No other ram
  code: the ram damage is the collision damage, and the armor makes the rammer take less.
- Data values: `ram` and `plow` prefixes armor 0.8. Per-part: Draugr Jarl `prow_A01` and Draugr Jormungandr
  `prow_A01` armor 0.8 (their prows are the charging prows in `docs/ideas/faction-pirate.md`).
- Doctrine: `OrderCharge.ram` (data). With `ram` on, the ships of the charge that have a ram charge **into** the
  target as one move: the goal is `through_m` past the target's current position on the line from the first ram
  ship to the target, given again when it moved more than `ram_repath_m` (10 m), so the ship meets the target at
  speed. Once that ship has passed the target (along the charge direction) the goal stays, the ship flies on,
  and "charge done" starts the next charge. Ships without a ram keep the fixed pass point. The Draugr
  `spearhead` charge has `ram` on. No faction, class or ship id in code.

### Data (`data/damage_config.tres`, `DamageConfig`)

| Field | Value | Meaning |
|---|---|---|
| `collision_min_speed_mps` | 25 | closing speed with no damage |
| `collision_damage_per_impulse` | 0.0015 | raw damage per kg·m/s of impact |
| `collision_contacts_max` | 8 | contacts reported per ship body |
| `part_hp_default` | 50 | part HP when `part_stats` has none |
| `part_armor_default` | 0.0 | armor when no prefix matches |
| `part_armor` | `{ram: 0.8, plow: 0.8}` | armor by category prefix |
| `stat_systems` | `{thruster_force: engines}` | part stat → system it carries |
| `module_systems` | `{shield: shields, sensor: sensors}` | module slot category → system |
| `ram_armor_min` | 0.6 | a whole part with this armor is a ram |

Examples (placeholder, tune in play): two 1500 kg ships closing at 100 m/s: impact 750 × 75 = 56 250, raw 84 each.
A 4 t Berserker rams a 1.5 t ship at 200 m/s: impact 1 090 × 175 = 191 000, raw 286; the target takes 286, the
Berserker's ram (armor 0.8) takes 57.

---

## Resource Schema

No new Resources are required for the pipeline itself. It reads existing Resources:

| Resource | Path | Fields Used |
|---|---|---|
| `DamageTypeData` | `/data/damage_types/<id>.tres` (`ballistic`, `energy`, `missile`, `emp`, `heat`, `mining`, `collision`) | `vs_shields`, `vs_hull`, `vs_rock`, `vs_systems`, `weapon_heat` |
| `ProjectileDefinition` | `/content/projectiles/<id>/projectile.tres` | `triggers` with `amount`, `damage_type`, `radius` |
| `DamageConfig` | `/data/damage_config.tres` | collision and part values (§Data) |
| `ShipDefinition` | `/content/ships/<id>/ship.tres` | `part_stats[<part>].hp`, `.armor`, `.systems`, `.module_slots` |

---

## Signal Wiring

All on the instance `LocationEventBus`.

| Emitter | Signal | Listener |
|---|---|---|
| ProjectileManager.cs, GuidedProjectilePool.gd | `projectile_impact` | DamageResolver |
| DamageResolver | `shield_hit` | ShieldEffectPlayer, EffectsService (client, through the mirror) |
| DamageResolver | `shield_depleted` | Reserved: no listener |
| DamageResolver | `ship_damaged` | AIController, Session (fleet layer), WarpDrive, LocationManager, PilotHUD (mirror) |
| DamageResolver | `ship_destroyed` | SelectionState, Session (fleet layer), EffectsService (mirror) |
| Ship | `ship_collided` [I] | DamageResolver |
| Ship (from DamageResolver) | `part_destroyed` [I+M] | TetherPanel (toast, own ship) |
| Ship (from DamageResolver) | `hardpoint_destroyed` [I+M] | Reserved: no listener |
| Ship | `system_state_changed` (`broken`) [I+M owner] | TetherPanel |

---

## Files

| Path | Description |
|---|---|
| `gameplay/weapons/DamageResolver.gd` | Per-instance node; owns all damage math (`_apply`, the one damage path) |
| `gameplay/entities/ShipParts.gd` | Part armor, HP, systems, hardpoints and hit lookup of one ship |
| `gameplay/entities/Ship.gd` | Contact reading (`_integrate_forces`), `hit_part`, broken parts and systems, `restore_parts` |
| `core/resources/DamageConfig.gd`, `data/damage_config.tres` | Collision and part tunables |
| `gameplay/ai/commander/orders/OrderCharge.gd` | `ram` charge |
| `test/DamageCheck.tscn` | Headless check |
| `gameplay/world/LocationInstance.gd` | Installs the per-instance services, `DamageResolver` among them |

---

## Performance Instrumentation

| Metric | Name | Where |
|---|---|---|
| Damage resolution total | `HitDetection.component_resolve` | Wrap entire `_on_projectile_impact` |
| Damage type matrix lookup | *(internal, skip)* | Too fast to instrument |
| Hardpoint region query | *(internal, skip)* | Too fast to instrument |

---

## Dependencies

| Dependency | Why |
|---|---|
| `ContentRegistry.gd` | `get_weapon(id)`, `get_damage_type(id)` |
| `LocationEventBus` | `projectile_impact`, `shield_hit`, `shield_depleted`, `ship_damaged`, `ship_destroyed` |
| `EntityRegistry` | Resolves the attacker `net_id` |
| `Ship.gd` | `get_shield` / `set_shield`, `get_hull`, `time_since_last_hit`, `faction`, `apply_damage()` |

---

## Assumptions

- All damage values are placeholder starting points. Tune after first combat playtest.
- Area explosion damage is not built (docs/todo.md, D-11).
- The pipeline does not handle armor penetration (deferred to post-MVP).

---

## Success Criteria

- [x] `ProjectileManager.cs` and `GuidedProjectilePool.gd` emit `projectile_impact`; they do not call `apply_damage`
- [ ] Ballistic weapons deal more hull damage than shield damage
- [ ] Energy beams strip shields faster than they damage hull
- [x] `shield_hit` fires when damage is absorbed by an active shield
- [x] Any hit (shield or hull) resets the shield regen delay (CombatRulesCheck)
- [x] A hit on a part cuts hull damage by the part armor and lowers the part HP; a part at 0 HP breaks its systems and hardpoints (DamageCheck)
- [x] Collisions below `collision_min_speed_mps` do no damage; above it both ships take the same raw damage and a ram takes less (DamageCheck)
- [x] Part damage survives a warp record and a repair clears it (DamageCheck)
- [ ] The pipeline runs within 0.1ms per hit on target hardware
