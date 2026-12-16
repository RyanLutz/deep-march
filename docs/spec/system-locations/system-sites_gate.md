# Gate Sites
*Tier 3 — Spec for the sites system. Status: built (S9, 2026-12-15, placeholder content). Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/jump-gates.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## 1. Scope

Gates between systems. Two kinds, both location kinds (`system-sites.md` §5.1): the common `jump_gate` and the very rare `ancient_gate`. Plus the ancient ruin that gives codes. Category `gate` for the gate sites.

## 2. Decided (user, 2026-12-15)

| | Common jump gate | Ancient gate |
|---|---|---|
| Count | About 2 000 (about 1 000 pairs) | About 100 |
| Link | A pair: each gate has one partner | A network: any ancient gate leads to every gate whose code the player knows |
| People | Populated system: patrol checkpoint (owned), traffic path, a small outpost, a little debris; no hub | None (natural only). Hidden mysteries (open) |
| Range | Further than the normal jump range; faster and cheaper than a jump | Far across the galaxy |
| Access | Free | Access codes |

- Placement is a galaxy-level pass, not a per-system chance.
- Codes: a code unlocks one destination gate for good. Activating a gate shows the list of discovered codes; the player picks one, never types one. Visiting a gate gives its code. A code alone is enough to travel there. Each ancient ruin points to one gate, fixed by the generator.
- Ancient ruins: a rare natural site in normal locations with `any_of` local population ≤ 0.1 or lawlessness ≥ 0.5.

## 3. Galaxy pass (`gameplay/world/GateNetwork.gd`)

Built once per galaxy seed, in memory, from the catalog (80 000 systems) and seeded hashes only; it never builds a system. Measured 2026-12-15: about 100 ms (seed 8675309: 1 000 pairs, 100 ancient gates). Data: `GatesConfig` (`data/gates_config.tres`, `SitesConfig.gates`).

