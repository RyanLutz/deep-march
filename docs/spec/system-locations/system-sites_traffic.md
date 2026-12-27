# Traffic and Patrol Sites
*Tier 3 — Starter spec for the sites system. Status: fleshed out 2026-12-17 (user interview); types, routes, stops and the cargo drop built 2026-12-17 (Build 5, "Built so far"). Placeholder built in S5 (`system-sites.md` §10). Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Ships that move around a location: traffic paths, and the patrol checkpoint that anchors patrols. Category `traffic`. Both are population-driven (counts follow local population).

## Decided

- A traffic path is a set route. AI ships fly it by thrust only (physics-only rule). The player sees ships moving.
- Traffic of a location scales with local population; a hub location gets the most ships (`system-sites.md` §10).
- A patrol checkpoint is a small armed platform of an owner. Patrol ships exist only where the owner has a checkpoint.
- The spawn table of kind, owner and ships is in `system-sites.md` §10.
- Black and exotic markets are station sites (`system-stations`), not traffic.

## Decisions (user, 2026-12-17)

### Three types of traffic, each with its own route

| Type | Route |
|---|---|
| Trade or civilian | Station to station, and the arrival edge (entry ring) to a station and back |
| Military | Patrol loops (circles) around a checkpoint or a station. A patrol stops at nodes along the loop for a while, then continues |
| Industry or mining | From a station out to a resource site (asteroid cluster, very large asteroid, ice or gas pocket) and back |

The type is data (`params.traffic_type`). Each type has its own ship classes, picked from the location kind and the owner (`system-sites.md` §10). A location with no station has no trade or industry traffic. Stop times at nodes and at stations are data.

### Layers

| Layer | Rule |
|---|---|
| Ambient | Exists only while a player is in the location. Made on entry from the local population curve, and gone when the last player leaves. Anonymous. Nothing is saved |
| Tracked | A few named ships with a route through the galaxy. A saved record with a timetable; the place comes from the clock, not from simulation. Later; a `tracked` flag is reserved in the data (`docs/ideas/traffic-layers.md`) |
| Story | A separate idea. Not in this spec |

A trade convoy is an **event** with a start and an end, not traffic (`docs/ideas/system-events.md`).

### Interaction

Every ship on the play plane is interactive (user). To start, the basic set: it can be targeted, scanned, followed and attacked. Attacking an ambient ship costs standing with its faction and may call a patrol. A destroyed trader drops cargo as flotsam (`system-sites_flotsam.md`). Dialogue, trade and missions are not part of this spec; they come later and for tracked and story ships first.

### Idle traffic

Ambient traffic is not simulated while nobody is in the location and is not caught up: it is re-made on entry. This replaces the earlier idea of a saved ship count (so traffic has no saved state).

## Placeholder first (built S5, 2026-12-15; replaced by Build 5 below)

The details are in `system-sites.md` §10 (S5). In short:

- `traffic_path`: a loop of `params.waypoints` (4) points on a circle of radius `params.footprint_m`
  (3000 m) around the site, from its `heading_deg`. Not a path between two sites: a loop needs no
  second site and keeps clear of stations by the footprint rule. `axum-fighter-1` (`axum_fighter_scout`) traders
  with the `trader` AI profile fly it.
- `patrol_checkpoint`: `axum-fighter-1` (`axum_fighter_patrol`) ships with the `patrol` AI profile wander around it
  (owner required).
- Ship counts: `params.ships_curve` on local population. Placeholder values.

## Built so far (Build 5, 2026-12-17)

