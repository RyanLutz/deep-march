# Sites System
*Tier 2 — System Spec. Status: draft, written 2026-12-15. Built: S1, S2, S3 (§5), S4 (§6), S5 (§10), S6 (§5.1, §10, first pirate scope), S7 (§9), S8 (§7, §8), S9 (gates, `system-sites_gate.md`), S10a (exploration kinds, `system-exploration.md`). Source: user design session
2026-12-15 (`docs/ideas/location-contents.md`, `docs/ideas/sub-location-cruise.md`,
`docs/ideas/multiplayer-start-systems.md`, `docs/ideas/station-construction.md`).*

Sibling specs (starter, 2026-12-15): `system-sites_natural.md`, `system-sites_derelict.md`,
`system-sites_prop.md`, `system-sites_traffic.md`, `system-sites_hazard.md`, `system-sites_gate.md`, `system-sites_ancient_gate.md`,
`system-cruise.md`, `system-discovery.md`, `system-start_systems.md`, `system-exploration.md`,
`system-pirates.md`.

Related: `system-locations.md` (locations, kinds, spawn tables), `system-stations/system-stations.md`
(station modules, core sizes), `system-physics/system-physics_and_movement.md §2.1` (physics-only rule),
`system-economy/` (markets), `docs/ideas/discovery.md`, `docs/ideas/friendly.md`.

Where this spec and `system-locations.md` differ, this spec wins for sites. `system-locations.md`
changes in the same commit as the code (living spec protocol; list in §11).

---

## 1. Overview

A location is a place on the system map. A **site** is a thing inside a location: a station, a
derelict, a very large asteroid, a prop. What sites a location holds comes from its **location
kind**, the owner faction and the system. Sites are hidden until the player finds them. Ships
move between sites inside a location by **cruise**, which is faster flight and not a warp.

### Design goals

- A location is not only asteroids. Each location kind has its own mix of sites.
- Space is sparse. Most systems have no stations. Exploring pays.
- One clear owner per generated location.
- Adding a site or a location kind needs only new `.tres` files. No code change.
- Generation is deterministic from `galaxy_seed + system_id` (as `system-locations.md` §1).

---

## 2. Vocabulary

| Term | Meaning |
|---|---|
| Location | A `LocationDefinition`: a clickable place on the system map. One data type. |
| Location kind | A template for a location (`content/location_kinds/<id>/kind.tres`). |
| Site | A thing inside a location, described by a `SiteDefinition` (§4). |
| Prop | A site of category `prop`: small, simple, often with no use except to be found. |
| Flotsam | A loose thing placed at random on each visit. Not a site: no map marker, no discovery (`system-sites_flotsam.md`). |
| Hub | The one large station of a location. |
| Owner | The faction that owns a location (`LocationDefinition.faction`). |
| Populated system | A system with stations and traffic (§7). Most systems are not. |
| Local population | `population_density(system)` × the location's population factor (§5). A number 0–1 that drives site counts in one location. |
| Cruise | A ship mode with a higher speed limit and thrust, flown by the thrusters (§9). |
| Discovered | A site the player has found. Only discovered sites are shown (§6). |

The words "site" (for a location) and "point of interest" are retired (user, 2026-12-15). The old
`site` location kind and the Site Plane words are renamed in §11.

---

## 3. Rules

| # | Rule |
|---|---|
| 1 | A location has one data type, `LocationDefinition`. A thing inside it is a site, never a location. |
| 2 | A station is a site. It is never a location kind. |
| 3 | A generated location has one owner. It has at most one large station (the hub). It may have outposts and small stations. There is no hub cap per system: the limit is the number of terrestrial planets the system generator makes (user, 2026-12-15). |
| 4 | Rule 3 is for generation only. Station construction by players and factions is open (§12). |
| 5 | All sites are hidden until discovered. Sites of an allied faction are visible (§6). |
| 6 | Site counts depend on the local population, the location kind, the owner and the system stats (§5). All weights and curves are data. |
| 7 | Sites use their own RNG stream per location: `hash(galaxy_seed + location id + "/sites")`. It draws from no other stream, so the other generation does not change (`system-locations.md` §5.1). Authored locations never change seeded generation. A location always has the same sites. |
| 8 | Cruise moves ships by thruster force only. No code writes position or velocity for it (physics-only rule). |
| 9 | Start systems are always populated (§8). |
| 10 | `arrival` is not a location kind. It is a flag (`LocationDefinition.is_arrival`) on one location per system. The generator picks it by seed from the locations with no hostile owner (user, 2026-12-15). |
| 11 | Every system has at least one `deep_space` location (population factor 0, natural sites only). It is always a valid arrival, so a hostile system still has a safe place to jump to. |
| 12 | A body can spawn its location (user, 2026-12-15). A strange planet is a planet type that the system generator places. Its location kind (`strange_planet`) is chosen by the body's type, not by the location rolling a planet. The planet type names its location kind, default `planet_orbit`. A location never spawns a body. |

---

## 4. Resources

### 4.1 `SiteDefinition` (`core/resources/SiteDefinition.gd`, `content/sites/<id>/site.tres`)

| Property | Type | Meaning |
|---|---|---|
| `id` | `StringName` | Folder name |
| `display_name` | `String` | Name once discovered |
| `category` | enum | `station`, `natural`, `derelict`, `prop`, `traffic`, `hazard`, `gate` |
| `size_class` | enum | `none`, `small`, `large`. A `large` station is a hub (rule 3). Other categories: `none` |
| `scene` | `PackedScene` or empty | The visual and physics scene. Stations use `Station` built from a `StationConfig` / `content/stations/<id>/station.tres` |
| `params` | `Dictionary` | Category data (for example station id, path waypoints, harvest amount) |
| `discover_xp` | `int` | Experience for finding it. 0 = none. Experience itself is not designed (§12) |
| `population_driven` | `bool` | True: the count follows the local population (§5): stations, outposts, traffic, patrols, markets, checkpoints. False: natural sites (asteroids, debris, derelicts, ice, props, hazards) ignore it (user, 2026-12-15) |
| `owner_required` | `bool` | True: needs an owner faction (stations, checkpoints) |