1. **Pool.** For every catalog system, the §7 populated roll and chance (`SiteGenerator._roll_chance`). A system with `roll < chance × pool_ratio_max` (4) enters the pool, ranked by `roll / chance` (ties: catalog index). Naturally populated systems (ratio < 1) rank first.
2. **Pairs.** In rank order, a free system pairs with the best-ranked free pool system whose galaxy distance is in `pair_distance_min`..`pair_distance_max` (1 700..4 000; the min must stay above `GalaxyDataConfig.base_jump_range`, 1 500, so a gate always jumps further than a normal jump; `GateCheck` fails otherwise). A system with no such partner stays without a gate. Stops at `jump_gate_pairs` (1 000). Lookup by an XZ grid of cell `pair_distance_max`.
3. **Populated by force.** A common gate system is populated (`SiteGenerator.is_populated`, like rule 9 for the start system). Reason: the natural roll makes only 1 004 of 80 000 systems populated, too few for 2 000 gates. Measured: 910 of the 2 000 gate systems are naturally populated; populated systems go from 1 004 to about 2 090 (2.6 percent, inside the user's 2 to 5 percent). Deviation, `docs/decisions_log.md` 2026-12-15.
4. **Ancient gates.** Seeded draws (`hash(galaxy_seed + "/ancient_gates")`) of catalog indices; a system is taken when it is naturally unpopulated, not a common gate system, not the start system, and at least `ancient_min_separation` (12 000) from every taken ancient gate. Stops at `ancient_gates` (100) or `ancient_tries` (20 000).

**Location.** A gate kind has `LocationKind.galaxy_pass` (`jump_gate` / `ancient_gate`; `none` for every other kind). Placement `random` on the kind's own RNG, so no other location moves; the kind generates only in the systems the pass picked. `jump_gate`: order 60, 20–60 km from the star, population factor 0.5, entry ring 3 km. `ancient_gate`: order 61, 40–90 km, population factor 0 (no owner, no population-driven site), entry ring 3 km. A gate location is never picked as the arrival (`pick_arrival` skips `galaxy_pass` kinds), so a gate system keeps its arrival. Golden (`LocationKindCheck`): only gate systems change (of the 21 golden systems, `sys_00016` is a common gate system: one new location, and its locations get the system owner because it is populated by force).

## 4. Sites and codes

| Site | Category | Where | Notes |
|---|---|---|---|
| `jump_gate_structure` | gate | `jump_gate`, count 1, at the centre (`params.at_center`) | `owner_required`: the location owner. Visible to the owner's allies (S4 rule) |
| `ancient_gate_structure` | gate | `ancient_gate`, count 1, at the centre | No owner: hidden until discovered. `params.gives_gate_code = "self"` |
| `ancient_ruin` | derelict | `planet_orbit`, `moon_orbit`, `belt`, `deep_space`: `base_count` 0.01, max 1, `any_of` local population ≤ 0.1 or lawlessness ≥ 0.5 | `params.gives_gate_code = "ruin"`. `discover_xp` 50 |

`jump_gate` also has: `patrol_checkpoint`, `traffic_path`, `outpost` (flat curves 1, max 1), `debris_field` 0.3, `container_prop` 0.1. `ancient_gate`: `debris_field` 0.5.

- **Own stream.** `SiteWeight.own_stream` (S9): the weight rolls and places on `hash(galaxy_seed + location id + "/sites/" + site id)` after the other sites and is appended. The ruin uses it, so adding it changed no existing site or key.
- **Code format.** 8 hex digits `XXXX-XXXX` from `hash(galaxy_seed + system id + "/gate_code/" + salt)`; salt grows on a clash, so codes are unique. `GateNetwork.code_of` / `system_of_code`.
- **Code fixed per ruin.** A generated site with `gives_gate_code` gets `params.gate_code`: `"self"` the gate's own code; `"ruin"` the code of ancient gate `posmod(hash(galaxy_seed + location id + "/ruin/" + site index), count)`.
- **Learning.** When the server discovers a site (S4, by approach) whose entry has `params.gate_code`, the code goes into `PlayerRecord.known_gate_codes` (code → true, never removed; in memory until PlayerRecord is saved) and `PlayerState.client_set_gate_codes` sends the full list to that peer; the list is also sent on every location entry. So visiting an ancient gate gives its code.
- **System map.** A `jump_gate` location is always listed (public, in use). An `ancient_gate` location is listed once its code is known (`PlayerState.knows_location`).

## 5. Use (server authoritative)

Client: `GameEventBus.request_gate_jump(code)` ("" for a common gate). `RequestRouter.gate_jump_check` refuses (`warp_request_rejected` reason) unless: the sender has a controlled ship in space with no warp active (`no_ship`, `busy`); its location is a gate kind with a gate site (`no_gate`); the gate site is visible to the player (`gate_unknown`: hidden gates cannot be used); the ship is within `use_radius_m` (4 000 m) of the gate site (`gate_too_far`); for an ancient gate, the code is in `known_gate_codes` (`code_unknown`) and names another system (`same_location`). Target: the partner system's gate location, or the gate location of the code's system. Then `gate_jump_requested(peer_id, ship, location_id)` → `LocationManager`, which runs the interstellar jump flow (`system-warp_transition.md` §2.4, §2.5) with two changes: no jump range or arrival rule, and the charge is `jump_gate_charge_sec` (2 s) or `ancient_gate_charge_sec` (3 s) instead of the distance charge (4–10 s). Arrival is the normal fold arrival at the destination gate location's entry ring (3 km from the gate) and the thrust brake; nothing is placed except the spawn of the arriving ships.

Cost: the drive drains `charge_energy_rate` only while charging, so the shorter charge is the cheaper jump. Fuel and credits: open.

## 6. UI (placeholder, `LocalMapView`)

- Known gate and code sites of the shown location draw as a ring marker with the site name.
- Placeholder model (S12, `system-sites.md` §6.1): each gate site has a frozen torus ring standing upright at the site (outer radius 300 m, tube 40 m; jump gate steel grey, ancient gate dark teal), trimesh collision, facing the site heading. Ships at Y = 0 pass through the hole. No interact: the jump is still the local map button.
- A button at the top right while the shown location's gate site is known: common gate `GATE JUMP → <partner system id>`; ancient gate `ANCIENT GATE · n CODES`. Beyond `use_radius_m` it is disabled and shows the distance.
- Ancient gate: the button opens the list of known codes (code and system id), except the gate's own; a row sends `request_gate_jump(code)`. No codes: one disabled row `NO ACCESS CODES`.
- The galaxy map does not show gates (minimum scope).

## 7. Dead ends

Measured (`GateCheck`, seed 8675309, base jump range 1 500, 2026-12-16): 6 023 of 80 000 systems (7.5 %) reach no other star; 143 of them (2.4 % of the dead ends) hold a gate. Gates do not fix all dead ends, and they do not need to: stars out of reach are by design until the player has a better ship or ship systems (user, 2026-12-16). Whether gates should target dead ends is open.

## 8. Open

- Cost of the common jump beyond the shorter charge (fuel, credits).
- Gate models (placeholder ring, S12) and the in-world interact (today: a local map button and a marker).
- What the ancient mysteries are (events, lore). What a ruin does when its gate is already known.
- Galaxy map: gates as extra links; reach counts with gates.
- Gates for dead ends (§7).
