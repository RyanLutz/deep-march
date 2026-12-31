# Docking (first iteration)
*Tier 3 — Implementation Spec. Status: written 2026-12-02, owner decisions applied (§18). D1 (server core), D2 (AI flight, procession) and D3 (player input, approach HUD) built 2026-12-02/04; D4 not built. Parent spec:
`system-stations.md` §10, §10.1, §10.2, §13.5 (build step S8). Source: user design intent
2026-12-02 (docking first iteration).*

Related: `system-physics/system-physics_and_movement.md §2.1` (physics-only rule),
`system-locations/system-warp_transition.md §5` (`ShipTransferRecord`),
`system-netcode/system-netcode.md` (authority, events), `system-netcode/system-command_input.md`
(N-20), `system-ai/system-ai_pilot.md` (goals), `system-tactical_mode/system-fleet_command.md`
(escort queue, away on orders), `system-game_event_bus/SIGNAL_CATALOG.md`.

---

## 1. Overview and goals

A ship asks a station to dock. The server gives the ship a landing berth. The ship's autopilot flies
it to the start of the berth lane (the "runway") and then drives it in slowly, with thrust. Any thrust
input by the player interrupts the docking procedure (owner decision, 2026-12-02). At the hold point the ship leaves the world and the station stores it.
While docked, the player sees the services of the station. On undock the server builds the ship
again at the berth exit, and the ship flies out with thrust.

Goals:

- Prove the loop request → approach → docked → services list → undock.
- Obey the physics-only rule. Only thrust moves a ship. The one body write is the spawn state of
  the undocked ship (allowed, §11).
- Reuse what exists: the warp transfer record and `ShipFactory.spawn_ship` with the same
  `net_id`, the AI pilot braking, the request router ownership check, the owner event path.
- Server authority. Clients send requests only.
- Do not break warp, formation, the escort queue, tactical orders or snapshots.

Out of scope: what each service does, berth damage (S4), station ownership, faction relations,
world save, interiors, a docking animation.

---

## 2. Vocabulary

| Term | Meaning |
|---|---|
| Landing berth | A `BerthDefinition` with `kind = landing` on a module whose `functions` has `landing`. Construction berths are never used here. |
| Lane | The straight line from the lane mouth to the hold point of a berth. The layout keeps `approach_cells` of it free of modules (`system-stations.md §5.1` rule 9). |
| Lane mouth | The point on the lane axis, outward from `entry`, just outside the station's nav circle (§4.3). Ships reach it by a group path; from it they fly straight to the hold point. |
| Lane holder | The one ship that may use a lane now (approaching or undocking). |
| Size class | A `StringName` from `StationConfig.ship_size_order`. Its rank is its index in that list. |
| Procession | The ordered ships of one dock request (leader first). They keep their order. |
| Column | The wait points of the ships that wait for lanes, on the axis of the leader's lane. |
| Stored ship | A ship record held by the station while the ship is docked. |
| Station key | `"<location id>#<n>"`, the same on server and client (`system-stations.md §13.5`). |
| DockingService | The new per-instance server node that owns all docking state (§6). |

---

## 3. Data

### 3.1 `ShipDefinition.size_class` (new)

```gdscript
## Size class for docking (system-docking.md §3.1). One of StationConfig.ship_size_order.
@export var size_class: StringName = &""
```

- Size codes: `system-ship.md` §13.1. Below, "fighter berth" means S2 and "corvette pad" means S4. The first list was: `content/ships/axum-fighter-1/ship.tres`: `fighter`. `content/ships/corvette_patrol/ship.tres`:
  `corvette`.
- `class_type` stays. It is a display word for the name vocabulary. Decision: a new field, because
  `class_type` is free text and the size order must be exact data.
- `ContentRegistry` warns at load when `size_class` is empty or not in `ship_size_order`.
  Such a ship is refused with `unknown_size_class`.

### 3.2 `StationConfig` — new group "Docking" (`data/station_config.tres`)

| Field | Type | First value | Meaning |
|---|---|---|---|
| `ship_size_order` | `Array[StringName]` | `S0` to `S7` (`system-ship.md` §13.1) | Ordered size classes, small to large (`system-stations.md §10.2`) |
| `service_functions` | `Array[StringName]` | `landing, repair, refuel, market, storage, construction, ore_processing, manufacturing, survey, outfitting, habitat` (`habitat` = CREW tab, hire crew, system-crew_and_boarding.md §3) | Module functions that the services screen shows. Other functions (`structure`, `power`, `command`, ...) are not services. |
| `dock_request_range_m` | `float` | 10000 | A dock request is refused when the leader is farther than this from the station edge (`nav_radius`) |
| `dock_prompt_range_m` | `float` | 2000 | The dock prompt and the dock lights show within this distance of the station edge (§12.5, §12.6) |
| `dock_tolerance_m` | `float` | 10 | The ship docks when it is this close to the hold point ... |
| `dock_tolerance_speed` | `float` | 3 | ... and slower than this (m/s) |
| `lane_call_distance_m` | `float` | 2000 | A ship gets its lane only when it is this close to the lane mouth |
| `lane_release_distance_m` | `float` | 400 | The next ship may take a lane when its holder is this close to the hold point (§7.2 rule 1) |
| `lane_hold_timeout_sec` | `float` | 300 | A lane holder that does not dock in this time is cancelled (`timeout`) |
| `mouth_clearance_m` | `float` | 100 | Lane mouth distance outside the station's nav circle |
| `dock_ring_clearance_m` | `float` | 200 | Docking ring distance outside the station's nav circle (§4.5) |
| `dock_ring_step_deg` | `float` | 20 | Angle between two waypoints of the docking ring (§4.5) |
| `procession_spacing_m` | `float` | 150 | Distance between two wait points of a column |
| `undock_exit_speed` | `float` | 10 | Spawn speed of an undocked ship along the lane, out (capped by the ship's top speed) |
| `undock_exit_clearance_m` | `float` | 40 | No other ship may be this close to the hold point at the undock spawn |
| `undock_spacing_m` | `float` | 150 | In an OUT lane, the next ship spawns when the ship before it is this far from the hold point (§7.5) |
| `undock_clear_m` | `float` | 300 | The undocked ship releases the lane at this distance from the exit point |
| `undock_timeout_sec` | `float` | 30 | ... or after this time |

### 3.3 `BerthDefinition` — one new static helper (no new fields)

```gdscript
## Speed limit (m/s) at distance d from the hold point. Bands are far to near; the band with the
## smallest distance that is still >= d applies. INF when d is beyond the farthest band.
static func limit_at(bands: Array, d: float) -> float
```

The AI pilot flies within the bands (every dock is flown by the autopilot). The client HUD uses the
same function to show the current limit. The hold tolerance (§3.2) is the gate.

### 3.4 Berth runtime data (in `Station`, server and client)

`Station.landing_berths() -> Array[Dictionary]`, computed once on first call, cached. One entry per
landing berth of every module, in module order then berth order. The index in this array is the
**berth index** used everywhere in this spec.

| Key | Type | Meaning |
|---|---|---|
| `module` | `int` | Module index in the layout |
| `berth` | `int` | Index in `StationModuleDefinition.berths` |
| `def` | `BerthDefinition` | The data |
| `rank` | `int` | Rank of `def.ship_class_max` in `ship_size_order` (−1 = unknown: the berth is skipped with one warning) |
| `entry`, `hold`, `exit` | `Vector3` | World points (instance space, y = 0): `transform * module_transform(module) * point` |
| `out` | `Vector3` | Unit vector, `(entry − hold)` normalized: out of the berth along the lane |
| `mouth` | `Vector3` | §4.3 |
| `reachable` | `bool` | The segment `entry → mouth` crosses no module cell (§4.3) |

Lane runtime state lives in `DockingService` (§6.2), not in `Station`.

### 3.5 Stored-ship record

A stored ship is a `ShipTransferRecord` (`system-warp_transition.md §5`) plus five keys:

| Key | Meaning |
|---|---|
| (all transfer keys) | `net_id`, `is_player`, `owner_peer`, `class_id`, `variant_id`, `faction`, `hull`, `shield`, `power`, `heat`, `loadout`, `ai_profile`, `fleet`, `enemy` (`offset` is not used) |
| `station_key` | Station that stores it |
| `berth` | Berth index it docked at (its undock exit) |
| `leader_id` | `net_id` of its procession leader (its own id when it led) |
| `seq` | Order number of its dock request (undock procession order) |
| `docked_ms` | Server time of the dock |

- **Where it lives:** `DockingService._stored: Dictionary` station key → `Array[Dictionary]` in
  dock order. The service is a node of the instance, so the stored ships belong to the instance
  (rule 14, instance isolation).
- **Save:** there is no world save (`system-netcode.md §1`). Stored ships live as long as the
  instance. A docked player keeps the instance `ACTIVE` (§9.3). An instance that stores ships of a
  **connected** player is never freed: it may sleep, but `LocationManager` skips the free step while
  `DockingService.stores_ships_of_connected_peer()` is true (owner decision Q4). Ships of a peer that
  has left are removed at the end of its grace (§10), so they cannot keep an instance alive.
- **No limit** on stored ships (`system-stations.md §10.1`).
- Stance and escort membership are not copied: they stay in `PlayerRecord` under the same
  `net_id`, as for a warp.

### 3.6 `PlayerRecord.docked_at` (new, server)

`var docked_at: String = ""`: the station key while the peer's controlled ship is stored. Set and
cleared only by `DockingService`. `RequestRouter` reads it to refuse a warp (`docked`).

---

## 4. Geometry

### 4.1 Berth choice (server, at the request)

For one ship of rank `r` (rank of its `size_class`):

1. Candidates = `landing_berths()` entries with `reachable` true, `Station.module_working(module)`
   true, and `rank >= r`.
2. No landing berth exists at all (or none is reachable and working): refuse `no_landing_dock`.
   Landing berths exist but none fits: refuse `no_berth`.
3. Prefer a berth that is **not in use**. A berth is in use when a ship of any entry (requested,
   approaching, undocking) has it, or an earlier ship of this request took it (user 2026-12-09: one
   lane serves one ship at a time, so a procession on one berth docks one ship after the other).
   Among those, take the smallest `rank`. Ties: the nearest, measured from a **reference point**:
   - leader: the ship position to the berth `mouth`;
   - other ships of the procession: the leader's berth mouth to the berth mouth (the leader's
     own berth has distance 0). Decision: this keeps the fleet on the leader's side of the station.
     If every fitting berth is in use, the ships share berths and wait for the lane (§4.4).