### 4.2 `LocationKind` additions

| Property | Type | Meaning |
|---|---|---|
| `site_table` | `Array[SiteWeight]` | What sites a location of this kind may get |

`LocationKind` also gets `population_factor` (float, default 1): the factor used when the location
has no planet type (belt, arrival, moon orbit and so on).

`LocationKind.owner` (`StringName`, default empty, S6): a fixed owner faction. Every generated
location of the kind gets this owner, in any system; the system owner rule (§5 Owner) does not
replace it. Example: `pirate_hideout` has `owner = pirate`.

`SiteWeight` (`core/resources/SiteWeight.gd`): `site_id`, `curve` (`Curve`: local population 0–1 to
the average number of this site in the location; used when the site is `population_driven`),
`base_count` (float: the average number when it is not), `max_per_location` (0 = no limit),
`modifiers: Array[SiteModifier]`, `own_stream` (bool, S9: roll and place on its own stream after the other
sites, so adding the weight keeps every existing site; `system-sites_gate.md` §4).

`SiteModifier`: `stat` (`star_type`, `belt_density`, `nebula_strength`, `owner`, `has_site`),
`value` (for example `yellow_dwarf`, `pirate`, a site id for `has_site`) or `min` / `max` for
numbers, and `scale` (multiplies the curve result). Modifiers multiply. `has_site` is true when
the location already has that site (for example outposts near a hub). Planet count and planet type
are not modifiers: planet type is in the local population (§5).

`SiteWeight` also has `any_of: Array[SiteCondition]` (empty = no condition). The weight applies only
when at least one condition is true. `SiteCondition`: `stat` (`local_population`, `lawlessness`),
`min` / `max`. Example (user, 2026-12-15): the `ancient_ruin` site is a rare natural site in normal
locations with `any_of` local population ≤ 0.1 or lawlessness ≥ 0.5, so ruins are away from
civilized factions. `lawlessness` is a 0–1 stat of the system (the inverse of the security level of
`multiplayer-start-systems.md`); it is not defined yet (§12).

`SiteWeight` entries replace the `station` and `asteroids` spawn-table entries that kinds carry
today (§11).

### 4.3 `SitesConfig` (`data/sites_config.tres`, referenced from `world_config.tres`)

| Property | Meaning |
|---|---|
| `populated_chance_min`, `populated_chance_max` | Chance that a system is populated (§7): 0.02 and 0.05 (user: 2 to 5 percent) |
| `star_population_curve` | Scale on the chance by `star_type`: strong, large and weak stars lower it (user) |
| `planet_type_population` | Dictionary: planet type to population factor (0–1 or more). A terrestrial planet is highest. Values set in play |
| `cruise_speed_scale`, `cruise_thrust_scale` | Cruise limits as a factor of normal (§9). First values set in play |
| `cruise_brake_margin_m` | Distance before a site where cruise ends and the ship brakes |
| `cruise_interrupt_on_damage` | Placeholder (default false): damage interrupts cruise (§12 point 2 open) |
| `site_area_fraction` | Generated sites sit within `radius ×` this fraction (§5 step 4). 0.5 |
| `hostile_owners` | Location owners never picked as the arrival (rule 10): `["pirate"]` |
| `discover_radius_m` | Placeholder discovery (§6, S4): a site within this distance of a player's controlled ship is discovered. 5000 |
| `discover_check_interval_sec` | Seconds between the server discovery checks (§6, S4). 1.0 |
| `visible_owners` | Placeholder (§6, S4): site owners every player sees (neutral = friendly). `["independent"]` |
| `density_noise_frequency` | Population density map (§7, S8): cellular noise frequency per galaxy unit. 0.00005 (cells about 20 000 units) |
| `density_band_width` | Width of the dense band along the cell edges, in noise distance units. 0.3 |
| `density_min`, `density_max` | `population_density` range: 0.1 inside a cell, 1.0 on a cell edge |
| `start_reach_min`, `start_reach_max` | Start search (§8, S8): reachable systems the start system must have. 3 and 6 (user) |
| `start_score_jitter` | Weight of the seeded tie-break in the start score. 0.05 |
| `gates` | `GatesConfig` (`data/gates_config.tres`, S9): gate pass counts, pair window, charges, use radius (`system-sites_gate.md` §3) |
| `start_hub_site` | Site the search start system gets when generation gave it no hub (§8). `hub_station` |

All values are `@export` with type hints.

### 4.4 `LocationDefinition` additions

`is_arrival: bool`: true for the one arrival location of the system (rule 10).

`sites: Array[Dictionary]`: generated or authored sites, each `{site_id, position: Vector3 (Y = 0),
heading_deg, owner: StringName}`. Generated at §5 step 4. Authored locations write the list directly.
An authored entry may add `params` (Dictionary): it is merged over the site's `params` (S3; `sol_start`
uses `seed_id`, §5 S3).

`local_population: float` (S5): the location's local population (§5), written by the generator. Spawns
read it (traffic ship counts, §10). Authored locations write it; default 0.

---

## 5. Generation

**Local population (user, 2026-12-15).** Each location has a local population:
`local_population = population_density(system) × factor`. `factor` is
`SitesConfig.planet_type_population[planet type]` for planet locations, else
`LocationKind.population_factor`. The number of hubs in a system follows from its planets: a
terrestrial planet has a high factor, so it often gets a hub. Planet count is not a stat itself,
but more terrestrial planets mean more hubs. There is no system-level count and no hub cap.

