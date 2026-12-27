# Jamming
*Tier 2 — System Spec. Status: DRAFT 2026-12-26, not approved, not built.*

Related: `system-sensors/system-ship_identification.md` (detection, draft), `system-ai/system-ai_commander.md`
(a commander knows only what its ships detect), `system-tethers_and_disruption.md` (disruption).

## 1. User decision (2026-12-26)
A jammer can take away radar contacts, target lock, escort and fleet orders, and warp. Which of these it does
depends on how capable the jamming system is.

## 2. Levels (proposal)
| Level | Module size | Adds |
|---|---|---|
| 1 | small | radar: contacts fade to unknown pips; decoy contacts |
| 2 | medium | no target lock, no guided seeking, turrets lose aim on the hidden ship |
| 3 | large | fleet and escort orders do not reach jammed ships; they keep the last order |
| 4 | capital | no warp charge (interrupts a charge in progress) |

Each level includes the lower ones.

## 3. Rules (proposal)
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
