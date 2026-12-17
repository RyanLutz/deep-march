# Traffic and Patrol Sites
*Tier 3 — Starter spec for the sites system. Status: fleshed out 2026-12-17 (user interview); S5 placeholder built, the rest not built. Placeholder built in S5 (`system-sites.md` §10). Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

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

## Placeholder first (built S5, 2026-12-15)

The details are in `system-sites.md` §10 (S5). In short:

- `traffic_path`: a loop of `params.waypoints` (4) points on a circle of radius `params.footprint_m`
  (3000 m) around the site, from its `heading_deg`. Not a path between two sites: a loop needs no
  second site and keeps clear of stations by the footprint rule. `axum-fighter-1` (`axum_fighter_scout`) traders
  with the `trader` AI profile fly it.
- `patrol_checkpoint`: `axum-fighter-1` (`axum_fighter_patrol`) ships with the `patrol` AI profile wander around it
  (owner required).
- Ship counts: `params.ships_curve` on local population. Placeholder values.

## Not built yet

- Trade routes between stations and from the entry ring; industry routes to resource sites; stops at nodes (S5 built only a four-point loop and a wander).
- The three types as data with their own ship classes, and the standing cost of attacking.
- The flotsam drop of destroyed traffic.

## Open (to flesh out)

- AI behaviour: docking and trading, fleeing, reacting to the player and to pirates (`system-ai`).
- Checkpoint turrets and range (`turrets.md`).
- Counts and ship mixes per type (values set in play).
- The tracked layer: timetable data and where it is saved (`system-saving.md`).
- Whether a ship that docks leaves the location or just waits inside.