4. Remaining ties (same distance): the lower berth index.

Pure helper: `DockingService.choose_berth(berths: Array, rank: int, from: Vector3) -> int` (an optional `"taken"` key on an entry marks it in use)
(berth index or −1). The reasons come from the caller.

### 4.2 Speed band

`BerthDefinition.limit_at(def.speed_bands, hold.distance_to(ship))` (§3.3).

### 4.3 Lane mouth and reachability

- Circle = `Station.nav_center()`, radius `Station.nav_radius + mouth_clearance_m`.
- `mouth` = the first point `entry + out × t` (t ≥ 0) outside that circle. If `entry` is already
  outside, `mouth = entry`.
- `reachable` = no sample point on `entry → mouth` (step `grid_unit / 4`) lies in a cell that a
  module occupies (station frame, `StationLayout.placed_cells`). The layout rule 9 only keeps
  `approach_cells` free; past that, another module can stand on the lane axis. Such a berth is
  not offered.
- Why a mouth: `GroupPath.first_block` skips a circle that contains an end point. A path straight
  to `entry` (inside the station circle) would cross the station. A path to the mouth (outside)
  goes around it.

### 4.4 Column (wait points)

- The **anchor** of a procession is the berth of its first accepted ship.
- Column of anchor berth B = every ship in state `REQUESTED` whose procession anchor is B, sorted
  by (`seq`, index in procession).
- Wait point of the ship at rank k (0 = first) = `B.mouth + (B.out × (k + 1) + B.out × UP) × procession_spacing_m`.
  The column stands one spacing to the side of the lane axis, so leaving ships fly out past it
  (user 2026-12-13, §7.5).
- Facing at the wait point = `−B.out` (toward the station).
- The column is recomputed on every state change at B. A ship gets a new goal only when its wait
  point changes.

### 4.5 Docking ring (user 2026-12-08)

Docking flight uses `AIProfile.dock_thrust_fraction` (1.0, more than the normal autopilot fraction) for
every leg: a dock is the one autopilot job that should be fast (user 2026-12-09).

An invisible circle around each station: centre `nav_center()`, radius `nav_radius + dock_ring_clearance_m`.
It is outside the lane mouths (§4.3), so a ship on the ring does not cross a ship that stops at a mouth.
A docking ship does not take a straight path past the
station. It flies:

1. to the nearest point of the ring,
2. along the ring, the shorter way, to the angle of its target (lane mouth or wait point),
3. to the target.

The waypoints are `dock_ring_step_deg` apart. Each segment also goes through the obstacle planner
(asteroids). The speed on the ring is `sqrt(a × (radius − nav_radius))` (`a` = braking acceleration),
so the turn stays outside the station. The ship slows to that speed before it reaches the ring.

---

## 5. State machine of a ship

States (server, `DockingService`): `FREE` (no entry), `REQUESTED`, `APPROACHING`, `DOCKED`,
`UNDOCKING`. The client gets every change of its own ships (§8.3).

```
          request accepted               lane granted                  hold tolerance met
FREE ─────────────────────▶ REQUESTED ─────────────────▶ APPROACHING ────────────────────▶ DOCKED
 ▲  ◀── refused (reason)       │                            │                               │
 │  ◀── cancel / destroyed ────┴────────────────────────────┘                               │ undock request,
 │                                                                                          │ lane free, exit clear,
 │  ◀── clear of exit / timeout / destroyed ─── UNDOCKING ◀── spawn at exit ────────────────┘ predecessor out
```

| From | To | Trigger | Actions |
|---|---|---|---|
| FREE | REQUESTED | `dock_requested` accepted for this ship (§7.1) | Entry made, berth chosen, `seq` set. AI-flown ship gets goal `wait`. Owner gets `requested`. |
| FREE | FREE | Request refused | Owner gets `free` with the reason. |
| REQUESTED | APPROACHING | Grant rule (§7.2) | Lane holder = ship. AI-flown ship gets goal `lane`. Owner gets `approaching`. |
| REQUESTED | REQUESTED | Column changed | New wait point goal; owner gets `requested` again with `ahead`. |
| APPROACHING | DOCKED | Hold test (§7.3) passes | Record stored, ship freed, lane free at once. Owner gets `docked`. Controlled ship: `docked_at` set. |
| REQUESTED, APPROACHING | FREE | `request_tactical_stop` / `_move` / `_attack` names the ship (also N-20 takeover: any thrust or strafe input on the player ship; and a warp request, which emits a stop) | Lane freed if held. Goal cleared. `navigation_order_completed` (clears "away"). Owner gets `free`, `cancelled`. If the ship is a procession leader, the rest of its procession is cancelled too, and its ships already docked undock (§10). Decision: the fleet follows its leader. |
| APPROACHING | FREE | `lane_hold_timeout_sec` passed | As cancel, reason `timeout`. |
| REQUESTED, APPROACHING | FREE | `ship_destroyed` | Lane freed. Reason `destroyed`. The procession carries on without it. |
| REQUESTED, APPROACHING | FREE | Ship is no longer in the registry (left by any other path) | Lane freed. Reason `lost`. |
| REQUESTED, APPROACHING | REQUESTED / FREE | The berth's module stops working (S4 hook, §10) | Choose a new berth (§4.1). None: FREE, `berth_lost`. |
| DOCKED | DOCKED (waiting) | `undock_requested` names it | Marked `undock`. Owner gets `docked` with `waiting: true` while it waits. |
| DOCKED | UNDOCKING | Marked `undock`, its berth lane is free, the exit is clear, and its undock predecessor has spawned (§9) | Ship rebuilt at the exit (§9). Lane holder = ship. Goal `leave`. Controlled ship: `docked_at` cleared. Owner gets `undocking`. |
| DOCKED | — (deleted) | `peer_ships_removed(peer)` for its owner | Record deleted. |
| UNDOCKING | FREE | Distance from exit ≥ `undock_clear_m`, or `undock_timeout_sec`, or destroyed, or lost | Lane freed. Goal cleared. `navigation_order_completed`. Owner gets `free`, `undocked`. |

A ship has at most one entry. A request for a ship that already has an entry at **another**
station cancels the old entry first.

---

## 6. Server logic

### 6.1 Where it runs