**Location step.** Runs once per location, on the location's site RNG stream (rule 7). Site positions that need no draw use a hash, as body sites do (`system-locations.md` §5.1).

1. Read the location kind and the owner.
2. Read the system stats: `star_type`, `belt_density`, `nebula_strength`, `population_density`.
   Read the planet type for planet locations.
3. Compute `local_population` (above). For each `SiteWeight` in the kind's `site_table`:
   `e = base × product(modifiers)`, where `base` is `curve(local_population)` for a population-driven site and `base_count` for any other; the count is `floor(e)` plus 1 with
   probability `frac(e)`; keep within `max_per_location`. A `large` station has a curve that gives
   at most 1 (rule 3).
4. Place each site. Stations keep out of each other's and of asteroids' footprints. Placement
   uses the location's spawn-area logic of `system-locations.md` §4.4.
5. Hub rule (rule 3): after the rolls, keep at most one `large` station. A second large station is
   dropped, not downsized.
6. An unpopulated system (§7) skips every `category = station` weight and every `traffic` weight,
   except in a location whose kind fixes its owner (`LocationKind.owner`, S6): a pirate hideout far
   from civilization still has its pirate station.

Terrestrial planet locations carry a modifier that raises the station chance (user).

**Built in slice S1 (2026-12-15, `gameplay/world/SiteGenerator.gd`).** Called at the end of
`SolarSystemGenerator._generate_locations`; fills `sites` of generated locations only. Details of the
code:

- Stats: `star_type` from the galaxy catalog record (`StarField.record_for`). `belt_density` is the
  mean `density_multiplier` of the system's belts (0 with no belt). `nebula_strength`,
  `lawlessness` are 0 and `population_density` is 1 until they are defined; each is one function.
- Planet locations are the kinds with `at_planet` placement; the planet is `owner_body`. A planet
  type missing from `planet_type_population` uses the kind's `population_factor`.
- Step 3: one `randf` per weight, always (also when `any_of` fails), so a data change in one weight
  keeps the other weights' rolls. A modifier with `use_range` matches a number in
  `min_value`..`max_value`; else its `value` equals the stat as text.
- Steps 5 and 6 apply during the rolls in table order: the first large station is kept.
- Step 4: position = random point (site RNG) within `radius × SitesConfig.site_area_fraction`,
  `heading_deg` random. Footprint rule since S3 (below).
- Since S5 step 4 has three passes: other sites, then stations, then `traffic` sites. A traffic site
  retries like a station (same try limit and gap rule) with its footprint `params.footprint_m` (the
  loop radius of a path), so its loop keeps clear of stations, asteroid areas and entry points. The
  third pass keeps every earlier draw, so stations stay where S3 put them.
- `owner` = the location's `faction` for `owner_required` sites, else empty. A site with
  `owner_required` is not skipped when the location has no owner (location owners were not generated in S1; S3 generates them).
- Sites register in `ContentRegistry.sites` (folder name = id).

**Built in slice S2 (2026-12-15).** Rules 10 and 11:

- Kind `content/location_kinds/deep_space/`: `near_star` at 8000 (the old `arrival` kind's
  placement, same `order` 0, so no shared RNG draw moves), `deep_space_{n}`, count 1, population
  factor 0, site table: small asteroid cluster, debris field, container prop (placeholder
  `base_count`). The `arrival` kind is removed. Its generated id `<system>/arrival` becomes
  `<system>/deep_space_1`; nothing saved refers to it, so no alias is kept.
- `SiteGenerator.pick_arrival`, called at the end of `SolarSystemGenerator._generate_locations`:
  candidates are the locations whose `faction` is not in `SitesConfig.hostile_owners` (data,
  `["pirate"]`; factions have no hostility data yet). One draw on its own stream
  `hash(galaxy_seed + system_id + "/arrival")` picks one. `deep_space` has no owner, so it is
  always a candidate. A location already flagged (authored) keeps the flag and no pick runs.
  `LocationDirectory` runs it again after the authored merge when the merged system does not have
  exactly one flagged location (an authored arrival wins over the generated one).
- Code uses `is_arrival`, never a kind: `LocationDirectory.arrival_of`, the interstellar jump check
  in `LocationManager`, the galaxy-map jump (`SystemMap`), the start fallback.
- System map: only the arrival and the visited locations (`system-locations.md` §8, System map UI).

**Built in slice S3 (2026-12-15).** Rules 2, 3 and stations as sites:

- The `station` location kind and the `at_station` placement are removed. Generated ids
  `<system>/station_<n>` are gone; nothing saved refers to them, so no alias is kept. The system data
  keeps `planets[].stations[]` (its RNG draws fix the generation sequence); no location reads it.
- Station sites: `content/sites/hub_station` (`size_class` large, `params.core_size = "station"`) and
  `content/sites/outpost` (small, `params.core_size = "outpost"`, `params.role = "outpost"`). Both
  `population_driven` and `owner_required`. `planet_orbit` gets a hub weight (curve 0 below local
  population 0.3, 0.9 at 1, `max_per_location` 1) and an outpost weight (curve 0 → 1 at 1, at most 3,
  modifier `has_site hub_station` × 2), appended after the natural weights so their rolls stay the
  same. `moon_orbit` gets outposts only (curve 0 → 0.6) and `population_factor` 0.3. Placeholder
  values, tuned in play.
- **Owner (rule 3).** A kind with a fixed `owner` (§4.2, S6) sets that owner first, in any system.
  Else, in a populated system (§7) every generated location with local population > 0
  gets the system owner; other locations (deep space) and unpopulated systems have none. The
  system owner is the first non-empty `faction` of a `planets[].stations[]` entry in the system data
  (authored systems), else one id of `data/factions` that is not in `SitesConfig.hostile_owners`,
  sorted by name, picked by `posmod(hash(galaxy_seed + system_id + "/owner"), count)`
  (`SiteGenerator.system_owner`). The owner is set before the arrival pick, so rule 10 reads it.
