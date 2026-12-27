# Carrier docking (docking bays on ships)

Status: written 2026-12-27. User approved the build (2026-12-27: "Yes and build it"). Built 2026-12-27 (C1 to C4, see §9 As built).
Items marked (proposal) are Claude's choices; the user can change them.
Base spec: `system-docking.md`. Its rules apply unless this file says otherwise.
Idea: `docs/ideas/carrier-docking.md`.

## 1. Goal

A small ship docks on a ship that has bays, at any carrier speed, flown by the autopilot
with thrust. The docked ship rides with the carrier and undocks on request.
The physics-only rule applies: no code writes a position, rotation or velocity for motion.
The one allowed write is the spawn state of the launched ship.

Carriers are not a pirate feature. Any ship of any faction is a carrier when its class data
lists bays (user, 2026-12-27).

## 2. Data

- Class data (`ship.tres`) lists bays (as built, proposal: kit ships use the class data too; per-part bays are not built). A bay has:
  point and outward direction in ship (part) space, `ship_class_max`, capacity (ships).
- `data/carrier_config.tres` (`CarrierConfig`): capture distance, capture relative speed,
  capture heading error, lane length, chase timeout, repair rate (hull and disrupted
  systems per second), launch speed, escape chance, escape hull fraction, request range.
  All first values are (proposal).
- First carriers (proposal): Civic Sovereign (player test), Corsair Man-o'-War pads,
  Rust Doomsday deck. Capacity and `ship_class_max` from the size of the bay.

## 3. Rules

1. Only a ship smaller than the carrier docks, and only when a bay of `ship_class_max` at
   or above its size class has free capacity. Smallest bay that fits wins.
2. The carrier must be owned by the same player, or be of a friendly faction (proposal). Friendly = the carrier faction's `stance_to(ship faction)` is `friendly` (as built).
3. Request: the player selects the carrier and presses the dock key (as built, proposal: there is no Pilot-mode target selection, so the dock key takes the nearer of the nearest station and the nearest ship with bays; Tactical right click on the carrier selects it). Escorts follow the
   leader, as at a station. A carrier never docks on a carrier (proposal).
