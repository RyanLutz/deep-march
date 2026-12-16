# Derelict Sites
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. Not built. Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Dead structures and ships: derelict, dead ship graveyard, derelict or dead satellite, crashed ship on an asteroid, derelict asteroid base (inside a very large asteroid). Category `derelict`. Ignore local population. A `wreck_field` location holds many of them (`system-sites.md` §5.1).

## Decided

- A derelict is the wreckage of the stations spec (`system-stations/system-stations.md` §8: no capacity, no working modules). Ship derelicts reuse the husk of the salvage idea (`docs/ideas/ship-destruction-salvage.md`).
- A crashed ship sits on an asteroid only. Moons are backdrop and too far to see (user).
- A dead ship graveyard is a large derelict cluster: many husks in one area.
- A derelict asteroid base is a dead station inside a very large asteroid.
- Loot of destroyed ships (cargo pods, escape pod) is a prop (`system-sites_prop.md`).

## Placeholder first

S6: the `pirate_hideout` wreck graveyard reuses the `debris_field` site until a graveyard site exists.


A derelict is a hull piece with collision, no weapons, and no function. Reuse a ship's `-colonly` hull with a dull material.

## Built: ancient ruin (S9)

`content/sites/ancient_ruin`: category `derelict`, rare (`base_count` 0.01) in `planet_orbit`, `moon_orbit`,
`belt`, `deep_space` with `any_of` local population ≤ 0.1 or lawlessness ≥ 0.5, rolled on its own stream.
It carries the access code of one ancient gate, fixed by the generator; discovering it gives the code
(`system-sites_gate.md` §4). No model yet: a local map marker once discovered.

## Open (to flesh out)

- Salvage, tow and reverse-engineer rules (`salvage` and `towing` ideas).
- Which ship classes appear, by owner and age.
- Whether a derelict can hold loot, hazards or a trap (decoy).