- **Types as data.** `TrafficType` (`core/resources`), `content/traffic_types/<id>/traffic_type.tres`,
  `ContentRegistry.traffic_types`: `route` (`trade`, `industry`, `patrol`), `ships` (`{ship_class, variant,
  kind?, owner?}`, the first match on location kind and faction wins), `ai_profile`, `station_dwell_sec`,
  `node_dwell_sec`, `resource_sites` (industry), `drop_flotsam`, `tracked` (reserved, not used). Content:
  `trade` (traders, drop `cargo_drop`), `industry` (traders, resource sites: small and dense asteroid
  cluster, very large asteroid, ice pocket; drop `cargo_drop`), `military` (patrol ships, no drop). `warband` (patrol
  route, pirate clan ships by owner, no stops, no drop; authored sites only, `system-ai_commander.md` §12).
  Ships are a mix (user, 2026-12-25: use the Civic Transit Union ships). Ship k of a site takes the next entry of the mix, from a start that the location id picks. Entries that name the owner replace the general ones. Trade: Runabout (3 of 6), Atlas, Grand Tourer, Sovereign. Industry: Grand Tourer (2 of 3), Runabout (the Atlas got stuck at mining lane nodes). Military: Roadster (2 of 3) and Grand Tourer where the Civic Transit Union owns the site, else `axum-fighter-1`. Placeholder stop times: station 20 s, node 5 s (trade), 30 s (industry
  at the resource), 15 s (military).
- **Sites.** A traffic site names its type in `params.traffic_type`; ship class, variant and AI profile left
  the site params. `traffic_path` = trade, `patrol_checkpoint` = military (`waypoints` 4 on its
  `footprint_m` circle), new `mining_lane` = industry (`ships_curve` 1 to 3), added to `planet_orbit` and
  `moon_orbit` on its own stream, so existing sites keep. Generator step 6 (no traffic in an unpopulated
  system) now also applies to own-stream weights. In `belt` (no station) the traffic path gives no ships
  until a mining rig or station exists there.
- **Routes** (`LocationSpawner.traffic_of`, no RNG; each route a loop of nodes `[x, z, dwell]`). Trade: one
  route per neighbouring pair of station and gate sites (station to station, back and forth), and one per
  station from an entry point (`entry_points`, the entry ring) to the station and back. Industry: one route
  per station and resource site, to the resource site's near edge (`params.entity.radius` towards the
  station). Military: the loop around the checkpoint. A location with no station site has no trade or
  industry entries. Ship k of a site takes route k mod R and spawns mid-leg (never on a station),
  heading for the next node; it draws the same two spawn RNG values as before.
- **Flight and stops** (`AIController`, `system-ai_behavior.md` §5): per leg a path around stations and
  asteroids (`GroupPath`), the stop point pushed out of the station or asteroid circle, then a hold of the
  node's dwell. Thrust only; no motion writes (PhysicsOnlyCheck, PhysicsMotionCheck around TrafficCheck).
  Ships do not dock (docking stays a player and fleet feature).
- **Counts** by local population (`ships_curve`), budgets as in S5. Traffic ships are normal ships with AI
  (targetable, attackable), not in `enemies`, with empty `detection_groups`: never hostile.
- **Cargo drop.** A traffic ship whose type has `drop_flotsam` carries meta `cargo_drop`. `LocationSpawner`
  connects once per instance to the instance bus `ship_destroyed`; it spawns one flotsam body of that
  `FlotsamDefinition` (`content/flotsam/cargo_drop`, contents rolled like other flotsam, random stream)
  where the ship died, deferred. Not for a ship lost past the boundary (`death_cause` `lost`). The drop is
  not in a `flotsam_table`, so it is not counted or saved.
- **Ambient layer.** Traffic is made when the instance is created and has no saved state (no row in
  `system-saving.md` §3). A sleeping instance is frozen (not simulated) and freed after
  `sleep_timeout_sec`; the next entry makes the traffic again. A player who returns before the timeout
  finds the traffic where it was (accepted by the user, 2026-12-17).
- Test: `test/TrafficCheck.tscn` (generation of all three types, determinism, counts by population, no
  station no trade, routes per type, legs and stops of the dwell, ships near their route, cargo drop).

## Not built yet

- The standing cost of attacking an ambient ship and the patrol call (no standing system yet).
- Ship mixes per type (one placeholder ship class), docking at stations, the tracked layer.

## Open (to flesh out)

- AI behaviour: docking and trading, fleeing, reacting to the player and to pirates (`system-ai`).
- Checkpoint turrets and range (`turrets.md`).
- Counts and ship mixes per type (values set in play).
- The tracked layer: timetable data and where it is saved (`system-saving.md`).
- Whether a ship that docks leaves the location or just waits inside.
