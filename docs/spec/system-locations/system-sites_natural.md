# Natural Sites
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. Not built. Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Sites that are part of the place and need no people: asteroid cluster, very large asteroid, debris field, ice or gas pocket, comet or ice chunk. Category `natural`. All ignore local population (`population_driven = false`); counts come from `base_count` and the modifiers `belt_density`, `nebula_strength`, `star_type`, `owner`.

## Decided

| Site | Notes |
|---|---|
| Asteroid cluster | Today's `asteroids` spawn-table entry becomes this site. Small in planet and moon orbits, dense in belts |
| Very large asteroid | A unique asteroid type. A drilling or extraction station (mining rig) can be placed on it. A derelict asteroid base can be inside one (`system-sites_derelict.md`) |
| Debris field | Today's `Debris`. A loose field of wreck fragments |
| Ice or gas pocket | A small cloud to harvest for fuel. Gas pockets near gas giants. Harvest rules come with the mining idea (`docs/ideas/mining.md`) |
| Comet or ice chunk | A moving ice body to harvest. It moves by physics only |

Natural sites are placed like today's asteroid fields (`system-locations.md` §4.4): an area around a centre, kept clear of stations.

## Placeholder first

Reuse `Asteroid` and `Debris`. Ice and gas pockets are tinted asteroid fields with a harvest flag that does nothing yet.

## Open (to flesh out)

- Hit points, scale and harvest amounts of the very large asteroid.
- How a mining rig attaches to a very large asteroid (physics, no teleport).
- Harvest rules and goods (`mining.md`, `economy.md`).
- Whether a comet moves along a path (a `traffic` site) or by free flight.