4. Approach: each physics step the bay point and velocity (with the carrier's yaw rate)
   are computed on the server. The AI pilot gets a goal to reach the lane behind the bay
   and then close on the bay, matching velocity, with thrust only.
5. Capture: position, relative speed and heading error all inside the margins. The ship
   then leaves the world and the carrier stores it. Outside the margins at the bay, the
   ship breaks off, goes back to the lane start and tries again. Chase timeout cancels
   (`timeout`). Player thrust cancels, as at a station.
6. The carrier is not slowed or steered by docking.
7. Docked: the record rides with the carrier, through cruise, warp and gate jumps.
   It adds no mass (proposal).
8. Undock: the ship is spawned at the bay with the carrier's velocity at that point plus
   the launch speed outward, then flies clear with thrust.
9. A player whose ship is docked sees the carrier with the camera and can undock. (As built, proposal: a docked player stays in the location; a carrier that leaves the location does not take the player's view with it, see §9.)
   The carrier keeps its own orders or AI (proposal). A player docked in their own
   carrier gives it no flight input while docked (proposal).
10. Carrier destroyed: each docked ship escapes with `escape chance`; an escaped ship
    launches with `escape hull fraction` of its hull. Others are lost like a destroyed
    ship (same player loss path).
11. Saved state: docked records are kept with the carrier, not with the location instance.
    Add the row to `system-saving.md` §3.

## 4. Services while docked

- Repair: hull and disrupted systems recover over time.
- Rearm and refit: the loadout screen works on a docked ship, with items from the
  carrier's cargo hold. No buying or selling.
- Crew transfer: waits for the crew system (`system-crew_and_boarding.md`, draft).

## 5. Phases

| Phase | Content |
|---|---|
| C1 | Bay data, config, server request / capture / store / undock, headless check |
| C2 | Autopilot chase of a moving, turning carrier; escorts |
| C3 | Player input, prompt, HUD (distance, relative speed), bay lights, docked view, undock |
| C4 | Ride along (warp, jump, cruise), repair, refit, carrier loss |

## 6. Reuse

`DockingService`, `ShipTransfer`, the dock request and undock request signals, the
station dock prompt and HUD. A carrier is a dock host next to a station; do not copy
the docking service.

## 7. Checks

`test/CarrierDockCheck.tscn` (headless): refusals, capture inside margins only, chase of a
carrier that flies straight and one that turns, undock velocity, ride along through a warp,
repair, refit, carrier loss. `test/CarrierDockLiveTest.tscn`: windowed, playable,
`-- --start test_hub`, with `--shots <dir>`.

## 8. Out of scope

Boarding through bays, enemy use of bays, raid fleets launching from carriers,
docking animation, visible parked ships.

## 9. As built (2026-12-27, phases C1 to C4)

Code: `gameplay/world/CarrierDock.gd` (child of `DockingService`, one per instance), bay goal in
`AIPilot._bay_fly`, `CarrierConfig` (`core/resources/CarrierConfig.gd`, `data/carrier_config.tres`),
`ShipDefinition.bays`, `Ship.bay_records`. Checks: `test/CarrierDockCheck.tscn` (headless, run with
`--fixed-fps 60`) and `test/CarrierDockLiveTest.tscn` (windowed).

- **Dock key.** A carrier is a dock host with the key `ship:<net_id>`. `request_dock`,
  `request_tactical_dock`, `dock_requested`, `undock_requested`, `dock_state_changed`,
  `PlayerRecord.docked_at` and the economy request check are reused unchanged. `DockingService`
  routes keys that start with `ship:` to `CarrierDock`. No new signal.
- **Bay data (proposal: class data only).** `ShipDefinition.bays`:
  `[{point: Vector3, out: Vector3, class_max: StringName, capacity: int}]` in ship space. Kit ships
  use the class data too; bays per kit part are not built.
  Civic Sovereign: one stern bay, fighter, 2 ships. Corsair Man-o'-War: two stern pads, fighter,
  2 ships each. Rust Doomsday: one stern deck, corvette, 3 ships.
- **Request.** Refusals (`free` reasons): `unknown_station` (no carrier with that id),
  `no_landing_dock` (no bays), `carrier_on_carrier`, `too_far` (`request_range_m`),
  `unknown_size_class`, `too_large` (not smaller than the carrier), `not_friendly` (not the same
  owner and the carrier faction's stance to the ship faction is not `friendly`), `no_berth` (no bay of
  that size with room). The carrier itself in its owner's escort queue is skipped with no message.
  Bay choice: smallest `class_max` that fits and has room, then the lower index.
- **Approach (C2).** One ship per bay flies in (`approaching`); the others hold places
  `wait_spacing_m` apart behind the lane start (`requested`, `ahead` = place). Goal
  `{mode: "bay", carrier, bay, hold, slot}`; the pilot reads the carrier node each physics step:
  bay point, outward direction and point velocity (linear velocity + yaw rate × arm). Phase 1: to the
  lane start (`lane_length_m` out from the bay), moving with the carrier, with a detour point beside the
  carrier when the line crosses its route circle (farthest bay point + `route_clearance_m`). Phase 2
  (within `lane_arrive_m`, slower than `lane_arrive_speed` relative): in to the bay point, matching its
  velocity, nose in.
- **Capture and break-off.** Capture inside `capture_distance_m`, `capture_rel_speed` and
  `capture_heading_deg`. (proposal) "At the bay" = inside the capture distance and on or past the
  bay plane (`(pos − point) · out ≤ 0`); there, outside the margins, the ship breaks off: the same goal
  is pushed again and the pilot starts at phase 1. The chase timeout runs from the lane grant.
- **Docked.** The record (station record keys; `station_key` = carrier key, `berth` = bay) is stored in
  `Ship.bay_records` of the carrier. `ShipTransfer.capture` / `rebuild` carry it as `bays`, so it rides
  through cruise, in-system warp and jumps with no other code. No mass is added.
- **Undock.** `request_undock` marks the record (escorts with the same leader too). One launch per bay
  per physics step while no other ship is within `launch_clear_m` of the bay point. Spawn state: bay
  point, nose out, velocity = bay point velocity + `launch_speed` × out. A `leave` goal flies it out;
  the entry ends at `launch_done_m` (`free`, `undocked`) or after `launch_timeout_sec`.
- **Services (C4).** Repair: `repair_hull_per_sec` while docked, up to the hull maximum.
  (proposal) Disrupted systems: the record holds none, so a launched ship starts with all systems clear.
  Refit: `request_fit` works with the carrier key; items come from and go to the carrier's hold
  (`Ship.cargo` item entries; the hold volume of the carrier is not checked for removed items).
  Buy, sell and item move answer `no_service`. Crew transfer: not built (no crew system).
- **Carrier loss.** Each record escapes with `escape_chance` and launches at its bay with
  `hull × escape_hull_fraction`; the others go through `PlayerRecord.on_ship_destroyed` of every record,
  `docked_at` is cleared and the owner gets `free` / `destroyed`. Approaches to the carrier end (`lost`).
- **Player (C3).** Dock key G: the nearer of the nearest station (edge distance) and the nearest
  other ship with bays (`request_range_m`). Prompt `G  DOCK · <CARRIER>` within `prompt_range_m`.
  Panel: `DOCKING <CARRIER> · BAY n · <CLASS>`, `HOLDING · n AHEAD` or `MATCHING CARRIER`, distance
  to the bay, relative speed, autopilot line. Drawn: lane from its start to the bay point, ring of the
  capture distance, edge arrow; all from the carrier replica each frame. Docked: the camera follows
  the carrier; the station screen shows the carrier name, `CARRIER`, credits, hold, UNDOCK, and one
  `HANGAR` row that opens the FLEET (loadout) tab. Tactical: right click on a non-enemy ship with bays
  (not in the selection) sends `request_tactical_dock(selection, "ship:<id>")`.
- **Performance.** `Docking.carrier` (per physics frame, per instance, while entries or loaded
  carriers exist); transfers use `Docking.transfer`.
- **Not built.** Bay lights (dropped for now); a player docked in a carrier that leaves the location
  (the docked player's `rec.bus` does not follow the carrier: proposal, open); docking with a carrier
  in cruise (the chaser is not in cruise: a cruising carrier outruns it); visible parked ships.
