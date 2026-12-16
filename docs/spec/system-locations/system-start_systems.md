# Start Systems and Population Map
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. Not built. Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/multiplayer-start-systems.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

How the game picks a start system, and how population is spread over the galaxy.

## Decided

- Start search by criteria, for single and multiplayer. Not a fixed list; authored systems such as `sol_start` may be candidates. A harder start is a different score.
- The search scans the catalog (80 000 systems) with catalog data and a seeded hash only. It never builds a system.
- Start systems are always populated. Other systems are populated at 2 to 5 percent, multiplied by star type and `population_density` (`system-sites.md` §7).
- A friend's join start is the friend's system.

## Population density map (idea only, `galaxy-population-density.md`)

Voronoi bands subtracted from the star density; spiral arm centres denser; the galaxy centre occluded; a larger noise map spreads the factions at the start. Until the map exists `population_density` is 1.

## Placeholder first

The start search uses the catalog star type and a distance score. `population_density` is flat.

## Open (to flesh out)

- Rule 9 (start system always populated) is not built (S8). `sol_start` has its start hub as an authored site (`system-sites.md` §5 S3).
- Criteria and weights (security, a station, spread). Lawlessness per system (`system-sites.md` §12, point 14).
- Whether belt density is in the catalog.
- Hard start: station or not (`multiplayer-start-systems.md`).
- Reach of 3 to 6 systems at start and how ships unlock more (galaxy map spec change).
