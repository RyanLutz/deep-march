# Tethers and System Disruption — System Specification
*Tier 2 — System Authority. Status: APPROVED 2026-12-26. Phases E1 to E4 built 2026-12-26; the user test of E4 is open. Cable flight, retract and slack (§6) built 2026-12-28.*

Related: `system-weapons_and_projectiles.md`, `phase-damage_resolution.md`, `system-physics`, `system-loadout.md`,
`system-ship_identification.md`, `docs/ideas/weapons-and-equipment.md`, `docs/ideas/towing.md`.

Items marked **(proposal)** were Claude's choice. The user approved them on 2026-12-26.

> **Changed 2026-12-29 (user).**
>
> - Built (phase 2): the tractor beam is a ship module (§7). It acts on the ship's selected target.
> - Built: the hook is a projectile (`grapple_hook-small`, `grapple_hook_electric-small`). `impact hull` and `impact rock` have an `attach` result with a `CableData`; `impact shield` reflects. The cable values of §5 and §6 are in `CableData`.
> - Built: disruption is `vs_systems` of a damage type (EMP 0.01 per point); `disruption_per_hit` is removed (§4). The small EMP pulse is unchanged. The medium one goes from 0.25 to 0.30 per hit, because its damage is 30.
> - Built: a cable is cut by any `instant` projectile whose damage type hurts a hull.
> - Signals: the id in `tether_attached` and `tether_hook` is the projectile id of the hook; a tractor beam sends `"tractor"` as hardpoint id and source id (`TetherService.TRACTOR`).

## 1. User decisions (2026-12-26)

1. Grapple and tractor beam are similar tools with similar uses, but they are different.
2. Grapple: a physical cable that is fired. It yanks. Enough force breaks it, then it is fired again. It does not
   work while the target's shields are up. An electrified grapple can disable a ship.
3. Tractor beam: a constant force. A ship with more thrust escapes, so EMP it first.
4. Targets of both: ships, wrecks and cargo, asteroids.
5. Break free: shoot the line or the launcher, or pull hard with thrust.
6. Grapple: in a fire group, aimed with the mouse. Tractor beam: target, then press a hotkey.
7. Ships have partial disable effects per system, with sporadic behavior.
8. Shots do not break a tractor beam. Only lasers break cables.

## 2. Rules

- Tethers move bodies only with forces. No code writes position, rotation or velocity (core principle).
- Every tether pulls both ends with equal and opposite force. The heavier body moves less.
- Server only. Clients draw the line and the effects from server state.
- All values are data.

## 3. System disruption

A ship has these systems:

| System | Effect while off |
|---|---|
| `engines` | no translation thrust |
| `steering` | no steering torque |
| `weapons` | cannot fire; turrets do not turn |
| `shields` | shield absorbs nothing and does not regenerate; the shield value is kept |
| `sensors` | detection range falls to a data fraction; the target lock drops |
| `power` | no power regeneration |

Each system has a **disruption** value from 0 to 1. Disruption falls over time (`recover_per_sec`, per size class).

| State | When | Behavior |
|---|---|---|
| Normal | below `sporadic_from` (0.25) | full function |
| Sporadic | from `sporadic_from` to 1 | the system cuts out in short random pulses; more disruption gives a larger off share |
| Disabled | reaches 1 | off, until disruption falls below `restart_below` (0.5) |
| Broken | every part that carries the system is broken (part damage, `phase-damage_resolution.md` §Part damage) | off until a repair; no recovery, no pulses; disruption cannot turn it on |

- Pulse length is random between `pulse_min_sec` and `pulse_max_sec` (0.1 to 0.6 s). The server rolls it.
- Sporadic `engines` stutter. Sporadic `steering` drifts. Sporadic `weapons` skip shots. Sporadic `shields` flicker.
- Disruption never damages hull and never destroys a ship.
- Disruption interrupts a warp charge while any system is sporadic or disabled (user, 2026-12-26). A broken system
  does not (proposal, 2026-12-28: the ship must be able to reach a repair).
- A dead-engine ship keeps its momentum and drifts.
- State lives in one component on the ship. `Ship` and `WeaponComponent` ask it "is this system on now?".
- Not saved: disruption is zero after a load.

**As built (E1):**

- Component `gameplay/entities/SystemDisruption.gd`, one per `Ship`; server only.
- Pulses: at each pulse start the system is off with a chance equal to its disruption.
- `engines` off also stops the flight assist (alignment drag) and the linear drag, so the ship keeps its momentum.
- `sensors` off: the AI detection range is `sensor_range_fraction` (0.25) of normal, an ordered target outside it
  gets no fire (the order stays), and a guided missile launches with no lock. The player has no sensor range yet.
- `weapons` off also holds gimbals, not only turrets.
- A disrupting hit counts as an attack (`ship_damaged` with amount 0).
- A warp to another location rebuilds the ship, so disruption becomes zero.

Sources: EMP (§4), electrified grapple (§6). Later sources (hazards, Null swarms) use the
same call: `disrupt(system, amount)`. Part damage uses `set_broken(system, on)` (state `broken`).

## 4. EMP weapon

