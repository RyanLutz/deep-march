# Common Jump Gates
*Tier 3 — Spec for the sites system. Status: built in S9 (2026-12-15, placeholder content); decisions added 2026-12-17 (user interview), not built. Parent: `system-sites.md`. Sibling: `system-sites_ancient_gate.md` (ancient gates, ruins, codes). Source: `docs/ideas/jump-gates.md`.*

Rules of the parent spec apply here: sites are hidden until found (§6), population-driven sites follow local population (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play.

## 1. Scope

The common `jump_gate` location kind: a gate in a populated system that is one of a pair. Category `gate` for the gate site. Ancient gates are in `system-sites_ancient_gate.md`.

## 2. Decided (user, 2026-12-15)

- About 2 000 gates, about 1 000 pairs. Each gate has one partner.
- A gate jumps further than the normal jump range, and is faster and cheaper than a jump.
- The gate system is populated: patrol checkpoint (owned), traffic path, a small outpost, a little debris; no hub.
- Placement is a galaxy-level pass, not a per-system chance.

## 3. Decisions (user, 2026-12-17)

- **Toll.** A gate can cost a credit toll. The toll is **per gate**, set in its data, rolled from the seed: some gates have a toll and some do not, whoever owns them. The amount is data, and may rise with the distance of the pair. A jump the player cannot pay for does not start. The normal jump remains.
- **Way in: fly through.** The ring is the real way in. A prompt shows whenever the ship is near the gate. It names the destination and the toll, if any. Flying through the hole while the prompt is up counts as yes. Flying past the ring without going through does nothing. After the jump the ship arrives at the partner gate and flies out through its ring. Escorts do the same.
- **Dock key.** Near a gate, the docking key flies the ship through for you (auto fly through).
- **Auto pay.** A setting pays the toll without a prompt. If the player has not enough credits, there is no jump.
- **Local map.** The map button is only a shortcut: it flies the ship to the gate, then asks.
- **Galaxy map.** Once a gate is found, a line from this system to the partner system shows on the galaxy map, and the partner counts as reachable through the gate. The line can be picked as a destination; picking it tells the player to go to the gate. Before the gate is found, nothing shows.
- Dead ends: stars out of reach are by design (user, 2026-12-16); gates are not placed to fix them (§9).

## 4. Galaxy pass (`gameplay/world/GateNetwork.gd`, built S9)

Built once per galaxy seed, in memory, from the catalog (80 000 systems) and seeded hashes only; it never builds a system. Measured 2026-12-15: about 100 ms (seed 8675309: 1 000 pairs, 100 ancient gates). Data: `GatesConfig` (`data/gates_config.tres`, `SitesConfig.gates`).

1. **Pool.** For every catalog system, the §7 populated roll and chance (`SiteGenerator._roll_chance`). A system with `roll < chance × pool_ratio_max` (4) enters the pool, ranked by `roll / chance` (ties: catalog index). Naturally populated systems (ratio < 1) rank first.
2. **Pairs.** In rank order, a free system pairs with the best-ranked free pool system whose galaxy distance is in `pair_distance_min`..`pair_distance_max` (1 700..4 000; the min must stay above `GalaxyDataConfig.base_jump_range`, 1 500, so a gate always jumps further than a normal jump; `GateCheck` fails otherwise). A system with no such partner stays without a gate. Stops at `jump_gate_pairs` (1 000). Lookup by an XZ grid of cell `pair_distance_max`.
3. **Populated by force.** A common gate system is populated (`SiteGenerator.is_populated`, like rule 9 for the start system). Reason: the natural roll makes only 1 004 of 80 000 systems populated, too few for 2 000 gates. Measured: 910 of the 2 000 gate systems are naturally populated; populated systems go from 1 004 to about 2 090 (2.6 percent, inside the user's 2 to 5 percent). Deviation, `docs/decisions_log.md` 2026-12-15.

**Location.** The `jump_gate` kind has `LocationKind.galaxy_pass = jump_gate`: placement `random` on the kind's own RNG, so no other location moves; it generates only in the systems the pass picked. Order 60, 20–60 km from the star, population factor 0.5, entry ring 3 km. A gate location is never picked as the arrival (`pick_arrival` skips `galaxy_pass` kinds), so a gate system keeps its arrival. Golden (`LocationKindCheck`): only gate systems change (of the 21 golden systems, `sys_00016` is a common gate system: one new location, and its locations get the system owner because it is populated by force).

## 5. Sites

| Site | Category | Where | Notes |
|---|---|---|---|
| `jump_gate_structure` | gate | `jump_gate`, count 1, at the centre (`params.at_center`) | `owner_required`: the location owner. Visible to the owner's allies (S4 rule) |

`jump_gate` also has: `patrol_checkpoint`, `traffic_path`, `outpost` (flat curves 1, max 1), `debris_field` 0.3, `container_prop` 0.1 (to become flotsam, `system-sites_flotsam.md`). Placeholder model (S12): a frozen torus ring standing upright at the site (outer radius 300 m, tube 40 m, steel grey), trimesh collision, facing the site heading. Ships at Y = 0 pass through the hole.

## 6. Use (server authoritative, built S9 as a local map button)

Client: `GameEventBus.request_gate_jump("")`. `RequestRouter.gate_jump_check` refuses (`warp_request_rejected` reason) unless: the sender has a controlled ship in space with no warp active (`no_ship`, `busy`); its location is a gate kind with a gate site (`no_gate`); the gate site is visible to the player (`gate_unknown`); the ship is within `use_radius_m` (4 000 m) of the gate site (`gate_too_far`). Target: the partner system's gate location. Then `gate_jump_requested(peer_id, ship, location_id)` goes to `LocationManager`, which runs the interstellar jump flow (`system-warp_transition.md` §2.4, §2.5) with two changes: no jump range or arrival rule, and the charge is `jump_gate_charge_sec` (2 s) instead of the distance charge (4–10 s). Arrival is the normal fold arrival at the partner gate location's entry ring (3 km from the gate) and the thrust brake; nothing is placed except the spawn of the arriving ships.

Cost today: the drive drains `charge_energy_rate` only while charging, so the shorter charge is the cheaper jump. The credit toll (§3) is not built.

## 7. UI (placeholder, `LocalMapView`)

Known gate sites of the shown location draw as a ring marker with the site name. A button at the top right while the shown location's gate site is known: `GATE JUMP → <partner system id>`. Beyond `use_radius_m` it is disabled and shows the distance. The galaxy map does not show gates yet (§3 decides it should).

## 8. Not built yet (to build, in this order)

1. Toll per gate (data, seeded roll), credit payment, the auto-pay setting, no jump without funds.
2. The ring as the way in: the near prompt, fly-through trigger, escorts, the docking key auto fly-through.
3. The galaxy map link line and a gate destination.
4. The gate scene to replace the placeholder ring.

## 9. Dead ends

Measured (`GateCheck`, seed 8675309, base jump range 1 500, 2026-12-16): 6 023 of 80 000 systems (7.5 %) reach no other star; 143 of them (2.4 % of the dead ends) hold a gate. Gates do not fix all dead ends, and they do not need to: stars out of reach are by design until the player has a better ship or ship systems (user, 2026-12-16).

## 10. Open

- Toll amounts and the share of gates with a toll; who receives it.
- Whether a toll buys faction standing, and what an attacker at the gate does.
- Gate model and prompt design (`UITokens`).
- Whether a hostile or pirate-held gate can be closed.
- Routing on the galaxy map: whether reach counts gates for planning only or also for the route line.
