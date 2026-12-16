# Traffic and Patrol Sites
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. Placeholder built in S5 (`system-sites.md` §10). Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Ships that move around a location: traffic paths, and the patrol checkpoint that anchors patrols. Category `traffic`. Both are population-driven (counts follow local population).

## Decided

- A traffic path is a set route. AI ships fly it by thrust only (physics-only rule). The player sees ships moving.
- Traffic of a location scales with local population; a hub location gets the most ships (`system-sites.md` §10).
- A patrol checkpoint is a small armed platform of an owner. Patrol ships exist only where the owner has a checkpoint.
- The spawn table of kind, owner and ships is in `system-sites.md` §10.
- Black and exotic markets are station sites (`system-stations`), not traffic.

## Placeholder first (built S5, 2026-12-15)

The details are in `system-sites.md` §10 (S5). In short:

- `traffic_path`: a loop of `params.waypoints` (4) points on a circle of radius `params.footprint_m`
  (3000 m) around the site, from its `heading_deg`. Not a path between two sites: a loop needs no
  second site and keeps clear of stations by the footprint rule. `axum-fighter-1` (`axum_fighter_scout`) traders
  with the `trader` AI profile fly it.
- `patrol_checkpoint`: `axum-fighter-1` (`axum_fighter_patrol`) ships with the `patrol` AI profile wander around it
  (owner required).
- Ship counts: `params.ships_curve` on local population. Placeholder values.

## Open (to flesh out)

- Path placement and shape: between sites, loops, entry to exit (`system-sites.md` §12, point 9).
- AI traffic behaviour: dock, trade, flee, react to the player and to pirates (`system-ai`).
- Whether traffic is simulated while nobody is in the location (the economy idea: AI trade is raw).
- Checkpoint turrets and range (`turrets.md`).

## To confirm: repopulation and saved state (user idea, 2026-12-16)

Idle traffic and patrol ships may use the same catch-up count as natural sites instead of being simulated: a site stores a ship count and a tick when the last player leaves, and refills by economy tick on the next visit (`system-sites_natural.md` §4). A location with a player in it is not updated. Saved state: `system-saving.md` §3. Confirm when this spec is fleshed out.