- A weapon with damage type `emp`: `vs_shields` high, `vs_hull` 0.
- **(proposal)** Against shields it only drains the shield. A hit with no shield left adds disruption to all systems.
  This matches "no bleed-through".
- **(proposal)** First item: `emp_pulse`, a small and a medium pulse gun, fired like a pulse laser.
- `vs_systems` of the damage type, per point of damage. Larger target size classes scale it down (data).

## 5. Tether base (shared)

| Field | Meaning |
|---|---|
| `range_m` | maximum length at attach |
| `line_hp` | damage a cable takes from lasers before it breaks (cables only) |
| `power_draw_per_sec` | power while attached; no power releases it |

- A tether links a ship hardpoint to any physics body. On a static body only the user's ship moves.
- It ends on: release, break, power empty, launcher or target destroyed, warp of either end.
- One hardpoint holds one tether.
- Only lasers (`energy_beam`, `energy_pulse`) damage a cable: it is a segment that laser hits test against.
  Bullets, missiles and EMP pass it. Nothing damages a tractor beam.
- A launcher is destroyed when the ship part that carries it breaks (part damage, `phase-damage_resolution.md`
  §Part damage, built 2026-12-28). The tether then ends with reason `lost`.

## 6. Grapple

- A hook projectile with a muzzle speed. It can miss.
- It attaches only if the target's shield is 0 or off. A raised shield bounces the hook.
- A shield that regenerates later does not release an attached hook **(proposal)**.
- A hook that hits a ship of the owner's own faction does not attach; it ends as `bounced` **(proposal, 2026-12-27: AI swarms hooked their own ships)**.
- Cable: slack when shorter than its length. When stretched, a stiff spring with damping pulls. This gives the yank.
- Force applies at the hook point, so it can turn the target.
- It breaks when tension passes `break_force`. Hard thrust and speed can do that.
- Reel: hold fire to shorten the cable at `reel_speed_mps`, up to `reel_force` **(proposal)**.
- Release: the key `tether_release` **(proposal)**.
- After a break or release it waits `reload_sec`, then it can fire again.
- **Electrified grapple:** a second item. While attached it adds disruption per second to all systems of the target.

**Cable flight, retract and slack (user, 2026-12-28).** General for every fired tether (`archetype` `grapple`); no
weapon or faction cases.

- While the hook flies, a cable pays out from the launcher to the hook and is visible.
- The hook flies `projectile_lifetime` (the time to reach `range`). If it hits nothing, it stops there: max range.
- A hook that stops at max range, bounces off a shield, or hits a body it cannot hold **reels back** at
  `retract_speed_mps`. The launcher is busy from the shot until the hook is back. Then it can fire again (no
  `reload_sec` for a miss). A miss costs the flight and the retract time.
- **Bounce (user, 2026-12-28).** A hook that hits a body and does not hold (raised shield, own faction, a body it
  cannot hold, a hardpoint that already holds a tether) bounces off. It glances away at the reflected angle (normal =
  from the body centre to the impact point), at `bounce_speed_ratio` x its impact speed. It coasts `bounce_sec`, its
  speed falling linearly to 0; the reel pays out with it, so the cable is slack. Then it reels back as above. The
  launcher stays busy from the shot until the hook is back. The hook never passes `range` from the muzzle. A shield
  flashes through the normal hit path (`shield_hit`, `projectile_hit` `shield`); the bounce adds no effect of its own.
  Values: `data/tether_config.tres` `bounce_*`. Visual and timing only: no physics body, no force.
- On a hit the reel cannot brake at once: for `brake_sec` it keeps paying out, from `muzzle_speed` down to 0. The extra
  cable is slack and bunches up. No reel while it brakes. The cable pulls only when it is stretched past its length.
- Cable length never passes `range`. The player or AI reels in (hold fire) to take up the slack before it pulls.
- The server holds the hook state. Clients see the flight and retract through `tether_hook` and the cable length
  through `tether_tension` (§9).
- The cable view is visual only: its own points on the XZ plane (Verlet, `data/tether_config.tres` `cable_*`), pinned
  to the muzzle and the hook. No joints, no soft body, no physics bodies. The cable spring (above) stays the only
  force. Godot has no rope node.

| Stat (weapon) | Meaning |
|---|---|
| `brake_sec` | the reel pays out this long after a hit |
| `retract_speed_mps` | reel-back speed of a hook that missed or bounced |
| `projectile_lifetime` | hook flight time; `range` / `muzzle_speed` |

## 7. Tractor beam

- A ship module (`content/modules/tractor_beam`, type `utility`). Ship stats: `tractor_range`, `tractor_pull_force`, `tractor_hold_distance`, `tractor_power_per_sec` (while it holds). Its `power_draw` is a constant draw while it is on.
- **Selected target** (`Ship.target_id`, server): the player presses `select_target` (**(proposal)** key R). The detected ship or asteroid nearest the cursor becomes the target (`request_select_target(ship_id, 0)`; an AI commander sends the id). The tether panel shows it. No sensor lock: no selection.
- `tractor_toggle` (**(proposal)** key T) locks on the selected target at once. No cursor aim, no mount and no fire arc.
- It needs the target in range, a sensor lock and energy.
- It works through shields.
- It pulls toward `tractor_hold_distance` with a constant force, with damping near the hold point.
- No tension break. A ship whose thrust is larger than the pull force moves away; beyond the range the beam drops.
- Shots on the beam do nothing. Break free by pulling away. Switching the module off, a lost sensor lock or an empty capacitor also drop it.

