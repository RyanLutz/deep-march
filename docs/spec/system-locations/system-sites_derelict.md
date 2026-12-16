# Derelict Sites
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. Placeholder entities built S12 (2026-12-16). Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Dead structures and ships: derelict, dead ship graveyard, derelict or dead satellite, crashed ship on an asteroid, derelict asteroid base (inside a very large asteroid). Category `derelict`. Ignore local population. A `wreck_field` location holds many of them (`system-sites.md` §5.1).

## Decided

- A derelict is the wreckage of the stations spec (`system-stations/system-stations.md` §8: no capacity, no working modules). Ship derelicts reuse the husk of the salvage idea (`docs/ideas/ship-destruction-salvage.md`).
- A crashed ship sits on an asteroid only. Moons are backdrop and too far to see (user).
- A dead ship graveyard is a large derelict cluster: many husks in one area.
- A derelict asteroid base is a dead station inside a very large asteroid.
- Loot of destroyed ships (cargo pods, escape pod) is a prop (`system-sites_prop.md`).

## Placeholder first (built S12, 2026-12-16)

A derelict is a husk: hull pieces with collision, no weapons, no AI, no function. The husk takes named parts of
an existing ship's parts file (`husk_parts_path`, today `content/ships/axum-fighter-1/parts.blend`) with their
`-hitbox` (`-convcolonly`) collision and puts a dull grey material on them. A name label shows once the site is
known (as props, `system-sites_prop.md`). Common rules: `system-sites.md` §6.1. Values in `params.entity`, tuned in
play. Visuals are placeholders.

| Site | Entity | Where (own stream, so other draws keep) |
|---|---|---|
| `derelict_ship` | 1 husk (core, engine, appendage of the patrol fighter) | `belt` 0.15, `deep_space` 0.2 |
| `dead_satellite` | 1 husk (the donut appendage only) | `planet_orbit` 0.3 |
| `graveyard` | 6 husks within 1 500 m, part sets in turn | `belt` 0.05, `deep_space` 0.05; `pirate_hideout` 0.5 in place of its `debris_field` (S6 placeholder, now replaced) |

`base_count` values are low on purpose; all at most 1 per location. There is no `wreck_field` kind yet.

## Built: ancient ruin (S9)

`content/sites/ancient_ruin`: category `derelict`, rare (`base_count` 0.01) in `planet_orbit`, `moon_orbit`,
`belt`, `deep_space` with `any_of` local population ≤ 0.1 or lawlessness ≥ 0.5, rolled on its own stream.
It carries the access code of one ancient gate, fixed by the generator; discovering it gives the code
(`system-sites_gate.md` §4). Model (S12, placeholder): a dark frozen monolith box 20 x 40 x 20 m with collision
and a name label once known; the local map marker once discovered stays.

## Open (to flesh out)

- Salvage, tow and reverse-engineer rules (`salvage` and `towing` ideas).
- Which ship classes appear, by owner and age.
- Whether a derelict can hold loot, hazards or a trap (decoy).

## To confirm: no repopulation, wrecks from war (user, 2026-12-16)

Derelicts and graveyards do not repopulate. They are finite, and war and combat create new wrecks. Wrecks created by destruction are **dynamic sites** that must be saved (`system-saving.md` §3): how a wreck becomes a site, how long it lasts, and a cap per location are open. Confirm when this spec is fleshed out.