- **Step 4 footprint rule.** Other sites are placed first (one point each, as before), then stations.
  A station draws a point and retries (`StationConfig.generation_try_limit`) until its footprint keeps
  `StationConfig.site_gap_m` from every footprint so far: asteroid spawn-table areas (`center`,
  `area_radius`), entry points (radius 0), other sites and earlier stations. Footprint radius:
  `params.footprint_m`, else `StationConfig.core_footprint_m[params.core_size]` (asteroid sites carry
  `footprint_m`). After the try limit the last point is kept. The list keeps table order, so the hub
  is the first station.
- **Spawn.** On activation `LocationSpawner.tables_of(def)` turns each station site into a `station`
  spawn entry (the site params, `center` = site position, `faction` = site owner) placed before the
  spawn tables; the server and a client replica both build it (`system-stations.md` §13.5). Keys stay
  `"<location id>#<n>"` in site order. A station has yaw 0: `heading_deg` is not used for stations
  until `Station` supports a yaw (its nav and berth code assume yaw 0).
- `core_size` (outpost, station, citadel) limits the generated core to `StationConfig.core_sizes`, and
  the role draw to roles with such a core (`system-stations.md` §13.7).
- **`sol_start`.** Authored `content/locations/sol_start_planet_2/` replaces the generated
  `sol_start/planet_2` (terrestrial orbit, owner `independent`) and writes one `hub_station` site at
  the centre with `params.seed_id = "sol_start/station_1"`: the old start station layout. A new seed
  gave a layout where the docking autopilot stops short (todo, docking). The asteroid field moves to
  (3500, 3500), radius 1500. `orchestrator.start_location_id` is `sol_start/planet_2`.
- Rule 9 (start systems always populated) is not built: the start search (§8) does not exist; it comes
  with S8. `sol_start` has its hub as an authored site.

### 5.1 Site tables of the location kinds (user, 2026-12-15, in progress)

Which sites a kind holds, not how many: the counts are data (curves, `base_count`) set in play.
"Pop" = population-driven site, "Nat" = natural site (§4.1).

| Kind | Sites |
|---|---|
| `planet_orbit` | Pop: hub, outposts, traffic path, patrol checkpoint (owned), working satellite. Nat: small asteroid cluster, dead or derelict satellite, debris field, ice or gas pocket (near gas giants), prop (floating container, escape pod; rare) |
| `moon_orbit` | Pop: outposts (no hub). Nat: small asteroid cluster, ice pocket, prop. A moon is backdrop, so no site sits on it |
| `belt` | Pop: mining rig (on a very large asteroid), mining outposts, patrol checkpoint (owned). Nat: dense asteroid clusters, very large asteroid, debris field, derelict, dead ship graveyard, ice pocket, minefield, prop. No hub. Pirate raids and the hideout are a separate kind |
| `deep_space` | Population factor 0, so no population-driven site. Nat: asteroid cluster, debris field, derelict, prop. Always at least one per system (rule 11). It is a quiet place with things to see |
| `jump_gate` | Built S9 (`system-sites_gate.md`). Common gate in use (user, 2026-12-15), in populated systems. Pop: the gate, patrol checkpoint (owned), traffic path, a small outpost. Nat: a little debris, rare prop. No hub. A common gate comes in a pair: each gate has one partner, a faster, cheaper jump a little beyond the normal radius (§12, point 15) |
| `ancient_gate` | Built S9 (`system-sites_ancient_gate.md`). Very rare kind: about 100 in the whole galaxy, placed by a galaxy-level pass, not a per-system chance. Nat only: the ancient gate, no people, hidden mysteries. Needs an access code from an ancient ruin. It jumps the player far across the galaxy (`jump-gates.md`) |
| `wreck_field` | Nat: many derelicts, dead ship graveyard, debris field, cargo pods, escape pod, smuggler cache, derelict asteroid base (in a very large asteroid), small asteroid cluster. Pop: patrol checkpoint (owned). Decoy distress signal (ambush bait). No hub, no outposts |
| `pirate_hideout` | Owner: pirate. Pop: one small pirate station or base (no hub), black market, patrol checkpoint, turret platforms. Nat: minefield, very large asteroid with a base inside, wreck graveyard, small asteroid cluster. Source of raids (§10). Pirates have no large hub. Built S6 (placeholder, below) |
| `strange_planet`, `rogue_body` | Exploration kinds, one kind per wonder (user). Spawned by a body of that type (rule 12). One landmark site, a few natural sites, no population-driven sites. First landing gives points and a special marker (open, S10b). Built S10a (placeholder, `system-exploration.md`): bodies on their own streams (chance 0.002 and 0.001 per system), `SolarSystemArchetype.planet_type_kinds` names the kind, landmark site `<kind>_landmark` (marker only, `discover_xp` 100) |
| `natural_wonder`, `spatial_rift` | Exploration kinds, one per wonder, placed by chance in a system (not tied to a body). Same contents rule. Built S10a (placeholder): `random` placement, `chance` 0.003 and 0.001, `order` 62 and 63. Contents and art not set yet |
| (other) | Not set yet. A mining outpost is a site, not a kind (user, 2026-12-15) |

**Built in slice S6 (2026-12-15): `pirate_hideout` (placeholder).** Kind
`content/location_kinds/pirate_hideout/`: placement `random`, `order` 50 (after every kind; random
placement draws on its own kind RNG, so no other location moves), `count` 1, `chance` 0.1 (rare;
placeholder for "far from civilization": `lawlessness` is not defined, §12 point 14, so there is no
`any_of` yet), distance 30–90 km, owner from `owner_pool` (§4.2, `system-pirates.md` "Hideout owners"), `population_factor` 0.2, no hub. Site
table (placeholder counts):

