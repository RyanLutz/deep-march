# Derelict Sites
*Tier 3 — Starter spec for the sites system. Status: fleshed out 2026-12-16 (user interview); entities built as placeholders in S12, the rest not built. Placeholder entities built S12 (2026-12-16). Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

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

**Looks (2026-12-24):** hand-made kits replace the placeholder shapes: `system-sites_kits.md`.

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
(`system-sites_ancient_gate.md` §4). Model (S12, placeholder): a dark frozen monolith box 20 x 40 x 20 m with collision
and a name label once known; the local map marker once discovered stays.

## Decisions (user, 2026-12-16)

### Two kinds of wreck, kept separate

| | Site derelict | War husk |
|---|---|---|
| Origin | Generated from the seed (old ships, satellites, graveyards) | A ship disabled in combat (`docs/ideas/ship-destruction-salvage.md`) or added by the war rate |
| Kind | A site: fixed, same place every visit | Flotsam: placed randomly on each visit (`system-sites_flotsam.md`, user 2026-12-17) |
| Look | Its own placeholder look | The look of the ship that died |
| Saved | Only a population count per site | A record per husk: ship class, owner, cargo left |
| Rules | Mined for scrap; some hold technology | Salvaged, towed or captured; some hold technology |

They are separate because the husk takes its look from the ship and the site derelict has its own look (user).

### Population and removal

A derelict site keeps a **population count**, the same saved site record as the natural sites (`system-sites_natural.md` §4). Towing or mining a wreck away lowers it, and it stays gone. A wreck is not rebuilt from the seed. The store is built (`SiteStateStore`, Build 1, `system-sites_natural.md` §4): a derelict site uses row kind `site` with `per_tick` 0, so its count only falls. The derelict consumer is built (Built so far).

### The war rate: simulated war without a war

New wrecks appear by catch-up, not by simulation. They are war husks, which are flotsam: random positions, a cap per location. When a player returns to a location, the game adds wrecks from the ticks that passed, at the location's **war rate**, up to a cap. No AI fights, nothing runs while the player is away. A location with a player in it is not updated (as for natural sites).

The catch-up uses the shared `SiteStateStore` (Build 1, `system-sites_natural.md` §4): `catch_up` with `per_tick` = the war rate and `richness` = 1. Built (Built so far).

- First war rate (placeholder): the system's lawlessness, plus whether a pirate hideout is in or near the system. Faction borders are added when factions have territory.
- The new wrecks are a seeded mix of pirate and local faction ships.
- A quiet system gets almost none. A contested one gets more each time the player returns after a few ticks.
- The war rate can also be raised on purpose later (`docs/ideas/offscreen-fleet-battles.md`).

### Technology in wrecks

- Each wreck, site derelict or war husk, rolls once from the seed whether it holds a **technology id**. Most hold none and are scrap. A larger ship has a somewhat higher chance. Size only nudges the chance; it is not a gate. The roll is the same on every visit.
- The id is picked from a table keyed by the wreck's origin faction (an old Sol wreck gives Sol technology). What a technology unlocks waits for the technology design; for now a wreck holds an id.
- A **scan** (the third tier in `system-discovery.md`) shows that a wreck holds technology. Approach alone shows only an old wreck.
- To get the technology the wreck must be **reverse engineered**. A ship with a lab on board and enough size can do it in place. Smaller ships tow the wreck to an owned or friendly station (`docs/ideas/towing.md`).
- A technology id the player has not learned gives that technology. A known id gives experience and scrap.

### Traps (user, 2026-12-16)

- A few wrecks are trapped. The roll comes from the seed, like the technology roll, so it is the same on every visit.
- First trap: an **unstable reactor**. It explodes when the wreck is towed, or when a ship works on it up close. The damage, radius and the chance are data.
- A scan warns that the wreck is unstable. A careful player can skip it or prepare. Scanning therefore has two rewards: it shows technology and it shows danger.
- A trapped wreck can also hold technology. The risk goes with the reward.
- Not now: wrecks with automated defences. They need weapons on a wreck and a way to fight it.
- The decoy distress signal stays a prop (`system-sites_prop.md`).

### Saved state

Registered in `system-saving.md` §3: the site population count (derelict sites) and the war husk list. Technology ids are not saved, because the seed gives them again.

## Open (to flesh out)

- Salvage, tow and reverse-engineer rules (`salvage` and `towing` ideas).
- Which ship classes appear, by owner and age.
- Whether a derelict can hold loot, hazards or a trap (decoy).

## Open after the interview

- Trap values: chance, explosion damage and radius, what counts as working on it up close.
- Salvage, tow and reverse-engineer details (`docs/ideas/ship-destruction-salvage.md`, `towing.md`), and the lab size that allows reverse engineering on board.
- Wreck cap per location, war rate values and the mix of ship classes.
- Experience value for a known technology (waits for the experience design).

## Built so far (Build 6, 2026-12-17)

All values: `data/wreck_config.tres` (`WreckConfig`), placeholders. Rolls: `gameplay/world/WreckRoll.gd`. Check: `test/DerelictCheck.tscn`.

- **Site wreck count.** Sites with `params.wreck` (`derelict_ship`, `graveyard`, `dead_satellite`) get a `repop` entry with `per_tick` 0, so `catch_up_sites` and `SiteStateStore.watch` keep a `site` row that only falls. The first N objects exist. A wreck removed (destroyed) is gone for good.
- **War rate.** `WreckRoll.war_rate(system)` = `war_base` + `war_lawlessness_gain` x lawlessness (0 today) + `war_hideout_bonus` if a location of `hideout_kind` is in the system + seeded noise 0 to `war_noise` (own hash). Only a hideout in the system counts (not "near").
- **War husks** are flotsam: `content/flotsam/war_husk` (`war_driven`), in the flotsam table of belt, deep_space, planet_orbit, moon_orbit (cap 3, `start_fraction` 0: none on a first visit). `flotsam_of` uses the war rate as `per_tick` (richness 1). Husk k has a seeded owner (pirate with `war_pirate_share`, else the location faction), part set, technology id and trap, the same on every visit. Positions stay random. The husk is a husk body with the placeholder look of the patrol fighter, not the look of a ship that died. The saved husk record (ship class, cargo) is not built: only the count is kept.
- **Technology ids.** `WreckRoll.roll`: chance `tech_chance` + `size_bonus` x part count; the id comes from `technologies[owner faction]` (site wrecks: `site_wreck_faction`, sol). Stored in `look.tech` and `look.owner` only. No technology system, no scan display, no reverse engineering, towing or salvage.
- **Traps.** Chance `trap_chance` (same roll). `look.trap` {blast_radius_m, damage, effect}. `SiteBody.apply_damage` sets it off once (a shot, mining, the wreck destroyed); `SiteBody.blast` sends `hazard_damage` (source `wreck_trap`) to ships in the radius, as a mine (`Mine` now uses the same `blast`). Towing will call `apply_damage` too. No proximity trigger. The scan warning is not built.
