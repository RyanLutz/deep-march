# Prop Sites
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. Not built. Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Small, simple sites, often with no use except to be found. Category `prop`.

| Prop | Notes |
|---|---|
| Floating cargo container | A lone box that may hold something small |
| Cargo drop or pod cluster | Loot of destroyed ships (salvage idea) |
| Escape pod | A survivor, a rescue contact or a body |
| Smuggler cache | Found by scanning only |
| Shrine or memorial buoy | A faction marker (for example a Sol sun-cult beacon) |
| Salvage claim marker | A faction or player beacon on a wreck |
| Decoy or ambush bait | A fake distress signal. Pirates use it to ambush (spawn table, `system-sites.md` §10) |
| Dead probe with a log | Tells a short story and hints at another site |
| Ancient ruin or monument | Rare. Spawns only where local population ≤ 0.1 or lawlessness ≥ 0.5 (`any_of`). Each ruin points to one ancient gate (`system-sites_gate.md`) |
| Research probe or relay | Quiet and harmless. Gives an exploration reward |
| Working satellite | Population-driven (owned). Orbits a planet location |

## Decided

- Props are hidden until found. Finding one gives `discover_xp` once.
- Some props are `population_driven` (working satellite, claim marker, memorial); the rest are natural.
- Ancient ruins may do other things too, for example when the player already knows a gate (user, to talk about later).

## Placeholder first

A prop is a small mesh with a name and a discovered flag. Behaviour (loot, log text, code) is added per prop later.

## Open (to flesh out)

- What each prop gives: loot, log text, reward, trigger.
- How scan finds a smuggler cache.
- Whether the decoy signal is visible to the player before the ambush.
