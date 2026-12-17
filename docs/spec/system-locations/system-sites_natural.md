# Natural Sites
*Tier 3 — Starter spec for the sites system. Status: fleshed out 2026-12-16 (user interview). Placeholder entities built S12. Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## 1. Scope

Sites that are part of the place and need no people: asteroid cluster, very large asteroid, debris field, ice or gas pocket, comet or ice chunk. Category `natural`. All ignore local population (`population_driven = false`); counts come from `base_count` and the modifiers `belt_density`, `nebula_strength`, `star_type`, `owner`.

| Site | Notes |
|---|---|
| Asteroid cluster | Today's `asteroids` spawn-table entry became this site. Small in planet and moon orbits, dense in belts |
| Very large asteroid | A unique asteroid type. A drilling or extraction station (mining rig) can be placed on it. A derelict asteroid base can be inside one (`system-sites_derelict.md`) |
| Debris field | A loose field of wreck fragments |
| Ice or gas pocket | A small cloud to harvest. Gas pockets near gas giants |
| Comet or ice chunk | Moved out of this spec (user, 2026-12-17): a comet is an event, not a site (`docs/ideas/system-events.md`). Until events exist it is not built |

Natural sites are placed like asteroid fields (`system-locations.md` §4.4): an area around a centre, kept clear of stations.

## 2. Resources (user, 2026-12-16)

Each natural site holds a raw good, named in `params.good` (a `content/goods` id). Where the player goes decides what can be harvested. No new material types for now; a new material later is a data change.

| Site | Good | Notes |
|---|---|---|
| Asteroid cluster | `iron_ore` | The belt cluster is richer than the planet-orbit one |
| Very large asteroid | `iron_ore` | Rich and large. The only place a mining rig attaches |
| Debris field | `scrap_metal` | Salvage |
| Ice pocket | `water_ice` | Volatiles. A comet would hold `water_ice` too, when events exist |
| Gas pocket | none yet | Gas harvesting is a later mechanic (user). Add a good with it |

`steel_ingots` is processed, made by manufacturing. It is not found in space. Each site also has a **richness** (§4) that scales how much it holds.

## 3. Destruction (user, 2026-12-16)

| Body | Can be destroyed | On destruction |
|---|---|---|
| Small, medium, large asteroid | Yes | A little of its good drops |
| Debris piece | Yes | A little `scrap_metal` drops |
| Very large asteroid | **No**, not yet | It is a landmark and the rig mount |
| Ice pocket | No | A cloud, harvested later |

Destroying a body gives less than **harvesting** it properly. Harvest rules come with the mining design (`docs/ideas/mining.md`). Drop amounts are data.

## 4. Population and repopulation (user, 2026-12-16)

Registered in `system-saving.md` §3.

**Population.** An asteroid cluster has a `population` (the number of bodies alive) and a `population_max`. `population_max` comes from the site's size data, the location's **richness** and the location kind. The number of clusters in a location comes from generation (`system-sites.md` §5) and also depends on richness and kind.

**Richness.** A 0–1 value of a location. Placeholder: the system's `belt_density` scaled by a per-kind factor (`LocationKind.richness_factor`, new, data). A seeded per-location value is open.

**Repopulation by tick.** On each **economy tick** (`EconomyConfig.tick_sec`, 600 s) a site that repopulates gains `repop_per_tick × richness` bodies, up to `population_max`. Ticks are counted from world time. Another tick may be added if needed (user: several ticks are fine; tying it to the economy tick is the first choice).

**Catch-up, not simulation.** The game tracks no body health while no player is in a location, and runs no per-tick work for idle sites:

1. When the last player leaves a location, each repopulating site stores `population` (the bodies alive) and `tick` (now). Damaged bodies are not tracked: a survivor returns at full health.
2. When a location is entered, each repopulating site computes `ticks = now_tick - tick` and sets `population = min(population_max, population + ticks × repop_per_tick × richness)`. Then the bodies are spawned.
3. A site in a location **with a player in it is not updated**. It is frozen until the player leaves and returns, so a player can mine a cluster to nothing and it will not refill while they stay.
4. A site that has never been visited starts at `population_max`.

Which bodies exist at population N: the first N object indices of the site (positions and sizes come from `hash(location id, site index, object index)` as today). Which individual rocks were destroyed is not remembered. Placeholder; open if the player must see the same hole.

**Per site type** (`SiteDefinition.params.repopulates`, `repop_per_tick`):

| Site | Repopulates |
|---|---|
| Asteroid cluster | Yes |
| Debris field | Yes, slowly |
| Ice pocket | Yes, volatiles |
| Very large asteroid | Not destroyed, so no change |

Props do **not** repopulate: they are found once. Derelicts and graveyards gain new wrecks only by the war rate, not by richness (`system-sites_derelict.md`). Traffic and patrol ships use the same catch-up count (`system-sites_traffic.md`, to confirm).

## 5. Placeholder first

Reuse `Asteroid` and `Debris`. Ice and gas pockets are tinted asteroid fields with a harvest flag that does nothing yet. Built in S12: `SiteBody` bodies from `params.entity`. Not built: `population`, repopulation, richness, drops, `params.good`, the saved site record.

## 6. Open (to flesh out)

- Hit points, scale and harvest amounts of the very large asteroid.
- How a mining rig attaches to a very large asteroid (physics, no teleport).
- Harvest rules (`mining.md`, `economy.md`).
- The comet: see `docs/ideas/system-events.md`.
- Richness values and the seeded per-location value.
- Values: `repop_per_tick`, `population_max` per site, drop amounts.
- Whether the same hole is remembered when a player returns.
- Whether a second tick is needed for sites.