| Site | Category | Count | Note |
|---|---|---|---|
| `pirate_outpost` | station, small, population-driven, owner_required | flat curve 1, max 1 | `params` of `outpost` (core `outpost`, role `outpost`); the pirate faction colours are its look |
| `black_market` | prop | `base_count` 1, max 1 | Marker only. No market behaviour (open, §12 point 10) |
| `minefield` | hazard | `base_count` 0.7, max 1 | Site with `params.placeholder = true`. No mines and no damage yet (open, `system-sites_hazard.md`) |
| `asteroid_field` | natural | `base_count` 0.8, max 1 (was `asteroid_cluster_small`; belt value 1.5, max 3, was `asteroid_cluster_dense`) | radius 500 to 2000 m, density 0 to 1 (`system-asteroid_fields.md`) |
| `graveyard` | derelict | `base_count` 0.5, max 1 | S12: the dead ship graveyard (`system-sites_derelict.md`); replaced the `debris_field` stand-in in the same table slot |

All sites are hidden until discovered (§6, S4): the pirate owner is not in `visible_owners`.
`pick_arrival` never picks a hideout (`SiteGenerator.is_hideout`), and the start location falls
back to the arrival when the configured one has a hostile owner (`LocationManager._resolve_start`).

---


## 6. Discovery

- The server stores the discovered sites per player (`PlayerRecord.discovered_sites`).
- A site is visible to a player when it is discovered, or when its owner is allied with the player
  (`friendly.md`).
- The server sends the client only visible sites. The client never receives a hidden site.
- Finding a site adds `discover_xp` once.
- How a site is found: contact, approach and scan tiers (decided 2026-12-16, built Build 10, `system-discovery.md`).

**Built in slice S4 (2026-12-15, `gameplay/world/DiscoveryService.gd`).**

- **Site key.** `SiteGenerator.site_key(location_id, index)` = `"<location id>@<index>"`, the index in
  `LocationDefinition.sites`. Stable: the site list of a location never changes (rule 7).
- **Server state.** `PlayerRecord.discovered_sites` (site key → true) and `PlayerRecord.visited_locations`
  (location id as `String` → true). `Session._place` marks the location visited each time the peer
  enters an instance. Not saved: PlayerRecord has no persistence yet (in memory for the session).
- **Visible.** `DiscoveryService.is_visible(rec, def, index)`: the key is in `discovered_sites`, or the
  site has an `owner` and the owner is allied with the player. **Placeholder:** allied = the same
  faction as `PlayerRecord.faction`, or an owner in `SitesConfig.visible_owners` (`["independent"]`:
  neutral counts as friendly, `friendly.md`); there is no faction relation data yet. So hubs and
  outposts of the player's own faction and of neutrals are visible (the `sol_start` hub is
  `independent`); natural sites (no owner) are hidden until found.
- **What the client gets.** On each instance entry, before `client_enter`, the server sends
  `PlayerState.client_set_discovery(visited, sites)`: the visited location ids and the visible site
  keys of the entered location. Nothing else about sites is sent. A remote client's replica builds
  only the visible station sites (`LocationSpawner.tables_of(def, visible)`; a hidden station keeps its
  station index, so keys stay `"<location id>#<n>"`); a station discovered later is built then. The
  client could still derive hidden sites by running the generator itself (deterministic): only the
  player's knowledge is hidden, not the data (`system-discovery.md`). The host's own player draws the
  shared server world (`system-netcode.md` §5.1.2), so a hidden station's model exists there; its maps
  hide it (open, §12 point 16).
- **Discovery (placeholder, §12 point 1).** By approach: every `SitesConfig.discover_check_interval_sec`
  the server checks each peer's controlled ship against the sites of its location; a site within
  `SitesConfig.discover_radius_m` (5000) that is not in `discovered_sites` is discovered once. The
  service adds the key, emits `site_discovered(peer_id, location_id, site_key, discover_xp)` on the
  instance bus ([I]) and sends the same signal to that peer only ([G owner], `Session.client_emit`).
  `discover_xp` rides on the signal; nothing awards experience yet (§12 point 6). No debug key yet.
- **Maps.** The system map shows the arrival and the server-sent visited locations. The local map
  shows a station only when `PlayerState.knows_site(station.site_key)` (a station with no site key,
  from a spawn table or a test, is always shown). Non-station sites have entities since S12 (§6.1) but
  no local map marker yet, except the gate and code sites (`system-sites_gate.md` §7, `system-sites_ancient_gate.md` §6).

### 6.1 Site entities (S12, 2026-12-16, placeholder)

Looks of these bodies (2026-12-24): `system-sites_kits.md` (shape `kit`; the primitive shapes stay for tests).

Natural, prop, derelict, gate and landmark sites appear in the world as real bodies, so space is not empty.
Per-site values are in the sibling specs (`system-sites_natural.md`, `_prop.md`, `_derelict.md`, `_gate.md`).