`DockingService` (`gameplay/world/DockingService.gd`, `extends Node`, new). One per server
instance. `LocationInstance.install_services` adds it when `damage` is true (the same condition
as `DamageResolver`: never on a client replica). A single-scene test scene gets it as a default
instance service on first use, like the others.

It owns a child `ShipFactory` (as `LocationManager` does) for undock rebuilds. It talks to other
systems only through its instance bus, plus three direct server touches that already have
precedent in `LocationManager`: `Session.record_of_ship`, `Session.to_peer(... client_emit ...)`,
and writing `PlayerRecord.docked_at`.

### 6.2 State

```gdscript
var _entries: Dictionary = {}   # net_id → entry (states REQUESTED, APPROACHING, UNDOCKING)
var _stored: Dictionary = {}    # station key → Array[Dictionary] stored records (state DOCKED)
var _lanes: Dictionary = {}     # "<station key>/<berth index>" → holder net_id (absent = free)
var _seq: int = 0               # next request order number
```

Entry keys: `id`, `peer`, `station_key`, `berth`, `leader_id`, `index` (place in procession),
`anchor` (anchor berth index), `seq`, `state`, `since_ms` (time of the last state
change), `goal` (last goal pushed, to push only on change).

### 6.3 Ticks

`_physics_process` runs only when `_entries` is not empty or a stored record is marked `undock`.
One pass, wrapped in `Docking.update`:

1. Drop entries whose ship is gone (§5, `lost`). Check timeouts.
2. `APPROACHING`: the hold test (§7.3), every physics frame. It is cheap: at most one ship per
   landing berth.
3. Grants (§7.2), for every free lane that has a candidate.
4. Undock spawns (§9) for marked records whose lane is free.
5. `UNDOCKING`: the clear test.
6. Push changed goals and owner messages.

### 6.4 Performance metrics (add to `core_spec.md §7`)

| Metric | Name |
|---|---|
| Docking server pass, per physics frame, per instance (hold tests, grants, undock spawns, clear tests) | `Docking.update` |
| One dock or undock transfer (capture + free, or rebuild) | `Docking.transfer` |
| Dock / undock request handling (berth choice for a procession) | `Docking.request` |
| Stored ships, all instances (count) | `Docking.stored_count` |

---

## 7. Server rules

### 7.1 Request

`DockingService._on_dock_requested(peer_id: int, ship_ids: Array, station_key: String)`
(bus signal `dock_requested`, emitted by `RequestRouter` after the ownership
check; `ship_ids` are in procession order, §8.1). Wrapped in `Docking.request`.

1. `Station.find_by_key(get_parent(), station_key)`. None: refuse all `unknown_station`.
2. The first ship in `ship_ids` that is in the registry is the leader. None: return.
3. Leader distance to `nav_center()` minus `nav_radius` > `dock_request_range_m`: refuse all
   `too_far`.
4. For each ship in order:
   - Not in the registry: skip.
   - Already has an entry at this station: go on (nothing changes).
   - Has an entry at another station: cancel it (`cancelled`), then go on.
   - `size_class` unknown: refuse `unknown_size_class`.
   - Berth choice (§4.1). Refused: that ship only. The others go on. The first accepted ship is
     the anchor.
