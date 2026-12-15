# Traffic and Patrol Sites
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. Not built. Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Ships that move around a location: traffic paths, and the patrol checkpoint that anchors patrols. Category `traffic`. Both are population-driven (counts follow local population).

## Decided

- A traffic path is a set route. AI ships fly it by thrust only (physics-only rule). The player sees ships moving.
- Traffic of a location scales with local population; a hub location gets the most ships (`system-sites.md` §10).
- A patrol checkpoint is a small armed platform of an owner. Patrol ships exist only where the owner has a checkpoint.
- The spawn table of kind, owner and ships is in `system-sites.md` §10.
- Black and exotic markets are station sites (`system-stations`), not traffic.

## Placeholder first

One straight path between two sites of the location (hub to outpost, or gate to hub). One `corvette_patrol` as a trader, one as a patrol.

## Open (to flesh out)

- Path placement and shape: between sites, loops, entry to exit (`system-sites.md` §12, point 9).
- AI traffic behaviour: dock, trade, flee, react to the player and to pirates (`system-ai`).
- Whether traffic is simulated while nobody is in the location (the economy idea: AI trade is raw).
- Checkpoint turrets and range (`turrets.md`).
