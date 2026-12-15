# Discovery of Locations and Sites
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. Not built. Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/discovery.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

How locations and sites become known to a player.

## Decided

- All sites are hidden until found. Sites of an allied faction are visible (`friendly.md`).
- The server stores the discovered sites per player (`PlayerRecord.discovered_sites`) and sends the client only visible sites.
- Finding a site gives `discover_xp` once.
- First visit to a system: the system map shows only the arrival location. The others appear as the player discovers them, remembered per player. Generation is cheap and deterministic, so nothing is preloaded: only the player's knowledge is hidden.
- Before a first visit the galaxy map shows only catalog facts (star type).
- Exploration locations show a special marker after landing.

## Placeholder first

Discovery by approach: a site becomes discovered when the player ship is within a radius. A debug key reveals all.

## Open (to flesh out)

- How a site is found: scan, approach, or both (`system-sites.md` §12, point 1). Sensor range ties to `system-sensors`.
- How a location is found: from the arrival location by scan, by warp-in, by map data.
- Experience and what it unlocks.
- Multiplayer: shared discovery in a group or fleet.
