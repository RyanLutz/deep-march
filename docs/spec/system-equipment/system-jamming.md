# Jamming
*Tier 2 — System Spec. Status: APPROVED 2026-12-27 (user: "All signatures"). J1 to J3 built 2026-12-27
(`test/BehaviorCheck.tscn`). §7 gives the rules as built.*

Related: `system-sensors/system-ship_identification.md` (detection, draft), `system-ai/system-ai_commander.md`
(a commander knows only what its ships detect), `system-tethers_and_disruption.md` (disruption).

> **Changed 2026-12-29 (user). Built (phase 2).** Where the text below differs, this note wins.
>
> - Modules have no `size`: the types are `sensor` (small jammer), `jammer_medium`, `jammer_large`, `jammer_capital`. Fit power is removed; `power_draw` is a constant draw per second, and a running jammer drains `jammer_power_per_sec` on top. An empty capacitor switches the jammer off and stops the counter module.
> - A guided projectile has `jam_resistance` 0 to 1 (`../system-weapons/system-projectile_data.md` §4). Built 2026-12-29.

## 1. User decision (2026-12-26)
A jammer can take away radar contacts, target lock, escort and fleet orders, and warp. Which of these it does
depends on how capable the jamming system is.

## 2. Levels (proposal, approved 2026-12-27)
| Level | Module size | Adds |
|---|---|---|
| 1 | small | radar: contacts fade to unknown pips; decoy contacts |
| 2 | medium | no target lock, no guided seeking, turrets lose aim on the hidden ship |
| 3 | large | fleet and escort orders do not reach jammed ships; they keep the last order |
| 4 | capital | no warp charge (interrupts a charge in progress) |

Each level includes the lower ones.

## 3. Rules (proposal, approved 2026-12-27)
- A jammer is an internal module with `level`, `radius_m`, `power_per_sec`. It is off until switched on.
- It affects hostile ships inside the radius. Friendly ships are not affected. Two jammers do not add; the
  highest level counts.
- While it runs, the jamming ship is visible as a source at twice the radius (a bearing, not a position).
- Counter: a sensor module has `counter_level`; it lowers the effective level. A disrupted `sensors` or `power`
  system on the jamming ship stops it.
- Jamming changes knowledge and permissions only. It never writes motion.
- The server decides which ships are jammed; a client gets only the contacts it may see.

## 4. Data and signals
Module `.tres` fields above, `data/jamming_config.tres` (decoy count, fade time). Signal
`ship_jam_level_changed(ship, level)` on `LocationEventBus`. Performance metric `Sensors.jamming`.

## 5. Build phases
J1 jammer module, levels 1 and 2. J2 levels 3 and 4. J3 counters, decoys, AI use (commander ability `jammer`).

## 6. Open
The map and radar range values come from the ship identification spec, which is not built.

## 7. As built (2026-12-27)

Items marked **(proposal)** are Claude's choices at build time. They wait for the user's approval.

**Modules.** Category `sensor` (they fit the sensor slots that the kits already have). Stats are ship stats
(`ShipFactory` adds module stats): `jammer_level`, `jammer_radius_m`, `jammer_power_per_sec`; a counter module
has `counter_level`.

| Item | Size | Level | Radius | Power per s | Fit power | Price |
|---|---|---|---|---|---|---|
| `jammer-small` | small | 1 | 2500 m | 4 | 3 | 4000 |
| `jammer-medium` | medium | 2 | 3000 m | 8 | 6 | 9000 |
| `jammer-large` | large | 3 | 4000 m | 14 | 10 | 18000 |
| `jammer-capital` | large | 4 | 6000 m | 25 | 16 | 40000 |
| `sensor_suite-small` | small | counter 1 | | | 3 | 3000 |

- **(proposal)** `Fit` has no capital size, so `jammer-capital` is a large module. Its fit power and price
  keep it off small ships.
- **(proposal)** Two jammer modules on one ship add their stats like every module stat. Ships carry one.