- **Data.** A site with `params.entity` has entities; without it (stations, traffic, `minefield`,
  `black_market`) it has none. Keys: `shape` (`sphere` = an asteroid, `box`, `cylinder`, `torus`, `husk`),
  `count`, `radius` (scatter radius, m; kept ≤ the site's `footprint_m` so stations keep clear, step 4),
  `size_weights` or `tier` (sphere: asteroid tier), `scale`, `size` / `radius_m` / `height_m` / `inner_m` /
  `outer_m` (primitives), `husk_parts_path` and `husks` (list of part-name lists, used in turn), `tint`,
  `glow`, `hp`, `mass`, `static` (frozen body), `label` (name label on the first object), `harvest`
  (flag only). A site's own `params` may override (authored sites).
- **Spawn path.** `LocationSpawner.tables_of` adds one `site_objects` entry per such site, after the
  traffic entries (so earlier RNG draws keep). The server spawns them when the instance activates
  (`LocationSpawner.run`), in site order, and they count against the entity budget
  (`LocationsConfig.max_physics_entities` or the location override): at the budget the spawner stops.
- **Asteroid fields (2026-12-20).** A site with `params.field` is not scattered: `LocationSpawner` adds an `asteroid_field` entry and an `AsteroidField` node makes the rocks on a grid and their bodies on demand (`system-asteroids/system-asteroid_fields.md`). The scatter below is for the other shapes.
- **Scatter.** Object k of site i: RNG seeded with `hash([galaxy seed, location id, i, k])`; uniform in
  the disc of `radius` around the site position (`count` 1 and `radius` 0: at the site), random yaw,
  Y = 0. No shared RNG: no other draw moves.
- **Body.** `SiteBody` (`gameplay/world/SiteBody.gd`) extends `Asteroid`: registered as kind `asteroid`,
  group `asteroids` (obstacle for group paths), damage and destruction as an asteroid. Placement at spawn
  only; afterwards it moves only by physics (a `static` body is frozen and never moves).
- **Replication.** As asteroids (`system-netcode.md` §5.3): the spawn message carries the `look`
  dictionary, a remote client builds the same body frozen, snapshots move it. A frozen (`static`) body
  is sent once like a sleeping one. A remote client's replica does not run `site_objects` entries itself.
- **Name label.** Props, derelicts and gates with `label` show the site `display_name` on a `Label3D`
  only while `PlayerState.knows_site(site key)`.
- **Visibility (Build 10).** Bodies replicate as before; the local map follows the tiers (`system-discovery.md`): a body of an unknown site is a contact within `contact_range_m`, hidden beyond it; hidden types show only after a scan.
- **Visibility (S12 placeholder, open point 17, superseded on the map by Build 10).** The objects physically exist and are drawn and targetable
  up close like asteroids, for every player, discovered or not. Discovery (§6) controls only the map
  marker, the name label and `discover_xp`, not whether the body is replicated. This breaks "the client
  never receives a hidden site" for site bodies: a client could tell a body is there before discovery.

Exploration locations (natural wonders, strange planet or moon, rogue body, spatial rift) are
location kinds. They give points on first landing and show a special marker after landing
(open, S10b: waits for the experience design). Built S10a: `LocationKind.exploration` keeps them
out of the arrival pick and the search-start hub; the system map shows one only after a visit;
finding its landmark is the `site_discovered` event with `discover_xp` (`system-exploration.md`).

---

## 7. Population

A system is **populated** when `hash(galaxy_seed, system_id)` is below its populated chance:

`populated_chance = lerp(populated_chance_min, populated_chance_max, f) × star_population_curve[star_type] × population_density(system)`

`population_density(system)` is 0–1 from the galaxy position (built S8, `SiteGenerator.density_at`):
the Voronoi band idea of `docs/ideas/galaxy-population-density.md`. `e` = cellular noise
(`FastNoiseLite`, `TYPE_CELLULAR`, `RETURN_DISTANCE2_SUB`, no fractal, seed `galaxy_seed`,
frequency `density_noise_frequency`) at the star's catalog position + 1, so `e` is 0 on a cell
edge. `band = 1 − smoothstep(0, density_band_width, e)`, `population_density = lerp(density_min,
density_max, band)`. People gather on the cell edges; the cell insides are thin. It is computed
when asked (80 000 samples take about 9 ms, against about 890 ms for the catalog), not cached.
The spiral arms are already denser because the catalog puts more stars there. Not built: the
occluded galaxy centre (a visibility matter) and the larger noise map that spreads factions.
It also scales the local population of every location (§5). The 2 to 5 percent is the first value of the base chance and is tuned in play (user: 95 percent of systems have no station is the intent; reach is small, see the idea).

`f` is a seeded value in 0–1 from the same hash. Built: `h = hash(str(galaxy_seed) + system_id + "/populated")`,
roll = low 16 bits / 65536, `f` = next 16 bits / 65536. A system with no station site is still a system:
asteroids, props and derelicts are allowed in any system. The start systems (§8) are populated
by force (rule 9, built S8: `is_populated` is true for the start system of §8). A common jump gate
system is also populated by force (S9, `system-sites_gate.md` §3 step 3). The player may later populate a system by building (§12).

---

## 8. Start systems

Built S8 (`SiteGenerator.start_system`, `find_start`). Details: `system-start_systems.md`.

- world_config `orchestrator.start_mode` picks the start: `"authored"` (default; `starting_system_id`
  and `start_location_id`, today `sol_start/planet_2`) or `"search"` (`start_difficulty` 0–1).
- The search scans the catalog (80 000 systems). It reads catalog data (position, star type)
  and seeded hashes only; reach uses the base jump range (`StarField.jump_range_for`). It never builds a system.
- Candidates are the systems the §7 roll makes populated. Score =
  `lerp(c, 1 − c, difficulty) + start_score_jitter × j`, `c` = the populated chance divided by its
  highest possible value, `j` = `hash(galaxy_seed + system_id + "/start")` low 16 bits / 65536.
  Difficulty 0 picks a likely-populated system (dense band, good star); a harder start picks a
  system with a lower chance. In score order, the first candidate with `start_reach_min` to
  `start_reach_max` reachable systems wins; if none, the best candidate.
- The start system is always populated (rule 9). In search mode it always has a hub: if
  generation gave no location a large station, the generated location with the highest local
  population gets `start_hub_site`, placed like any station (§5 step 4). The new-game location
  is the location with the hub, else the arrival. In authored mode the authored content holds
  the hub (`sol_start/planet_2`).
- A friend's join start is the friend's system (idea). Open: spread of several starts,
  security, factions in the choice, belt density in the catalog (§12).

---

## 9. Cruise

- The player picks a site. The autopilot flies there in cruise and brakes `cruise_brake_margin_m`
  before it (user: movement between sites is faster flight, not a warp).
- Cruise raises the speed limit and thrust by `cruise_speed_scale` and `cruise_thrust_scale`. The
  ship still flies by the thrusters of the unified input interface (rule 8). No teleport.
- Cruise ends at the destination, by the player, or by an interrupt. The interrupt rule (a hostile
  ship near, damage taken, both, or none) is open and must be settled (§12).
- Built (S7, 2026-12-15): `system-cruise.md` "As built". The player picks a known station site on the
  local map (CRUISE button). The server checks ownership and discovery. A hidden site cannot be a
  target. The interrupt hook (`request_cruise_interrupt`) exists; nothing emits it by default.

---

## 10. Spawns around a location

- What spawns around a location (traffic, patrols, pirate raids) depends on the location kind
  and the owner.
- Traffic uses `traffic` sites: paths that AI ships fly by thrust. Paths are set in the site.
- First scope for pirates (user): one placeholder raider ship plus a **pirate hideout** location
  kind. More ship roles come later with the Corsair kit.
- The raid spawn rules (cap, source systems) come from `docs/ideas/pirate-presence.md`.

First table (user, 2026-12-15: works for now, tuned later). Counts are data set in play.

| Location kind | Owner | Ships that spawn |
|---|---|---|
| `planet_orbit` | faction | Traffic on the traffic path (traders, haulers); patrol ships at the checkpoint |
| `planet_orbit` | none | A few unowned traders on a path |
| `moon_orbit` | faction | A few miners or haulers near the outposts |
| `belt` | faction | Miners at the mining rig; patrol at the checkpoint. No pirates (S6) |
| `belt` | none | Rare pirate raiders (today: 60 % chance of 3) |
| `deep_space` | none | None, apart from rare passing traffic |
| `wreck_field` | none | Scavengers; pirate raiders on the decoy signal (ambush) |
| `pirate_hideout` | pirate | Raiders at home; raids leave from here into nearby unsecured systems, capped (`pirate-presence.md`) |
| `jump_gate` | faction | Heavy traffic arriving and leaving; gate patrol |
| `ancient_gate` | none | None |
| exploration kinds | none | None |

**Built in slice S5 (2026-12-15, `LocationSpawner`).** Placeholders, tuned in play:

- Sites `content/sites/traffic_path` (category `traffic`, `population_driven`, not `owner_required`) and
  `content/sites/patrol_checkpoint` (`traffic`, `population_driven`, `owner_required`). The checkpoint has
  no entity yet (no scene, no turrets); it only anchors patrols.
- Site tables: `planet_orbit` and `belt` get a `traffic_path` and a `patrol_checkpoint` weight (curves on
  local population), appended after the other weights. In `belt` the traffic path stands in for the
  miners until a mining rig site exists. Generator step 6 drops them in unpopulated systems.
- **Path (placeholder for §12 point 9).** A loop of `params.waypoints` points on a circle of radius
  `params.footprint_m` around the site position, starting at the site's `heading_deg`. No RNG draw:
  the site position and heading come from the site RNG (§5 step 4, traffic pass).
- **Spawn.** `LocationSpawner.tables_of(def)` turns each traffic site into a `traffic` spawn entry
  (`system-locations.md` §4.4), placed after the spawn tables, so earlier spawn draws do not move.
  Ship count: `params.ships_curve` (local population to the average ships per site), floor plus 1 with
  probability frac, drawn on the location's spawn RNG. Faction: the site owner, else the location
  owner, else `params.default_faction` (the path has `independent`; the checkpoint has none, so a
  checkpoint with no owner spawns nothing). Ship class, variant and AI profile come from the site
  params. Placeholder: `axum-fighter-1` (`axum_fighter_scout` traders, `axum_fighter_patrol`
  patrols; `corvette_patrol` of the traffic spec has no model yet), AI profiles `trader` and `patrol`. Only the server spawns them; clients get them by
  snapshot. The location's `max_active_ships` and physics entity budgets stop the spawn.
- **Flight.** A path ship gets the route on its `AIController`; in IDLE it flies to each waypoint in
  turn (`system-ai_behavior.md` §5). A patrol ship has no route: it wanders around the checkpoint
  (`patrol.wander_radius`). Both fly by thrust only. Both profiles have empty `detection_groups`, and
  traffic ships are not in the `enemies` group: traffic is never hostile.
- The belt pirate entry (60 % chance of 3 raiders) applies to unowned belts only since S6 (below).
- **Superseded in part by traffic Build 5 (2026-12-17, `system-sites_traffic.md` "Built so far"):** ship
  class, variant and AI profile come from the site's `TrafficType` (`params.traffic_type`); routes run
  between stations, gates, entry points and resource sites with stops; patrols fly a loop with stops
  instead of the wander; the new `mining_lane` site carries industry traffic.

**Built in slice S6 (2026-12-15, pirates first scope; `system-pirates.md`).**

- Spawn-table entries get an optional `owner` condition (`system-locations.md` §4.4): `"none"` keeps
  the entry only in a location with no owner; a faction id keeps it only for that owner. Resolved in
  `LocationSpawner.tables_of` on the server and client from `LocationDefinition.faction`. The belt
  pirate entry has `owner: "none"`, so owned belts spawn no pirates.
- Optional `min_radius` (`ships` entries, m): ships spawn between `min_radius` and `radius` from the
  centre (a solid rock at the centre, `system-pirates.md`).
- Optional `at_site` (a site id): the entry's `center` becomes the position of the location's first
  site with that id (unchanged when there is none). Resolved in `tables_of`.
- `pirate_hideout` spawn table: entries per owner (`system-pirates.md` "Guards"). The `pirate` owner has one `ships` entry, `chance` 0.8, 4 raiders (`axum-fighter-1`,
  variant `axum_fighter_patrol`, AI profile `default`, faction `pirate`, the belt raider), radius
  800 m, `at_site: "pirate_outpost"`. They are in `enemies` and detect the `player` group, like the
  belt raiders. The `default` profile wanders around the spawn point (loiter) and engages a player
  ship in detection range. Thrust only. Raids out of the hideout are not built (`system-pirates.md`).

Rules:

- Traffic of a population-driven site scales with the local population. A hub location gets the most ships.
- Patrols exist only where the owner has a checkpoint.
- Only the pirate hideout and the wreck decoy create hostile ships on their own.
- Ships fly by thrust only (rule 8's physics-only rule); traffic follows `traffic` site paths.

---

## 11. Changes to other specs (same commit as the code)

| Spec | Change |
|---|---|
| `system-locations.md` §4.1, §4.6 (S2 done) | `kind` list: `station`, `site` and `arrival` kinds retired; new `deep_space` kind. Add `sites` and `is_arrival`. The `arrival` kind's `near_star` placement and 8 km distance move to `deep_space` |
| `system-locations.md` §4.4, §4.6 (S3 done for stations) | Kinds carry `site_table`. The `station` and `asteroids` spawn-table types move into sites. Today's `station` kind (one location per station) is removed; stations are sites of the planet and other kinds |
| `system-locations.md` §4.7 and Rules: sites | Rename Site Plane, Site Band, Free Site to Location Plane, Location Band, Free Location, so "site" has one meaning (done S11; hash keys `/site_angle/` and `/site_band/` kept unchanged: they feed seeded generation) |
| `system-stations.md` §13.5 (S3 done) | A `station` spawn entry becomes a station site |
| `core_spec.md` | Vocabulary entry for site |
| `docs/SYSTEMS.md` | Add this spec; metric names when built |

New `PerformanceMonitor` metric: `Sites.generate` (per location, not per site).

---

## 12. Open points

| # | Question | Notes |
|---|---|---|
| 1 | How is a site found: scan, approach, both | Decided 2026-12-16: both, in three tiers (contact, approach, scan). `system-discovery.md` |
| 2 | Cruise interrupt: stop on a hostile near, on damage, both, none | Closed for this spec series (user, 2026-12-17). Not decided and not done now. It lives in `docs/ideas/sub-location-cruise.md` as an idea to come back to. The hook stays, and nothing emits it by default |
| 4 | Station count per system: decided, it follows from local population and the planets (§5). Open: the curves and the planet-type factors, set in play | |
| 5 | Station construction: can a rival build in a location with a hub, or must it take over | `station-construction.md`; rule 3 is for generation only |
| 6 | Experience design | `discover_xp` waits for it; landing rewards and the exploration marker too (S10b, `system-exploration.md`) |
| 7 | Is belt density in the catalog | Needed for the start search (§8) |
| 8 | Which sites exist as content at first | `location-contents.md` lists all candidates |
| 9 | Traffic path placement | Placeholder (S5, §10): a loop around the site position, radius `footprint_m`, kept clear of stations by the step 4 traffic pass |
| 10 | Black market and exotic market sites | `economy.md`. S6 places a `black_market` marker site (prop) in the pirate hideout, with no behaviour |
| 11 | Population density map and reach of 3 to 6 systems built (S8, §7, §8, `system-galaxy_map.md` §11). Open: faction start spread, the occluded centre, how reach grows | `galaxy-population-density.md` |
| 12 | Ancient gates built S9 (`system-sites_ancient_gate.md`): 100 by a galaxy pass in unpopulated systems 12 000 apart; codes from ruins and gate visits, kept on `PlayerRecord.known_gate_codes`; the gate shows the code list. Open: the mysteries, gate models, saving | `jump-gates.md` |
| 14 | Lawlessness (security level) per system: how it is computed (galaxy position, noise, faction presence) | `multiplayer-start-systems.md` |
| 16 | Host view of hidden stations: the host's player draws the shared server world, so a hidden station's model is in it (maps hide it). Hide the model, or accept it | S4 |
| 15 | Common jump gates built S9 (`system-sites_gate.md`): 1 000 pairs, partner 1 700–4 000 galaxy units away (beyond the base jump range, 1 500), 2 s charge; gate systems populated by force. Gates do not fix all dead ends (143 of 6 023 served). Open: fuel or credit cost, gates for dead ends | `jump-gates.md` |
| 17 | Visibility of site entities (S12 placeholder, §6.1): every body is replicated and drawn whether discovered or not; discovery controls only the map marker, name label and `discover_xp`. Keep, or replicate an undiscovered body only within a sensor range, or hide it fully until found | Settled 2026-12-16: a body in plain view is a contact; name, kind and marker follow discovery (`system-discovery.md`). Not built beyond S12 |

## Never empty and busy (user, 2026-12-25)

- Every generated location has at least one field site (asteroid or debris field). On average it has 2 to 3. Belts have many more (asteroid fields: 7, up to 9).
- A wreck site (`derelict_ship`, `graveyard`, `frozen_wreck`) brings debris fields near it: `params.companions` {site id: count}.
- Populated places have much traffic: longer ship curves for trade lanes, mining lanes and checkpoints, and `local_traffic` (ships that cruise a loop; around a station where one exists, `params.around_station`).
- Data: `data/sites_config.tres` (`min_field_sites`, `field_sites`, `filler_site`, `companion_range_m`) and the site tables. Values are first guesses.