**As built (E2, E3):** server node `gameplay/weapons/TetherService.gd`, one per location instance. The hook is a
`ProjectileManager` shot; its impact is the attach point. Shared values: `data/tether_config.tres`. Items:
`grapple-small`, `grapple_electric-small`, module `tractor_beam`. Keys: `tractor_toggle` T, `tether_release` X.

Choices made at build time, not yet approved:

- **(proposal)** The tractor target is the detected ship or asteroid nearest the aim point, within
  `pick_radius_m` (plus the body radius). Pilot mode has no other target selection. Stations are not targets.
- **(proposal)** `tractor_toggle` releases only tractor beams. `tether_release` releases all tethers of the ship.
- **(proposal)** A hook or lock counts as an attack (`ship_damaged` with amount 0).
- **(proposal)** Cable length is the distance at attach, from `reel_min_m` to `range_m`.
- ~~`reload_sec` also applies to a hook that misses.~~ Replaced 2026-12-28 (user): a missed hook reels back (§6).
- A hook miss is detected `hook_miss_grace_sec` (config) after its flight time, so an impact in the last physics step
  still counts.
- **(proposal)** The owner's own lasers do not cut its cable. A laser passes through a cable. A hit within
  `cut_end_margin_m` of a cable end does not count.
- **(proposal)** `weapons` off: no fire, no reel, no new lock; an attached tether stays. `sensors` off also drops a
  tractor beam (§3: the lock drops).
- **(proposal)** The tractor pushes the target out when it is nearer than the hold distance. An asteroid holds at
  the hold distance plus its radius.
- **(proposal)** A warp ends a tether when the transit starts, not during the charge.

## 8. Data

- Grapple, electrified grapple and tractor beam are items on a hardpoint, in `content/weapons/<id>/weapon.tres`, with
  `archetype` `grapple` or `tractor`. A tractor beam is never in a fire group.
- Disruption values: `data/disruption_config.tres`.
- New damage type: `data/damage_types/emp.tres`.

## 9. Signals (instance `LocationEventBus`)

| Signal | Meaning |
|---|---|
| `tether_attached(owner, hardpoint_id, body)` | a hook or beam took hold |
| `tether_ended(owner, hardpoint_id, reason)` | released, broken, cut, bounced, no power, lost, warp, refused lock |
| `tether_tension(owner, hardpoint_id, ratio, length_m)` | cable tension and cable length, to all, `tension_report_hz` |
| `tether_hook(owner, hardpoint_id, weapon_id, state, point, velocity)` | hook `fired` (point = muzzle, velocity = hook velocity), `bounced` (point = impact, velocity = glance velocity) or `retract` (point = where the hook stopped) |
| `system_state_changed(ship, system, state)` | normal, sporadic, disabled or broken |

As built, `tether_attached` also carries the hook point and the weapon id. These signals and
`system_state_changed` are mirrored to `GameEventBus` for the client. A bounce sends `tether_hook` `bounced` (and
`tether_ended` `bounced` for a shield or own-faction ship), then `tether_hook` `retract` after `bounce_sec`; the cable
view stays until its retract ends. A miss sends only `tether_hook` `retract`.
`request_tether` carries the hook origin and velocity (2026-12-28).

Player input goes through `GameEventBus` requests and the `RequestRouter` ownership check.

## 10. Player feedback

- HUD: each disrupted system with its state; tether state and cable tension.
- World: cable or beam line; electric arcs on a disrupted ship.
- Arcs (built 2026-12-26, user): jagged, flickering lines over the hull while any system is sporadic or disabled.
  More disruption gives more arcs. A raised shield that absorbs the EMP shows none. Visual only; tunables in
  `data/disruption_config.tres` (`arc_*`). Code: `gameplay/effects/DisruptionArcs.gd`.

- As built (E4): line `gameplay/effects/TetherView.gd`; HUD panel `ui/pilot/TetherPanel.gd`, right of the mode tag.

## 11. Build phases

| Phase | Contents | Done when |
|---|---|---|
| E1 | disruption component, `emp` damage type, EMP gun | headless check: states, recovery, each system effect |
| E2 | tether base, grapple, electrified grapple | headless check: shield bounce, equal force, break, disable |
| E3 | tractor beam | headless check: pull, hold, escape by thrust |
| E4 | HUD and visuals | the user tests in `test_hub` |

`PhysicsOnlyCheck` gains no new lines. Performance metric: `Physics.tethers`.

## 12. Not in this build

- Boarding, towing to a station, salvage rules.

Built later (2026-12-27): AI use of EMP, grapples and the tractor beam through commander order tools
(`system-ai_commander.md` §12 "Tools"); cargo demand (`system-economy/system-cargo_demand.md`).
