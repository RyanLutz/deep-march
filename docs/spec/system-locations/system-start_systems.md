# Start Systems and Population Map
*Tier 3 — Starter spec for the sites system. Status: built S8 (2026-12-15): population density map, start search, start reach. Built 9a (2026-12-17): hub role, search as default, several starts. Built 9b (2026-12-17): authored test systems `test_hub` and `test_gates`, coverage check. Interview 2026-12-17: basic start only; difficulty levels are a later idea. Parent: `system-sites.md` (rules, resources, generation; §7 population, §8 start systems). Source: user design session 2026-12-15 (`docs/ideas/multiplayer-start-systems.md`, `docs/ideas/galaxy-population-density.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play.

## Scope

How the game picks a start system, and how population is spread over the galaxy.

## Decided

- **Several start systems apart (user, 2026-12-17).** The game picks a few start systems from the seed (about 3 to 6), spaced far apart. Each new player on a server is given one. When a start system is crowded, the next is used. A player who joins a friend starts in the friend's system. A single player gets the first. Count, spacing and the crowded limit are data. Built 9a (see Several starts).
- **The search is the default start (user, 2026-12-17)** for single and multiplayer. `sol_start` is kept only as an authored **test system**; no player starts there. Removing it is a later cleanup, once tests run on authored test systems or a fixed test seed (15 test files use it today). The search start hub has the market and repair role (`start_station_role`), built 9a.
- **Authored test systems (user, 2026-12-17).** A small set of hand-made systems and locations that tests use instead of a seed, so a test does not depend on what the seed generates. They contain location and site type tests. **Rule:** together they cover every location kind and every site type (and every flotsam entry); a check test fails when a kind, site type or flotsam entry has no test location, so adding one forces adding its test location. Ids and layout are in "Authored test systems (9b)" below.
- **Basic start only (user, 2026-12-17).** No start difficulty levels for now (`docs/ideas/multiplayer-start-systems.md`). Every start is a populated system with a hub and reach of 3 to 6. The `start_difficulty` setting and the harder score exist in the code from S8 but are not part of the spec until the idea is taken up.

- Start search by criteria, for single and multiplayer. Not a fixed list; authored systems such as `sol_start` may be candidates. A harder start is a different score.
- The search scans the catalog (80 000 systems) with catalog data and a seeded hash only. It never builds a system.
- Start systems are always populated. Other systems are populated at 2 to 5 percent, multiplied by star type and `population_density` (`system-sites.md` §7).
- A friend's join start is the friend's system.
- Reach (user, 2026-12-15): about 3 to 6 systems are reachable at the start (`system-galaxy_map.md` §11).

## Built (S8)

### Population density map

`SiteGenerator.density_at(galaxy_position, galaxy_seed)`: Voronoi bands from cellular noise; people gather on the cell edges (`system-sites.md` §7 has the formula; parameters in `SitesConfig`, Population density group). `population_density(system_id)` samples it at the catalog position. Computed when asked, not cached (80 000 samples: about 9 ms).

### Start mode

world_config `orchestrator`:

| Key | Meaning |
|---|---|
| `start_mode` | `"search"` (default since 9a): the search below. `"authored"`: `starting_system_id` and `start_location_id` (tests set it with `SiteGenerator.set_start_mode("authored")`) |
| `start_difficulty` | 0–1, search mode only. 0 = easiest |

`SiteGenerator.start_systems(galaxy_seed, count)` gives the start systems of the active mode and `start_system` the first (the search result is cached per seed and difficulty). `LocationManager` starts the new game there.

### Search (`SiteGenerator.find_start(galaxy_seed, difficulty)`)

1. Every catalog star whose §7 roll makes it populated is a candidate.
2. Score = `lerp(c, 1 − c, difficulty) + start_score_jitter × j`. `c` = populated chance / highest possible chance (`populated_chance_max × max(star_population_curve) × density_max`). `j` = `hash(galaxy_seed + system_id + "/start")` low 16 bits / 65536.
3. In score order (catalog order on a tie), the first candidate with `start_reach_min` to `start_reach_max` reachable systems (`can_reach` from it: within the base jump range, `GalaxyDataConfig.base_jump_range`; reach is symmetric) wins. If none passes, the best candidate.

### Start system content

- Rule 9: `is_populated` is true for every start system of the active mode, and for the authored `starting_system_id` (the test system stays populated in search mode).
- Search mode: if generation gave the start system no large station, the generated location with the highest local population (first on a tie) gets `SitesConfig.start_hub_site`, placed like a station (`system-sites.md` §5 step 4) on the location's own stream (`hash(galaxy_seed + location id + "/start_hub")`). The new-game location is the location with the hub, else the arrival.
- **Hub role (9a).** In a search start system the first large station of the start location gets the role `start_station_role` (world_config orchestrator, `trade_hub`: market, repair, refuel), set as `first_role` on its station entry by `LocationSpawner.tables_of` (`SiteGenerator.start_hub_role`). Server and client derive it the same way.
- Authored mode: the authored content holds the hub (`sol_start/planet_2`).

### Several starts (9a)

`SiteGenerator.start_systems(galaxy_seed, count)`: the same score order as the search; a candidate is taken when it is at least `start_min_spacing` from the starts taken and its reach is in range, until `count` are taken (the first falls back to the best candidate). Data in `SitesConfig` (Start search): `start_count` (4), `start_min_spacing` (30000 galaxy units), `start_crowded_limit` (4 players). Deterministic; the first start equals `find_start`. Every start is populated and gets a hub; no ancient gate is placed in a start system. Authored mode has one start.

`SiteGenerator.assign_start(galaxy_seed, players)`: the first start with fewer than `start_crowded_limit` players (`players` = system id to count); all crowded: the least crowded. Server only: `LocationManager._assigned_start` counts the players by ship location. It is used when a peer joins a server that has no host ship (dedicated). A peer that joins a host still appears in the host's location (the friend's system, unchanged); a single player starts in the first. No new signals. Saved state: none (a start is chosen once at join; the register rows for player position cover it).

### Check

`test/StartSearchCheck.tscn` (headless; 9a adds: start count 3 to 6, spacing, reach, determinism, hub role per start, crowded fallback, authored mode): search deterministic and timed, the start system populated with a hub, harder difficulty gives a lower chance, start reach in range, reach symmetric over 500 random pairs, density in range and not flat.

## Authored test systems (9b)

Content data only, under `content/systems/<id>/system.tres` (`SystemData`) and `content/locations/<folder>/location.tres`. An authored location replaces a generated one with the same id (`system-locations.md` §5.2); a location with a new id is added. The test locations are all authored, so none depends on the seed. A generated extra (a moon rolls at chance 0.3, a belt count 1 to 3) can exist beside them with random sites; no test reads it.

**Flags (`SystemData`).**

| Field | Meaning |
|---|---|
| `test_only` | Test system. It takes no catalog star (`StarField` does not claim one), so it is not a destination: not on the galaxy map, not in the start search, not in the gate pass, and the catalog and every golden stay as they are. Its record is the temporary one of `StarField.record_for` (position from `galaxy_position`, star type of its first star). Reached by id (tests, gates) only |
| `populated` | The system counts as populated (`SiteGenerator.is_populated`), like the authored start |
| `jump_gate_partner` | System id of the other end of this system's common gate. Both systems name each other |
| `ancient_gate` | The system holds an ancient gate. Its code is the glyph code of `galaxy_position` (`system-sites_ancient_gate.md` §4) |

**GateNetwork and authored systems.** The galaxy pass stays as it is: seeded, catalog only, and the same counts. After it, the authored systems with `jump_gate_partner` or `ancient_gate` are kept in their own tables, read by `partner_of`, `has_gate`, `code_of`, `system_of_code` and `mystery_of`. `pairs()` and `ancient_systems()` stay the galaxy pass (GateCheck counts keep), and `ruin_code` picks from the generated gates only. So a test pairing does not depend on the seed and does not take a place in the generated count. An authored gate site gets its code and mystery like a generated one (`LocationDirectory` fills `gives_gate_code` and `gives_mystery` params for authored sites).

**Fixed wreck rolls.** A wreck site may set `params.force_wreck` `{tech: id, trap: bool}` to fix the seeded technology and trap rolls (authored test sites only).

**`test_hub`** (populated, `test_only`, yellow dwarf; arrival `test_hub/planet_1`):

| Location id | Kind | Sites and purpose |
|---|---|---|
| `planet_1` | planet_orbit | populated terrestrial orbit, faction independent, local population 0.8: `hub_station`, `outpost`, `traffic_path`, `patrol_checkpoint`, `mining_lane`, `dead_satellite` |
| `moon_1` | moon_orbit | `asteroid_field`, `ice_pocket`, `outpost` |
| `planet_2` | planet_orbit (gas giant) | `gas_cloud`, `asteroid_field` |
| `deep_space_1` | deep_space | `asteroid_field`, `debris_field`, `ancient_ruin` (collapsed gate, gives the code of the ancient gate) |
| `belt_1` | belt | `asteroid_field`, `very_large_asteroid`, `ice_pocket`, `debris_field`; flotsam table of the kind |
| `belt_2` | belt | wreck field: `graveyard`, `derelict_ship` with a fixed technology, `derelict_ship` with a fixed trap, `dead_satellite` |
| `belt_3` | belt | props: `black_market`, `ancient_mystery` |
| `hideout_1` | pirate_hideout | `pirate_outpost`, `black_market`, `minefield`, `asteroid_field`, `graveyard` |
| `minefield_1` | deep_space | `minefield` |
| `radiation_1` | deep_space | `radiation_zone` |
| `strange_3` | strange_planet | `strange_planet_landmark`, `ice_pocket`, `crystal_field`, `crystal_spire`, `crystal_labyrinth`, `leviathan_ribs`, `mote_veil` |
| `rogue_4` | rogue_body | `rogue_body_landmark`, `debris_field`, `frozen_wreck`, `ice_shard_field` |
| `wonder_1` | natural_wonder | `natural_wonder_landmark`, `asteroid_field` |
| `rift_1` | spatial_rift | `spatial_rift_landmark`, `radiation_zone` |
| `site_1` | site | no sites (generic kind) |
| `jump_gate_1` | jump_gate | `jump_gate_structure`, `patrol_checkpoint`, `traffic_path`, `outpost` (partner: `test_gates`) |
| `ancient_gate_1` | ancient_gate | `ancient_gate_structure`, `ancient_mystery`, `debris_field` |

**`test_gates`** (not populated, `test_only`): `jump_gate_1` (jump_gate, partner `test_hub`) and `ancient_gate_1` (ancient_gate). A gate needs a partner, and an ancient gate needs its own system (its code is its position), so the two ancient gates are one in each system and the common pair is one gate in each. This is a change from the first coverage list (both ancient gates in the second system).

**Coverage rule (`test/TestSystemCoverageCheck.tscn`).** Every id in `content/location_kinds/*` has a location of the test systems with that kind. Every id in `content/sites/*` is in the `sites` of a test location. Every id in `content/flotsam/*` is in the flotsam table of the kind of a test location, or is the `drop_flotsam` of a traffic type used by a traffic site of a test location. Exceptions are listed in `data/test_systems.tres` (`TestSystemsConfig.exceptions`: kind, site or flotsam id, with a reason); today none. The check also builds every test location (spawn tables, sites, traffic, hazard zones, site entities) without a script error.

**Galaxy position (2026-12-24).** `test_hub` and `test_gates` are inside the galactic disc (about 34 000 and 28 000 from the centre), so the galaxy shows in their sky as in a normal system. Before, they were outside the disc and the sky had almost no stars.

**Start override (command line).** To play in a test system by hand: `--start <authored system id>` (after `--`), for example `--start test_hub` or `--start test_gates`, and optional `--start-location <location id>`. `SiteGenerator.config()` reads `OS.get_cmdline_user_args()` once: it sets `start_mode` "authored", `starting_system_id` and `start_location_id`. Default location: the one holding a `hub_station` site (`test_hub/planet_1`), else the arrival. An unknown id logs an error and the normal start stays. With the flag, `SiteGenerator.manual_start` is true and `PlayerState.knows_location` lists every location of a `test_only` system as known (no pips needed), so the system map reaches all of them. Warps, discovery inside locations, escorts and docking work as in any start; both common gate ends and both ancient gates work as in play (a gate must still be found by approach; the ancient code comes from the `ancient_ruin` in `deep_space_1`). Checks do not use the flag, so they are unchanged. Live test: `test/StartOverrideLiveTest.tscn`.

**Tests (9b).** Moved onto `test_hub` (base location `test_hub/planet_1`): DerelictCheck (war rate on `test_gates`, which has no hideout), HazardCheck, DiscoveryCheck, NaturalResourceCheck, FlotsamCheck, SiteStateCheck, TrafficCheck, CruiseCheck. Still on `sol_start`, by need: the golden and seed checks (LocationKindCheck, LocationSeedCheck, SiteGenCheck, BackdropCheck, StartSearchCheck: they use the authored start as a catalog-claiming sample), tests that boot Main in authored mode (DockingLiveTest, EconomyLiveTest, StationViewLiveTest, GroupMoveLiveTest, LocationWarpTest, InstanceIsolationTest, HostedSessionTest, StressTest: they rely on the `sol_start/planet_2` station and `starting_system_id`), DockingCheck, StationEntityCheck and StationGenerationCheck (`sol_start/planet_1`), and the gate checks (GateCheck, AncientGateCheck use `sol_start` only as the sample non-gate system). Built and checked: `test/TestSystemCoverageCheck.tscn`.

## Not built yet (to build, in this order)

1. Move the tests that still need `sol_start` (see 9b, Tests) onto `test_hub` (or a fixed test seed): docking, station view, the Main-booting live tests, golden and seed checks, start search. Until then, tests that boot Main call `SiteGenerator.set_start_mode("authored")`.
2. Remove `sol_start` as a cleanup.
3. A real friend join (a joiner picks a friend by name). Today a joiner goes to the host.

## Open (to flesh out)

- Criteria not built: security / lawlessness (`system-sites.md` §12, point 14), factions in the start choice.
- Whether belt density is in the catalog.
- How reach grows (better ships, fuel, gates), and stars that reach no other star (7.5 percent of the catalog with the base range 1 500).
- The occluded galaxy centre and the faction spread noise map (`galaxy-population-density.md`).
