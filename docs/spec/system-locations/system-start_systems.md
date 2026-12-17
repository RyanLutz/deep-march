# Start Systems and Population Map
*Tier 3 — Starter spec for the sites system. Status: built S8 (2026-12-15): population density map, start search, start reach. Built 9a (2026-12-17): hub role, search as default, several starts. Interview 2026-12-17: basic start only; difficulty levels are a later idea. Parent: `system-sites.md` (rules, resources, generation; §7 population, §8 start systems). Source: user design session 2026-12-15 (`docs/ideas/multiplayer-start-systems.md`, `docs/ideas/galaxy-population-density.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play.

## Scope

How the game picks a start system, and how population is spread over the galaxy.

## Decided

- **Several start systems apart (user, 2026-12-17).** The game picks a few start systems from the seed (about 3 to 6), spaced far apart. Each new player on a server is given one. When a start system is crowded, the next is used. A player who joins a friend starts in the friend's system. A single player gets the first. Count, spacing and the crowded limit are data. Built 9a (see Several starts).
- **The search is the default start (user, 2026-12-17)** for single and multiplayer. `sol_start` is kept only as an authored **test system**; no player starts there. Removing it is a later cleanup, once tests run on authored test systems or a fixed test seed (15 test files use it today). The search start hub has the market and repair role (`start_station_role`), built 9a.
- **Authored test systems (user, 2026-12-17).** A small set of hand-made systems and locations that tests use instead of a seed, so a test does not depend on what the seed generates. They contain location and site type tests. **Rule:** together they cover every location kind and every site type; a check test fails when a kind or site type has no test location, so adding one forces adding its test location. Coverage list (Claude's, to confirm): a planet orbit with a hub, traffic and a patrol; a moon orbit; a deep space location; a belt with asteroid clusters, a very large asteroid and an ice pocket; a wreck field with a graveyard, a technology wreck and a trapped wreck; a pirate hideout; a location with each prop and a flotsam table; hazard locations (minefield, radiation zone, gas cloud); the four exploration kinds; a common gate; an ancient gate. A gate needs a partner, so the gates are in a second small test system (a common pair and two ancient gates).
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

## Not built yet (to build, in this order)

1. The authored test systems, then move the 15 tests off `sol_start`. (Until then, tests that boot Main call `SiteGenerator.set_start_mode("authored")`.)
2. Remove `sol_start` as a cleanup.
3. A real friend join (a joiner picks a friend by name). Today a joiner goes to the host.

## Open (to flesh out)

- Criteria not built: security / lawlessness (`system-sites.md` §12, point 14), factions in the start choice.
- Whether belt density is in the catalog.
- How reach grows (better ships, fuel, gates), and stars that reach no other star (7.5 percent of the catalog with the base range 1 500).
- The occluded galaxy centre and the faction spread noise map (`galaxy-population-density.md`).
