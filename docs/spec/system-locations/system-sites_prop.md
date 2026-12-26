# Prop Sites
*Tier 3 — Starter spec for the sites system. Status: split with flotsam 2026-12-17 (user interview), rewards decided, not built. Placeholder entities built S12 (2026-12-16). Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Small, simple sites that are fixed in a location (seeded, same place every visit), often with no use except to be found. Category `prop`. Loose things placed at random are **flotsam**, not props (`system-sites_flotsam.md`): cargo containers, cargo drops, escape pods, smuggler caches and war husks.

| Prop | Gives (user, 2026-12-17) |
|---|---|
| Shrine or memorial buoy | Experience and a line of faction text. A place to show faction flavour |
| Dead probe with a log | A log that gives a clue pointing to another location or site |
| Research probe or relay | Harmless. Experience, and perhaps a few free pips on the map |
| Working satellite | Population driven and owned. Traffic scenery, and perhaps a small scan bonus in its location |
| Collapsed ancient gate (`ancient_ruin`) | Rare. A gate code (built S9). Spawns only where local population ≤ 0.1 or lawlessness ≥ 0.5 (`any_of`) |

Moved out: the decoy or ambush signal waits for the event design (`docs/ideas/system-events.md`). The salvage claim marker was dropped; the idea lives on as the salvage beacon (`docs/ideas/ship-destruction-salvage.md`).

## Decided

- Props are hidden until found. Finding one gives `discover_xp` once.
- Some props are `population_driven` (working satellite, memorial); the rest are natural.
- Props are sites: fixed, seeded, same place every visit. Loose things are flotsam (user, 2026-12-17).
- Ancient ruins may do other things too, for example when the player already knows a gate (user, to talk about later).

## Placeholder first (built S12, 2026-12-16)

**Looks (2026-12-24):** hand-made kits replace the placeholder shapes: `system-sites_kits.md`.

A prop is a small body with collision (a primitive mesh with a tint) and a name label. The label shows the site's
`display_name` only when the player knows the site (`PlayerState.knows_site`); before, it is hidden. Common rules:
`system-sites.md` §6.1. Values are in `params.entity` and tuned in play. Visuals are placeholders.

| Site | Entity |
|---|---|
| `black_market` | Pirate storage depot and landing pad as a fixed assembly (`system-sites_kits.md`), no behaviour |
| `research_probe`, `memorial_buoy`, `dead_probe` | Small body with a name label, no loot, no log text (built 2026-12-17, placeholder values; used by the exploration kinds, `system-exploration.md`). `discover_xp` 10 |

No loot, log text or rescue yet. A prop moves only by physics (a hit pushes it). `container_prop` and `escape_pod_prop` moved to flotsam (`system-sites_flotsam.md`, built 2026-12-17) and are deleted from the site list.

## Open (to flesh out)

- Clue and log texts, and how a clue picks its target site or location.
- What the research probe's free pips show and how far.
- The working satellite's scan bonus (if any) and traffic role.
- Experience values (wait for the experience design).
- The decoy signal and random occurrences: `docs/ideas/system-events.md`.

## Saved state

Finite props (found once) must stay gone after a restart: the shared site record (`system-saving.md` §3) holds the count.