5. Each accepted ship: entry in `REQUESTED`, same `seq` for the whole request, `index` = its place.
   Every ship is flown by the AI pilot (the player's ship too: docking is always autopilot).
6. Any ship may dock at any station, whatever its faction (owner decision Q1; reputation is not
   built).

Refusal reasons: `unknown_station`, `too_far`, `unknown_size_class`,
`no_landing_dock`, `no_berth`. Combat does not block docking (owner decision Q2). The router adds `no_ship`, `docked` (§8.1).

### 7.2 Lane grant (single-ship-lane rule)

A lane has at most one holder, except for the follow rule below (user 2026-12-09: the newest holder is the lane holder; the ship ahead is still `APPROACHING` and docks at its hold point). A ship in `REQUESTED` with berth B gets lane B when **all** hold:

1. Lane B has no holder, or its holder is `APPROACHING` and within `lane_release_distance_m` of the
   hold point (user 2026-12-09: a follower starts down the lane while the ship ahead is still in it,
   so the delay between two starts is short). The follower gets the goal key `ahead` (the net id of
   the ship in front, §11.1) and keeps a gap behind it.
2. Its procession predecessor (the previous ship of the same procession that still has an entry)
   is `APPROACHING`, `UNDOCKING` or gone (docked, cancelled, destroyed). Order is kept (the order of entering the lanes; a faster ship on another berth may dock before a slower one in front of it: D2 as built). A ship
   with another berth may enter its own lane while the ship in front is still in its lane.
   Two ships never share a lane.
3. It is within `lane_call_distance_m` of B's mouth. (A far ship would hold the lane for nothing.)
4. Among all ships that meet 1–3 for lane B, it has the lowest (`seq`, `index`). This is
   first come, first served across players and processions.

Two ships that ask for the same lane: both get it in turn, by rule 4.

5. The lane direction is `IN` (§7.5), and the ship is in the current batch or no ship waits to
   leave.

### 7.3 Hold test (dock)

Per physics frame for each `APPROACHING` ship:
`ship.global_position.distance_to(hold) <= dock_tolerance_m` **and**
`ship.linear_velocity.length() <= dock_tolerance_speed`.

When it passes (`Docking.transfer`):

1. `rec := ShipTransfer.capture(ship, ship)` plus the §3.5 keys. Append to `_stored[key]`.
2. Lane freed (the next grant can happen in the same pass).
3. Owner message `docked` (§8.3). If the ship is its owner's controlled ship: `docked_at = key`.
4. `ship.queue_free()`. `Session` sends `client_set_controlled(0)` to the owner on its own
   (`PlayerRecord.set_controlled` tree-exit hook). Remote peers get `client_despawn` (snapshot
   server tree-exit hook). Nothing new is needed for either.

There is no snap and no write: the ship flew there.

### 7.4 Who ticks what

| Work | Who | When |
|---|---|---|
| Hold test, grants, undock spawns, clear tests, timeouts | `DockingService` | Physics frame, only while it has work |
| Flight of AI-flown ships | `AIPilot` (dock goal, §11) | Physics frame |
| Command apply for the player ship | `Session` (§11.3 rule) | Physics frame |
| HUD | `DockPanel` (client) | `_process` |

### 7.5 Lane direction (user 2026-12-13)

A lane carries ships one way at a time. Arriving and leaving ships never meet in a lane.

- Each lane has a direction: `IN` (arriving ships), `OUT` (leaving ships), or none (empty and
  nobody waits). Store: `_lane_dir[lane_key] = {"dir": &"in" | &"out", "cap": int}`.
- **Waiting in:** a `REQUESTED` entry for this lane within `lane_call_distance_m` of the mouth.
  **Waiting out:** a stored record of this berth marked `undock` that has not spawned.
- The direction changes only while the lane is empty (no holder). Then:
  - both sides wait: the other direction than the last one;
  - one side waits: that side;
  - nobody waits: the lane has no direction.
- **Batch:** at the change, `cap` = the newest order number of that side (`_seq` for `IN`, the
  mark counter for `OUT`). A ship with a newer number joins the batch only while the other
  side has nobody waiting. So one side cannot hold the lane forever.
- `IN`: grants follow §7.2 (followers enter while the ship ahead is near the hold point).
- `OUT`: the next marked ship spawns at the hold point when the last spawned ship is at least
  `undock_spacing_m` from the hold point and nothing is within `undock_exit_clearance_m` of it
  (§9.2). A whole fleet leaves one after another.
- `release_all` (core destroyed) ignores the direction; the hold clearance still applies.

---

## 8. Requests, signals and network

### 8.1 Requests (client → server)

| Signal | Bus, scope | Arguments | Emitter | Router action |
|---|---|---|---|---|
| `request_dock` (new) | `GameEventBus`, G→I | `station_key: String` | `DockPanel` (dock key) | Ship = `rec.controlled_ship()`. None: owner gets `free` with `docked` if `rec.docked_at != ""`, else `no_ship`. Ids = the ship, then escort-queue members in the same registry that are not away on orders, in queue order. `_dock(rec, ids, key)`. |
| `request_tactical_dock` (reserved; argument changed) | `GameEventBus`, G→I | `ship_ids: Array, station_key: String` (was `station_id: int`: station `net_id`s differ between server and client, §13.5 of the stations spec) | `TacticalInputHandler` (right click on a station) | Ownership check of every id (existing `ORDERS` path), then `_dock(rec, ids, key)` instead of `emit_server`. |
| `request_undock` (new) | `GameEventBus`, G→I | `ship_ids: Array` (empty = the sender's controlled ship, `rec.controlled_id`) | `DockPanel` (dock key, UNDOCK button) | Ownership check of every id (`rec.owns`: ids stay owned while stored). Then `undock_requested(peer, ids)` on **every** server bus; each service handles only the ids it stores. |
| `request_tactical_stop` (existing) | `GameEventBus`, G→I | `ship_ids: Array` | `DockPanel` (dock key while `requested` / `approaching`: cancel), Tactical stop key | Existing path. `DockingService` listens on its bus. |

`RequestRouter._dock(rec: PlayerRecord, ids: Array, key: String)` (new):
order the ids as `GroupMove.order` does (controlled ship first, then escort-queue order, then the
rest), call `rec.note_order(&"request_tactical_dock", ids)` (marks queue members away), then emit
`dock_requested(rec.peer_id, mine, key)` on each bus that holds some of the ids, with
only those ids.

`request_warp` while `rec.docked_at != ""`: the router answers `warp_request_rejected("docked")`
and does not emit `warp_requested`.

### 8.2 Instance signals (server)

| Signal | Scope | Arguments | Emitter → listener |
|---|---|---|---|
| `dock_requested` (reserved; arguments changed) | I | `peer_id: int, ship_ids: Array, station_key: String` | `RequestRouter` → `DockingService` |
| `undock_requested` (reserved; arguments changed) | I | `peer_id: int, ship_ids: Array` | `RequestRouter` → `DockingService` |
| `request_dock_goal` (new) | I | `ship_id: int, goal: Dictionary` (§11.1; `{}` = none) | `DockingService` → `AIPilot` |
| `peer_ships_removed` (new) | I | `peer_id: int` | `Session` (end of the disconnect grace) → `DockingService` |
| `request_tactical_stop`, `request_tactical_move`, `request_tactical_attack` (existing) | I | | `RequestRouter`, `LocationManager`, `Session` (N-20) → `DockingService` (cancel) and `AIPilot` (clear goal) |
| `ship_destroyed` (existing) | I+M | | → `DockingService` |
| `navigation_order_completed` (existing) | I | `ship_id: int` | `DockingService` (entry ends with the ship in the world) → `PlayerRecord` (clears away) |

`dock_complete(ship, station)` (reserved, `[I+M owner]`) is **removed**. Reason: its first
argument is the ship node, which is freed at the dock; `InstanceRelay.receive` drops an event
whose first node no longer resolves. `dock_state_changed` (§8.3) replaces it.

### 8.3 Owner events (server → owning client)

| Signal | Bus, scope | Arguments |
|---|---|---|
| `dock_state_changed` (new) | `GameEventBus`, G owner | `ship_id: int, state: StringName, info: Dictionary` |

Sent with `Session.to_peer(owner, Session.client_emit, [&"dock_state_changed", [id, state, info]],
true, size)`, the same path as `escort_queue_changed`. Reliable. Sent on every state change of
every ship the peer owns, and on a column change of a waiting ship (`ahead` changed).

`state` and `info`:

| `state` | `info` keys |
|---|---|
| `&"requested"` | `controlled: bool`, `station_key`, `station_name`, `berth: int`, `class_max`, `mouth`, `entry`, `hold`, `exit: Vector3`, `bands: Array`, `wait_point: Vector3`, `ahead: int` (ships before it for its lane) |
| `&"approaching"` | same keys as `requested` (`ahead` = 0) |
| `&"docked"` | `controlled`, `station_key`, `station_name`, `role`, `services: Array[StringName]`, `fleet_docked: int` (own ships stored here), `waiting: bool` (undock asked, lane or exit busy) |
| `&"undocking"` | `controlled`, `station_key`, `exit: Vector3` |
| `&"free"` | `controlled`, `reason: String` (`undocked`, `cancelled`, `timeout`, `destroyed`, `lost`, `berth_lost`, or a refusal reason of §7.1 / §8.1) |

`controlled` is true when the ship is the peer's controlled ship. It is needed because the client
loses its controlled id while the ship is stored (`client_set_controlled(0)`).
`station_name` = `StationDefinition.display_name`, else the role id in capitals.
`services` = `Station.services(StationConfig.service_functions)`: the union of the functions of
the working modules, kept only when listed in `service_functions`, sorted.

### 8.4 What each peer sees

| Peer | Sees |
|---|---|
| Owner | `dock_state_changed` for each own ship; snapshots of the instance as before (a docked player's `rec.bus` stays set, §9.3) |
| Other peers in the instance | The ship flying the lane (snapshots), then its despawn (existing tree-exit hook), later its spawn at the exit (existing `ship_spawned` hook). No new message. |
| Peers elsewhere | Nothing |

Stations are not in snapshots. Lane use is not sent to other players in this iteration.

---

## 9. Undock procedure

### 9.1 Order

`_on_undock_requested(peer_id: int, ship_ids: Array)`: for each id stored here, mark it `undock`.
For each marked record that is a procession leader (`leader_id == net_id`), also mark the records
at the same station with that `leader_id`. Undock order = (`seq`, dock order). A ship spawns only
after the ship before it in this order has spawned (procession). Decision: the escorts that
docked with a leader leave with it.

### 9.2 Spawn (the only body write, spawn state)

When a marked record's berth lane is `OUT` with room for it (§7.5) and
`registry.query_radius(&"ship", hold, undock_exit_clearance_m)` is empty (`Docking.transfer`).
The ship is built inside the bay at the hold point and flies out down the lane with thrust (user
2026-12-13: it was built at the exit, at the lane end, and seemed to appear from nothing):

```gdscript
var b: Dictionary = station.landing_berths()[rec["berth"]]
var yaw := atan2(-b.out.x, -b.out.z)                      # nose out along the lane
var speed := minf(cfg.undock_exit_speed, _factory.top_speed(rec["class_id"], rec["variant_id"]))
var ship := ShipTransfer.rebuild(_factory, rec, get_parent(), b.hold, yaw, b.out * speed)
```

- Same `net_id`. `Session._on_ship_spawned` gives it back to the owner, sets it controlled when
  `is_player` and sends `client_set_controlled`. The camera and HUD follow through
  `player_ship_changed`, as after a warp.
- Lane holder = the ship. State `UNDOCKING`.
- The `leave` goal (§11.1) is pushed in `ship.ready` (the ship enters the tree deferred; the
  `AIPilot` connects to the bus in its own `_ready`).
- Spacing: the next ship in the same `OUT` lane waits for `undock_spacing_m` (§7.5) and a clear
  hold point. Escorts with other berths spawn in their own bays, in order. The lane holder is
  the newest ship that spawned; the entry still ends at `undock_clear_m` from the exit.

### 9.3 Docked player view

- `rec.bus` stays the instance bus. The instance stays `ACTIVE` (occupancy rule), and snapshots
  keep coming. The player sees the station area live.
- `PlayerState.active_ship` becomes null (existing path). `GameCamera` gets
  `player_ship_changed(null)` and calls `release()`: the camera stays where it was, above the
  berth. Decision: no camera change; the bays are open from above (`system-stations.md §6.1`).
- `PlayerState.docked_at: String` (new, client) is set from `dock_state_changed` with
  `controlled = true` and state `docked`; cleared on `undocking` or `free`.
- Modes: no new mode. Tab and the maps still work. Tactical can command ships that are not
  stored. A warp is refused (`docked`).

### 9.4 Exit blocked

- Hold point occupied (a ship within `undock_exit_clearance_m`), lane `IN`, or the ship before
  it still within `undock_spacing_m`: the record waits. The
  owner gets `docked` with `waiting: true`. The check runs every pass.
- A ship parked at an exit blocks it. In this iteration nothing moves it. A lane holder times out
  (§5); a parked ship outside any entry does not. See risk R5.

---

## 10. Edge cases

| Case | Behaviour |
|---|---|
| Ship destroyed while approaching | `ship_destroyed` → entry FREE (`destroyed`), lane freed. The procession goes on. A destroyed leader stays the anchor of its column. |
| Peer leaves while docked | Its records stay during `disconnect_grace_sec` (the peer's `rec.bus` keeps the instance active). At the end of the grace `Session` emits `peer_ships_removed(peer)` on every bus; the service deletes that peer's records and entries. |
| Peer leaves while approaching | Existing rule: neutral command. An autopilot ship flies on and docks. A manual ship drifts and times out. |
| Instance sleeping with stored ships | The service stops with the instance (process off). Records stay in memory. |
| Instance freed with stored ships | Not allowed while it stores ships of a connected peer (owner decision Q4): `LocationManager` keeps it asleep. Ships of peers that left are deleted at the end of their grace (`peer_ships_removed`), so an instance with only such ships can be freed as before. |
| Warp request while docked | Router refuses `docked`. |
| Warp request while requested / approaching | `LocationManager._on_warp_requested` already emits `request_tactical_stop` for the lead and its away escorts → their entries end (`cancelled`). |
| Warp request while undocking | Allowed. The stop clears the `leave` goal. The entry ends when the ship leaves the registry (`lost`, no message for an undocking ship). |
| Station with no landing berth | `no_landing_dock` (also when none is reachable or working). |
| Ship too large for every berth | `no_berth` for that ship. Its procession goes on. The refused escort gets `navigation_order_completed` and returns to formation if its leader is in the world. |
| Berth module damaged later (S4, not built) | Hook: `Station.module_working(index) -> bool` returns `true` until S4. S4 emits `station_module_state_changed` [I+M]; the service then re-chooses berths for entries on that module (§5, `berth_lost`). Stored ships at a damaged berth can still undock at its exit. Core destroyed (`system-stations.md §8.2` step 1, "berths release their ships"): hook `DockingService.release_all(station_key)` marks every record `undock` and drops the procession and lane rules (exit clearance still applies). |
| Two ships request the same lane | First come, first served (§7.2 rule 4). The other waits in the column. |
| Leader docked, an escort still far away | The escort flies to its wait point and docks when it is its turn. No distance limit inside the instance. Escorts in another instance are not in the request. |
| Player gives thrust or strafe input while docking | N-20 takeover: the dock is cancelled (owner decision Q3). The player asks again with the dock key. |
| Ship lost by the boundary | `ship_destroyed` (existing), as above. |
| Tactical dock order for ships in several instances | The router emits one `dock_requested` per bus with that bus's ids; each is its own procession. |

---

## 11. AI and fleet flow

### 11.1 AIPilot dock goal (DOCK_APPROACH)

New in `AIPilot.gd`:

```gdscript
var _dock: Dictionary = {}                 # current goal from request_dock_goal ({} = none)
func has_dock_goal() -> bool               # not _dock.is_empty()
func _on_dock_goal(ship_id: int, goal: Dictionary) -> void
func _dock_fly(delta: float) -> void
```

`has_tactical_order()` returns `_order or has_dock_goal()`. So `AIController.has_tactical_order()`,
the Session command rule and N-20 see a dock goal as an order.

Priority (`system-ai_pilot.md §5`): EMERGENCY_BRAKE > dock goal > tactical order > HOLD_FORMATION
> behavior. A new dock goal calls `_end_order()` and clears `_formation`.
`request_tactical_move` / `_attack` / `_stop` clear `_dock`. `_on_formation_destination` ignores
pushes while `_dock` is set.

Goal forms (all points on Y = 0):

| `mode` | Keys | Flight |
|---|---|---|
| `wait` | `point`, `facing`, `centre`, `radius`, `clear` | Ring route (§4.5) to `point`, arrive and hold, nose `facing`. `clear` = `nav_radius`. It never calls `_complete()`. |
| `lane` | `mouth`, `hold`, `facing`, `bands`, `ahead`, `centre`, `radius`, `clear` | Phase 1: ring route (§4.5) to `mouth`, ending (user 2026-12-09) when the ship is within `arrival_distance` and slower than `sqrt(2 × a × dock_mouth_slack_m)` (`a` = braking acceleration), so the ship need not stop there and then restart, arriving there with the normal arrival braking (D2 as built: a pass at band speed missed the mouth by 170 m at cruise speed, because the ship cannot turn onto the axis; the stop leaves no sideways error). Phase 2 (as built): `_fly` to an aim point on the axis `AIProfile.dock_lane_lead` metres ahead (the hold point inside that distance), `free_strafe`, speed cap = `limit_at(bands, d)` and early braking for the next slower band. The arrival braking of `_fly` (braking curve, critically damped approach) does the stop; the band cap limits the speed. `free_strafe = true` keeps the ship on the axis. With `ahead` set (a ship still in the lane in front, on the axis), the speed cap is also `sqrt(2 × a × (gap − dock_follow_gap_m))`, `gap` = the distance along the axis to that ship, so a follower stops `dock_follow_gap_m` behind a ship that waits at the hold point and never rams it. |
| `leave` | `point` (= exit + out × (`undock_clear_m` + `dock_tolerance_m`): the ship brakes to the point, so it must pass the clear distance), `facing` (= out) | `_fly(point, ZERO, autopilot_thrust_fraction, facing, null, -1.0)`. |

`DockingService` decides every end (dock, clear, cancel). The pilot only flies.

`AIController`: while `_pilot.has_dock_goal()`, `_pick_target()` returns null and a `PURSUE` /
`ENGAGE` state goes back to `IDLE`. Decision: a fight must not hold a lane. An explicit
`request_tactical_attack` still works: it cancels the dock first.

### 11.2 Escort procession

- The dock key (`request_dock`) takes the controlled ship and its escort-queue members in the
  same instance that are not away on other orders. A Tactical dock order takes the named ships.
- `EscortQueue._AWAY_ORDERS` gets `request_tactical_dock`. Dock orders now have a receiver, so
  the B-5 reason is gone. Away members get no formation pushes. `navigation_order_completed`
  from `DockingService` clears the flag (§5).
- `FormationController` needs no change: it stops when the controlled ship is gone (docked), and
  skips away members.
- Column movement: §4.4. Lane order: §7.2.

### 11.3 Player ship autopilot and the command path

Docking is always flown by the autopilot (owner decision Q3): the ship flies to the lane mouth
(the "runway"), then drives itself in slowly within the speed bands. Undock `leave` is flown the
same way. `Session._physics_process`, after the warp-heading branch (new rule, extends
`system-command_input.md §3` step 6):

```gdscript
if cmd.pilot and _has_dock_goal(ship) and cmd.thrust == 0.0 and cmd.strafe == 0.0:
    continue   # autopilot dock flies the ship; aim and fire are not copied
```

With thrust or strafe input the command is copied and `_cancel_own_order` emits
`request_tactical_stop` (N-20): the dock is cancelled (thrust interrupts docking). Reason: today every Pilot command has
`pilot = true`, so without this rule N-20 would cancel an autopilot dock in the first frame.

A Tactical dock order on the player ship is the same as autopilot (Tactical commands have
`pilot = false`; the existing `_has_order` skip applies).

### 11.4 Tactical

`TacticalInputHandler._on_right_click`: when the ray hits a `Station`, dispatch
`request_tactical_dock(selection, (node as Station).station_key)`. Checked before the empty-space
move. `FleetCommand.right_click_dispatch` already wraps it.

---

## 12. Player flow

### 12.1 Keys (`project.godot` InputMap, new actions)

| Action | Key | In state | Effect |
|---|---|---|---|
| `dock` | G | free (own ship, Pilot mode, no cinematic, system map closed) | `request_dock(nearest_key)`: the autopilot docks the ship |
| `dock` | G | free, no station in the request range, near a known common jump gate (its prompt is up) | `request_gate_jump("")`: the auto fly-through of the gate ring (`system-locations/system-sites_gate.md` §6, §7; Step 7) |
| `dock` | G | requested / approaching | `request_tactical_stop([own id])`: cancel |
| `dock` | G | docked | `request_undock([])` |
| `station_overview` | F | docked, no module window open | Camera to the station overview (§12.3) |
| `ui_cancel` | Esc | docked, module window open | Close the module window (§12.3) |
| thrust / strafe keys | W A S D … | requested / approaching / undocking | N-20 takeover: the procedure is interrupted (§11.3) |

There is no manual docking mode in this iteration. The key map is fixed in `project.godot`; a
settings menu with key remapping is a later task (todo).

Target: the nearest `Station` in the shown instance's registry (`EntityRegistry.of(self).query(&"station")`,
distance to `nav_center()` minus `nav_radius`) within `dock_request_range_m`. None: the panel shows
`NO STATION IN RANGE` and sends nothing. Client stations have the same keys as the server's.

### 12.2 HUD on approach (`ui/pilot/DockPanel.gd`, new, child of `PilotHUD`)

A full-rect `Control` (mouse ignored) that draws the lane, plus a small text panel under the warp
panel (top left). It listens to `dock_state_changed` (own ships, `controlled = true` for the main
lines) and `player_ship_changed`. It reads the local ship's position and
`get_display_velocity()` each frame (client view only, as the HUD polls today, N-10).

| State | Text panel | Drawn in the world (projected with the camera, as `ShipPips` does) |
|---|---|---|
| requested | `DOCKING  <STATION> · BERTH <n> · <CLASS_MAX>`, `TO RUNWAY` or `WAITING · <ahead> AHEAD`, `AUTOPILOT · THRUST TO CANCEL` | Lane line mouth → hold, wait point marker |
| approaching | `DOCKING  APPROACH`, `DIST <m>` to hold, `SPEED <m/s>`, `LIMIT <m/s>` (current band; `—` beyond the bands), `AUTOPILOT · THRUST TO CANCEL` | Lane line, a ring of `dock_tolerance_m` at the hold point |
| docked | (services screen, §12.3) | nothing |
| undocking | `UNDOCKING` | Lane line out to the clear point |
| free (reason) | `DOCK <REASON>` for `UITokens.WARP_MSG_SEC`, then hidden (refusals, cancel, timeout) | nothing |

Colours and texts: `UITokens` (`DOCK_LANE`, `DOCK_RING`, `DOCK_OVER_LIMIT`, `DOCK_REASON_TEXT`).
`WARP_REASON_TEXT` gets `docked`.

### 12.3 Station view (docked)

User decisions 2026-12-12 (idea `docs/ideas/station-map.md`): when the controlled ship docks, the player
sees the real station from straight above, in the game world, not a window. Modules with a function are
outlined and can be clicked like stores. A click opens a full-screen module window. All client UI; the
server does not change.

**Camera (`system-camera.md` §Station View).** On `docked` the camera turns smoothly to straight down
over the point it was looking at (it does not centre on the station). The player pans (`WASD`, edge
scroll: the Tactical controls) and zooms (wheel) freely inside limits set in the camera config. `F` or
the OVERVIEW button moves the camera smoothly to the station centre, zoomed out so the whole station
fits the free screen area. On undock the camera turns back and follows the ship.

**Clickable modules.** A module is clickable when one of its functions is in
`StationConfig.service_functions` or when it has production lines. Other modules (structure, power, ...)
have no outline and no click. Every clickable module has a faint outline; the module under the mouse
(or under a hovered directory row) has a bright outline and its name next to the cursor. The outline
is an overlay material on the module meshes (`material_overlay`, client only); colours come from
`UITokens`. Picking: the cursor point on the play plane (y = 0) is turned into a station cell; the
module whose placed cells hold that cell is hit.

**Overview mode (`ui/station/StationScreen.gd`).** HUD-style panels, not a window: the world shows
around them. The flight HUD (`PilotHUD`, `DockPanel` text), the escort queue panel and the session
panel (F2) are hidden while docked, so nothing covers the station (live test 2026-12-12).
- Left column, top: mode tag `DOCKED`, station name, role and key.
- Left column, middle: DIRECTORY. `OVERVIEW  F` button first, then one row per clickable module in
  module order: module name and its service functions (`UITokens.STATION_SERVICE_NAMES`). Hover outlines
  the module; click opens its window. Two modules with the same name get ` 2`, ` 3`.
- Left column, bottom: `CREDITS <n>`, `HOLD <used> / <capacity> VU` and the added mass (dashes until the
  first `wallet_changed` / `cargo_changed`), `FLEET DOCKED: <n>` when `fleet_docked > 0`, and the
  `UNDOCK` button with the hint `G  UNDOCK`. `waiting: true`: the button is disabled and the text is
  `UNDOCK: WAITING FOR LANE`.
- The panels take the mouse; the rest of the screen goes to the world view.

**Module window.** A click on a module or its row opens a full-screen window (opaque, `SURFACE_OPAQUE`)
over the world view:
- Header: module name, station name; `CREDITS` and `HOLD` on the right (the global parts).
- Tab bar: `INFO` first, then one tab per service function of this module, except `landing`.
- `INFO`: role, condition (`WORKING`, or `NOT WORKING` when `Station.module_working` is false), functions,
  production lines of this module (`<inputs> → <outputs>` per cycle), and `PERSONNEL: NONE YET`
  (people per module come later: contracts, crew).
- Service tabs are station-wide: `MARKET` is the `MarketTab` and `REPAIR` the `RepairTab`
  (system-economy.md §10), the same content from any module with that function. Other services show
  `<NAME>` and `NOT AVAILABLE YET`.
- Footer: `BACK  ESC` and `UNDOCK`. `Esc` or BACK closes the window; the camera stays where it was.
  While a window is open the camera takes no pan or zoom input.
- In overview mode `Esc` does nothing; undock is only `G` or the button.

**Layers and modes.** The station view UI is on its own `CanvasLayer` (`UITokens.STATION_CANVAS_LAYER`,
6: above the HUD and TacticalUI, below the map window). While docked, `toggle_mode` (Tab) does not
enter Tactical (`PlayerState` refuses it, as in a cinematic); a dock that completes in Tactical returns
to Pilot. The map window (M) still opens on top and returns to the station view.

**Server.** When the controlled ship docks, the server sends `wallet_changed` and `cargo_changed` right
after `docked`, so the credits and hold show at a station with no `market` too.

**Signals (client, `GameEventBus`):** `station_overview_requested(view_rect: Rect2)` (UI → camera: fit the
station into this screen rect) and `station_window_toggled(open: bool)` (UI → camera: input off while a
module window is open).

### 12.4 Undock

G or the button → `request_undock([])`. The ship appears at the exit, nose out, at the exit speed.
In Pilot mode the player has control at once; any thrust or strafe input ends the `leave` goal
(§11.3). The escorts follow out one by one and rejoin formation.

---

### 12.5 Dock prompt, toasts, edge arrow (D5, user 2026-12-08; built 2026-12-08)

Toast component and tones: `system-ui_design.md` (Toasts). All client UI.

- **Prompt (held toast, `info`):** `G  DOCK · <STATION>` while the controlled ship is free, in Pilot
  mode, and within `dock_prompt_range_m` of a station edge (nearest station). G still works to
  `dock_request_range_m`. The key name comes from the InputMap action `dock`. No target is needed.
- **Toasts:** berth assigned (`info`, `BERTH <n>`, plus `· FAR SIDE` when the berth mouth and the ship
  are on opposite sides of the station centre: dot product < 0), docked and undocked (`success`),
  refusals, cancel and timeout (`warning`). These replace the `free (reason)` lines of §12.2.
- **Edge arrow:** in requested / approaching, an arrow at the screen edge points to the hold point
  when it is off screen.
- The player cannot select a berth. §4.1 does not change.

### 12.6 Dock lights (D6, user 2026-12-08; not built)

World-space lights that mark a berth lane. Each faction has its own effect.

- **Style data:** `DockLightStyle` resource in `FactionData.dock_lights`. The faction of a berth is the
  module's faction, else the station's. No style: the `independent` style is used.
- **Independent (neutral) style:** two rows of white blinking lights, one on each side of the lane.
  The blink runs in sequence toward the berth, so it shows the approach direction.
- **Fields:** `color`, `row_gap_m` (40), `spacing_m` (25), `min_length_m` (150), `light_size_m`,
  `blink_period_sec`, `chase_delay_sec` (0 = all blink together). Other factions add fields or
  effects when they are designed.
- **Track:** from the berth `entry` outward along `out` to the `mouth`, at least `min_length_m`.
- **Which berths:** free: every reachable landing berth that fits the controlled ship, when it is
  within `dock_prompt_range_m`. Requested / approaching / undocking: the assigned berth only, at any
  distance. Docked: none.
- **Build:** a client-only node (`gameplay/world/DockGuide.gd`) reads `Station.landing_berths()` and
  draws one MultiMesh per berth; the blink is in the shader (no per-frame CPU). It writes nothing to
  the station. A headless server does not create it.

---

## 13. Interaction with existing systems and the physics-only rule

### 13.1 Every body write

| Write | Where | Kind |
|---|---|---|
| Undock: position = berth exit, yaw = lane out, velocity = out × exit speed | `ShipFactory.spawn_ship` called by `ShipTransfer.rebuild` called by `DockingService` | Spawn state of a new body (allowed exception). The physics spec row must name the undock exit speed next to the warp arrival speed. |
| Dock | `ship.queue_free()` | Not a motion write |
| Approach, wait, leave | `AIPilot` writes `input_*` only; `Session` copies commands only | Thrust |
| Station | Unchanged | — |

`DockingService.gd` and `ShipTransfer.gd` contain no position / rotation / velocity writes:
`PhysicsOnlyCheck` needs no new allow-list count. `PhysicsMotionCheck` keys ships by instance
id, so a rebuilt ship is a new first sample (skipped), as after a warp.

### 13.2 Existing systems

| System | Change | Why it does not break |
|---|---|---|
| `LocationManager` | `_capture`, `_restore_heat` and the per-record spawn of `_arrive` move to `ShipTransfer` (pure move) | Same code; `LocationWarpTest` guards it |
| Warp | Router refuses a warp while docked; a warp request cancels docking through its existing stop | — |
| Escort queue | Dock marks away | Cleared by `navigation_order_completed` from the service |
| Formation | None | Stops when the leader is stored; skips away members |
| Tactical orders | Move / attack / stop cancel a dock | Same signals |
| Snapshots | None | Docked ships are not in the registry; despawn / spawn hooks exist |
| `InstanceRelay` | `dock_complete` removed from `MIRRORED` and `OWNER_ONLY` | It was never emitted |
| N-20 | Narrowed only for dock goals with no thrust / strafe input | Move and attack orders keep the old rule |
| Session peer grace | Emits `peer_ships_removed` | New signal, one listener |

---

## 14. Performance

- Work exists only while ships dock or undock. An idle `DockingService` does no physics work
  (`set_physics_process(false)` when it has nothing).
- Hold tests: one distance and one speed per lane holder per frame (at most one per landing
  berth).
- Grants: a scan of the entries per free lane per frame. Entries are few (one per docking ship).
- Stored ships cost no physics: they are dictionaries, not bodies.
- Network: one reliable `dock_state_changed` per state change (~200 bytes with lane points).
- `landing_berths()` is computed once per station, on the first request.

---

## 15. Tests

| Test | Kind | Proves |
|---|---|---|
| `test/DockingCheck.tscn` (D1) | Headless | Berth choice: smallest fit, then nearest; construction berths never chosen; unreachable berths skipped. Refusals: `unknown_station`, `too_far`, `no_landing_dock`, `no_berth` (oversize ship), `unknown_size_class`. A ship spawned at the hold point at rest docks in the next frame: gone from the registry, record stored with the same `net_id`, hull / shield / power / heat kept, lane free in the same pass. Single-lane rule: two ships asking for one berth are granted one after the other (lower `seq` first). Undock: rebuilt at the exit, same `net_id`, yaw along `out`, speed ≤ `undock_exit_speed`, state `UNDOCKING` then `FREE` after `undock_clear_m` (test teleport allowed as setup). Exit blocked: no spawn while a ship sits at the exit. `peer_ships_removed` deletes records. `ship_destroyed` frees the lane. Timeout. Uses a test station built in memory (core hub + dock arm + landing pad + capital dock) and station A. |
| `test/DockingFlightCheck.tscn` (D2) | Headless | Real flight, no teleports: a leader and three escorts (two fighters, one corvette) dock by autopilot at the mixed test station. Never two holders on one lane (sampled each frame). Procession order kept. Corvette uses the landing pad, fighters the dock arm. All four stored within a time limit. Undock procession: all four out, in order, `FREE` within a limit, away flags cleared. Run it also under `PhysicsMotionCheck` (`-- --target res://test/DockingFlightCheck.tscn`). |
| `test/DockingUICheck.tscn` (D3) | Headless | `DockPanel` shows the right lines for fed `dock_state_changed` events (requested / approaching with limit / docked services / refusal text); the dock key emits the right request per state; thrust input while docking emits the stop. |
| `test/StationGenerationCheck.tscn` (extend, D1) | Headless | Every generated station whose role requires `landing` has at least one reachable landing berth (report the count per role). |
| `test/HostedSessionTest.tscn` (extend, D4) | Two processes | A client bot (`--bot --dock`) docks by autopilot at the `sol_start/planet_2` hub, gets `docked` with services, undocks; the host sees its ship despawn and spawn with the same `net_id`. |
| Regression | — | `LocationWarpTest` (transfer helper move), `FlightCheck`, `GroupMoveCheck`, `StanceCheck` (old failure noted in the brief), `WarpInterruptCheck`, `PhysicsOnlyCheck` (old failures noted), `StationEntityCheck`, `StationLayoutCheck`, `LocationSeedCheck`, `NetLagTest` (N-20 still cancels move orders). |

---

## 16. Phase plan

### D1 — Server core (no flight, no UI) — BUILT 2026-12-02

Files:
- `core/resources/ShipDefinition.gd` (`size_class`), `content/ships/*/ship.tres`.
- `core/resources/StationConfig.gd` + `data/station_config.tres` (group Docking).
- `core/resources/BerthDefinition.gd`: `static func limit_at(bands: Array, d: float) -> float`.
- `core/services/ContentRegistry.gd`: size-class warning.
- `gameplay/world/Station.gd`: `landing_berths() -> Array[Dictionary]`,
  `module_working(index: int) -> bool`, `services(shown: Array[StringName]) -> Array[StringName]`.
- `gameplay/world/ShipTransfer.gd` (new, `RefCounted`, static):
  `capture(ship: Ship, lead: Ship) -> Dictionary`,
  `rebuild(factory: ShipFactory, r: Dictionary, parent: Node, pos: Vector3, yaw: float, velocity: Vector3) -> Ship`.
  `LocationManager._capture` / `_arrive` / `_restore_heat` use it.
- `gameplay/world/DockingService.gd` (new): `_on_dock_requested(peer_id, ship_ids, station_key)`,
  `_on_undock_requested(peer_id, ship_ids)`, `_on_stop(ship_ids)`, `_on_ship_destroyed(ship, pos, faction)`,
  `_on_peer_ships_removed(peer_id)`, `_physics_process(delta)`,
  `static choose_berth(berths: Array, rank: int, from: Vector3) -> int`, `release_all(station_key: String)`,
  `stores_ships_of_connected_peer() -> bool`,
  test getters `state_of(ship_id: int) -> StringName`, `stored_at(station_key: String) -> Array`,
  `lane_holder(station_key: String, berth: int) -> int`. Goals pushed on `request_dock_goal` (no listener yet).
- `gameplay/world/LocationInstance.gd`: add the service in `install_services` when `damage`.
- `gameplay/world/LocationManager.gd`: do not free a sleeping instance while its
  `DockingService.stores_ships_of_connected_peer()` is true (Q4).
- `gameplay/world/LocationEventBus.gd`, `core/GameEventBus.gd`: signals of §8.
- `gameplay/net/RequestRouter.gd`: `request_dock`, `request_undock`, `request_tactical_dock` → `_dock(...)`, warp refusal `docked`.
- `gameplay/net/PlayerRecord.gd`: `docked_at`. `gameplay/net/Session.gd`: `peer_ships_removed` at grace end.
- `gameplay/net/InstanceRelay.gd`: drop `dock_complete`.
- Metrics `Docking.*` in `core_spec.md §7`.

Acceptance: `DockingCheck` PASS; `StationGenerationCheck` reachable-berth report; `LocationWarpTest`
46 ok / 0 FAIL; `PhysicsOnlyCheck` counts unchanged; `LocationSeedCheck`, `StationEntityCheck` PASS.

### D2 — AI flight and procession — built 2026-12-03

Note: `DockingFlightCheck` PASS (standalone and wrapped). `PhysicsMotionCheck` over it reports 15 small
position-bound hits (0.01–0.05 m) in the first frames of a ship's launch from rest. This is an OLD failure of
the guard, not of docking: on a clean worktree of HEAD (commit f37514e plus the owner's uncommitted files)
`PhysicsMotionCheck` over `FlightCheck` fails with 320 hits of the same kind (checked 2026-12-03). The guard's
one-step bound must be re-derived for the explicit-inertia steering (todo). StressTest AI time not measured.

Files: `gameplay/ai/AIPilot.gd` (`_dock`, `has_dock_goal()`, `_on_dock_goal(ship_id, goal)`,
`_dock_fly(delta)`, `has_tactical_order()`), `gameplay/ai/AIController.gd` (no engage while docking),
`gameplay/net/Session.gd` (§11.3 rule, `_has_dock_goal(ship: Ship) -> bool`),
`gameplay/fleet_command/EscortQueue.gd` (`_AWAY_ORDERS`), `gameplay/fleet_command/TacticalInputHandler.gd`
(station right click), `DockingService` (column wait points, `navigation_order_completed`).

Acceptance: `DockingFlightCheck` PASS and PASS under `PhysicsMotionCheck`; `FlightCheck`,
`GroupMoveCheck`, `WarpInterruptCheck`, `LocationWarpTest`, `NetLagTest` (N-20 ok) PASS; StressTest AI
time unchanged within noise.

### D3 — Player input and approach HUD — built 2026-12-04

Built as specified, with these small points: the berth number on the HUD is the berth index + 1; station names are shown in capitals; a free event with reason `undocked` shows no message; the dock key works only in Pilot mode (it is not blocked by the system map panel or a warp cinematic: the router refuses what cannot run); the lane out of an undocking ship is found from the station's berth whose exit matches `info.exit`. Extra: `test/DockingLiveTest` (movie mode run: dock, approach, docked, undock were all reached; screenshots checked). Nothing in §12 needed a change.

Files: `project.godot` (action `dock` G; restart the editor first),
`ui/pilot/DockPanel.gd` (new: key handling, text panel, lane drawing), `ui/PilotHUD.gd` (add it),
`core/services/PlayerState.gd` (`docked_at`), `ui/UITokens.gd` (colours, `DOCK_REASON_TEXT`,
`WARP_REASON_TEXT["docked"]`).

Acceptance: `DockingUICheck` PASS. Live in `Main` at the `sol_start/planet_2` hub (godot-ai MCP or movie
mode): dock with G (autopilot to the runway, slow drive in), cancel with G, interrupt with W, refusal
`NO STATION IN RANGE`; screenshots of each state.

### D4 — Services screen, undock, polish, hosted

Files: `ui/pilot/DockPanel.gd` (services panel, UNDOCK button, waiting text), `test/HostedSessionTest.gd`
(`--dock` bot step), spec updates of §18, `docs/SYSTEMS.md`, `SIGNAL_CATALOG.md`.

Acceptance: live: dock → services list matches the station's working module functions → undock with
escorts in procession → formation resumes. `HostedSessionTest` with a docking client bot PASS (also at
150 ms lag). `graphify update .`

### D5 — Toasts and dock prompt (§12.5) — built 2026-12-08

Seen in `DockingLiveTest` (movie mode): prompt, docked toast, edge arrow. Not yet tried with a mouse or
heard: the map DOCK button and the four sounds.

Files: toast component (UI spec), `ui/pilot/DockPanel.gd`, `ui/local_map/` (DOCK button),
`data/station_config.tres`, `core/resources/StationConfig.gd`, `core/GameEventBus.gd`.

Acceptance: `DockingUICheck` updated and PASS. Live: prompt at 2 km, G docks, each toast has its
tone and sound, map DOCK button docks, edge arrow points to a far-side berth.

### D6 — Dock lights (§12.6)

Files: `core/resources/DockLightStyle.gd`, `FactionData.gd`, `data/factions/independent.tres`,
`gameplay/world/DockGuide.gd`, blink shader.

Acceptance: live: two white rows at each fitting berth within 2 km; only the assigned berth while
docking.

---

## 17. Risks

| # | Risk | Plan |
|---|---|---|
| R1 | The AI cannot stop inside 10 m at the hold point in an open-top bay (walls, overshoot) | Tune `dock_tolerance_m` and the last band in data; `DockingFlightCheck` measures the stop error |
| R2 | Lane mouths of generated stations are often unreachable (another module on the axis past `approach_cells`) | `StationGenerationCheck` reports it per role; if it is common, the generator gets a "lane to the edge" rule (stations spec change) |
| R3 | Lanes of two berths cross each other in front of a dock arm (berth points are data) | Lanes are separate mutexes; crossing lanes can collide. First iteration accepts it; a later rule could link crossing lanes |
| R4 | The N-20 narrowing changes player feel: while docking the mouse aim does nothing | Shown on the HUD (`AUTOPILOT · THRUST TO CANCEL`); thrust input interrupts |
| R5 | A parked ship blocks an exit forever | Undock waits and says so; a later iteration can pick another free berth exit of the same size |
| R6 | `ShipTransfer` extraction touches warp code | Pure move; `LocationWarpTest` and `HostedSessionTest` before D1 ends |
| R7 | `project.godot` edit while the editor is open | Restart the editor before saving project settings (CLAUDE.md rule) |
| R8 | Escort ids stay in the queue after their instance is freed | Existing behaviour for ships lost with an instance; Q4 |

---

## 18. Owner decisions (2026-12-02)

| # | Question | Decision |
|---|---|---|
| Q1 | May any ship dock at any station, whatever its faction? | Yes. Dock anywhere until reputation exists. |
| Q2 | Should combat block docking? | No, not now. No combat lock for docking. |
| Q3 | Speed bands: advice or enforced? | Docking is always autopilot: the ship flies to the runway (lane mouth) and drives itself in slowly within the bands. Any thrust input interrupts the procedure. No manual docking mode. |
| Q4 | May an instance that stores ships of a connected player be freed? | No. It may sleep but is not freed while it stores ships of a connected player. |
| Q5 | Dock key | G (dock, cancel, undock). A settings menu with key remapping is a later task. |

## 19. Changes to other specs

Apply each in the commit that builds the phase (living-spec protocol). Until then: `Spec updated: pending`. D1 rows applied: physics §2.1, game event bus + catalog, `core_spec.md §7`, netcode §5.1.1, warp transition §5. D1 builds no `autopilot` argument and no combat lock (owner decisions).

| Spec | Change |
|---|---|
| `system-physics/system-physics_and_movement.md §2.1` | Spawn-state row: "velocity only for the warp arrival exit speed **and the undock exit speed** (`system-docking.md §9.2`)"; callers add `DockingService` (through `ShipTransfer.rebuild`). |
| `system-game_event_bus/system-game_event_bus.md` + `SIGNAL_CATALOG.md` + both bus scripts | `request_tactical_dock(ship_ids: Array, station_key: String)` (was `station_id: int`); `dock_requested(peer_id: int, ship_ids: Array, station_key: String)` [I]; `undock_requested(peer_id: int, ship_ids: Array)` [I]; new `request_dock(station_key: String)` [G→I], `request_undock(ship_ids: Array)` [G→I], `dock_state_changed(ship_id: int, state: StringName, info: Dictionary)` [G owner], `request_dock_goal(ship_id: int, goal: Dictionary)` [I], `peer_ships_removed(peer_id: int)` [I]; `dock_complete` removed (reason §8.2). Reserved markers removed. |
| `core_spec.md §7` | Rows `Docking.update`, `Docking.transfer`, `Docking.request`, `Docking.stored_count`. |
| `system-stations/system-stations.md §10.1` | Replace the text with a pointer: "Built as specified in `system-docking.md`". Step 4: escorts wait in a column on the leader's lane axis and enter their own lanes in order (§4.4, §7.2). §14 row "Docked state ..." → `system-docking.md`. §15 S8 check → `DockingCheck`, `DockingFlightCheck`. §6.4 lists the Docking group. |
| `system-netcode/system-command_input.md §3` step 6 | Dock goals: a Pilot command with no thrust and no strafe is not copied and does not cancel; with thrust or strafe it cancels (N-20). Remove "dock orders have no receiver yet". |
| `system-netcode/system-netcode.md §5.1.1` | Owner-only list: drop `dock_complete`; per-player events: add `dock_state_changed`. |
| `system-tactical_mode/system-fleet_command.md §4 / §5.3 / §5.6` | Dock orders mark ships away (B-5 reason gone); right click on a station = dock order. |
| `system-ai/system-ai_pilot.md §4, §5` | New goal DOCK_APPROACH (`wait` / `lane` / `leave`), its priority, `has_tactical_order()` includes it. `system-ai_behavior.md`: no autonomous engage while docking. |
| `system-locations/system-warp_transition.md §5` | `ShipTransferRecord` helpers live in `ShipTransfer.gd` (shared with docking). Warp request refused with `docked`. |
| `docs/SYSTEMS.md` | New row: `S8 · Docking · system-stations/system-docking.md · data/station_config.tres (Docking group), ShipDefinition.size_class · Docking.update, Docking.transfer, Docking.request, Docking.stored_count`. |