**Server.** `gameplay/weapons/JammingService.gd`, one per location instance.
- `request_jammer_toggle(ship_id)` on the instance bus switches `Ship.jammer_on` of a ship with a jammer.
- Every `tick_sec` (0.25 s): a running jammer drains `jammer_power_per_sec` from the capacitor; with no power it
  switches off. It works only while its `sensors` and `power` systems are on. For each ship inside the radius of a
  working jammer whose faction is hostile to it (`FactionData.hostile(jammer, ship)`), the level is the highest
  jammer level minus the ship's `counter_level`. `Ship.jammed_level` holds it. A change emits
  `ship_jam_level_changed(ship, level)`.
- A switch emits `jammer_switched(ship, on, radius_m)` to every peer (the source bearing). A peer that enters
  the location gets the running jammers.

**Effects.**
- Level 1 (client HUD): while the own ship is jammed, the radar, the ship pips and the local map draw every ship
  inside the radius of a running jammer (not own ships) as an unknown pip, and add `decoy_count` unknown pips at
  random points in that radius; they move to new points every `decoy_shift_sec`. The radar draws a bearing mark on
  its edge for each running jammer within `source_factor` (2) × its radius. The HUD tether panel shows
  `JAMMED  LEVEL n`.
- Level 2: `Ship.has_lock()` is false. As with `sensors` off: AI ships fire at a target only inside
  `sensor_range_fraction` of their detection range, a tractor beam cannot lock and drops, a guided missile launches
  with no lock.
- Level 3: `RequestRouter` drops tactical orders for a jammed ship (refusal `jammed`); the ship keeps its order.
- Level 4: `WarpDrive` interrupts a charge with the reason `jammed`.

**(proposal)** Choices:
- "Fade" is instant; `decoy_shift_sec` replaces the fade time.
- A jammed AI ship has no radar, so level 1 changes nothing for it.
- Level 3 covers player tactical orders only; escort formation flight and AI commander orders still reach the ship.
- "Turrets lose aim": AI ships lose fire (level 2 rule above). A player's turrets aim at the cursor and are not
  changed.
- Snapshots are not filtered per peer: a client still holds the positions of masked ships; it does not draw them
  as known. **ponytail:** the per-peer contact filter waits for the ship identification spec.
- The player has no jammer key yet. A key needs a new `project.godot` input action while the editor is open
  (CLAUDE.md rule). AI groups switch jammers with the commander (`system-ai_commander.md` §12, order `jammer`).

**Data.** `data/jamming_config.tres` (`JammingConfig`): `tick_sec`, `decoy_count`, `decoy_shift_sec`,
`source_factor`.

**Signals** (`LocationEventBus`): `request_jammer_toggle(ship_id)` [I] Commander → JammingService;
`ship_jam_level_changed(ship, level)` [I+M owner]; `jammer_switched(ship, on, radius_m)` [I+M].

**Saved state.** None: jammers are off and jam levels are 0 after a load.

**Check.** `test/BehaviorCheck.tscn` (`-- --only jam`): levels, hostile only, highest counts, counter, power,
disrupted sensors stop it, lock lost at level 2, orders refused at level 3, warp interrupted at level 4.

## 8. Systems protocol answers (CLAUDE.md, 2026-12-27)
- More like this later: yes (stealth, ECM pods, sensor buoys). Jamming is general: any module with
  `jammer_level` / `jammer_radius_m` / `jammer_power_per_sec` jams, any with `counter_level` counters; the level
  effects are by level, not by module or faction. A later stealth or ECM effect reuses the jam level and
  `JammingService`.
- Similar systems checked: `SystemDisruption` (system-tethers_and_disruption.md) is damage to one system with
  recovery and hysteresis; jamming is a live area level that ends when the jammer stops. Not folded in
  **(proposal)**; both meet in `Ship.has_lock()` (sensors on and jam level below 2).

