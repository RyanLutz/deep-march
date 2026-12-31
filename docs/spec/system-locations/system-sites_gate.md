# Common Jump Gates
*Tier 3 — Spec for the sites system. Status: built in S9 (2026-12-15, placeholder content); decisions of 2026-12-17 (user interview) built in Build Step 7 (2026-12-17: toll, fly-through, auto-pay, escorts, galaxy links); gate scene not built. Parent: `system-sites.md`. Sibling: `system-sites_ancient_gate.md` (ancient gates, ruins, codes). Source: `docs/ideas/jump-gates.md`.*

Rules of the parent spec apply here: sites are hidden until found (§6), population-driven sites follow local population (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play.

## Gate keeper (user, 2026-12-31, not built)

The Civic Transit Union keeps the jump gates. It guards each gate, unless the location is a pirate location
(`system-factions/faction-civic_transit_union.md`). Today the location owner holds the gate.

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
- **Toll payment (user, 2026-12-17).** Auto pay is always on; there is no setting and no confirmation. Flying through a toll gate pays the toll. With not enough credits there is no jump (no money, no go). When the ship comes near the gate, the toast that tells the player to fly through also shows the toll.
- **Toll amount.** The toll is based on distance. Later the faction standing is factored in with the distance (idea, not built).
- **Local map.** The map button is only a shortcut: it flies the ship to the gate, then asks.
- **Galaxy map.** Once a gate is found, a line from this system to the partner system shows on the galaxy map, and the partner counts as reachable through the gate. The line can be picked as a destination; picking it tells the player to go to the gate. Before the gate is found, nothing shows.
- Dead ends: stars out of reach are by design (user, 2026-12-16); gates are not placed to fix them (§9).

**Agent decisions (Step 7, 2026-12-17; the spec was silent; open for the user, §10):**
- One toll per gate jump. The escorts that pass with the player pay nothing more.
- The toll is a credit sink (`gate_toll`, `system-economy.md` §6.3). Nobody receives it yet. A faction receiving it is a low priority idea (`docs/ideas/jump-gates.md`).
- Share and amount: `toll_share` 0.5 of the common gates; toll = `toll_base_cr` 50 + `toll_per_unit_cr` 0.05 × pair distance (about 135 to 250 credits; start credits 2 000). Data: `GatesConfig`.
- Auto pay is always on (user, 2026-12-17): no setting, no confirmation. Short funds stop the jump.
- "Found" for the galaxy map: the player discovered the gate site, or entered the gate location while the gate is visible to them (an allied owner).

**Saved state:** found gates, `system-saving.md` §3.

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

`jump_gate` also has: `patrol_checkpoint`, `traffic_path`, `outpost` (flat curves 1, max 1), `debris_field` 0.3, a container as flotsam (`system-sites_flotsam.md`). Placeholder model (S12): a frozen torus ring standing upright at the site (outer radius 300 m, tube 40 m, steel grey), trimesh collision, facing the site heading. Ships at Y = 0 pass through the hole.

## 6. Use (server authoritative; built S9, way in rebuilt in Step 7)

**Checks.** `RequestRouter.gate_jump_check` refuses (`warp_request_rejected` reason) unless: the sender has a controlled ship in space with no warp active (`no_ship`, `busy`); its location is a gate kind with a gate site (`no_gate`); the gate site is visible to the player (`gate_unknown`); the ship is within `use_radius_m` (4 000 m) of the gate site (`gate_too_far`). Target: the partner system's gate location. A common gate whose toll (`GateNetwork.toll_of`) is more than the player's wallet refuses with `no_credits`: no warp, no charge, the HUD shows `WARP REJECTED: NOT ENOUGH CREDITS FOR THE TOLL`.

**Ring.** `GateNetwork.ring_of(def)`: the gate site position, the hole axis (site heading; the torus faces local +Z) and the hole radius (`entity.inner_m`, 240 m: the emitter tips of the ring).

**Fly-through (the way in).** Server, each physics frame (`RequestRouter._physics_process`): for each player's controlled ship in a common gate location whose gate is visible to the player, the signed distance to the ring plane and the distance from the axis. When the sign changes and the distance from the axis is within the hole, the crossing starts the jump (`gate_jump_requested`). A ship that passes outside the hole does nothing. Only the controlled ship triggers it.

**Auto fly-through.** `request_gate_jump("")` at a common gate (dock key, or the map button inside `use_radius_m`) passes the same checks and the funds check, then sends `request_gate_pass(ship_id, [approach, exit])` on the ship's bus: `approach` = `pass_approach_m` (2 500 m) in front of the ring on its axis, on the ship's side; `exit` = `pass_exit_m` (1 000 m) past it. `AIPilot` flies it as a leader path (no braking at the approach point) at `min(cruise speed, pass_speed_mps)` (120 m/s), thrust only. Like a dock goal, a pilot command without thrust does not cancel it (`Session`); pilot thrust does (N-20). The crossing then starts the jump; the jump request ends the pass order. Ancient gates use the same ring, fly-through and dock key with a chosen code instead of a partner and no toll (Step 8, `system-sites_ancient_gate.md` §5).

**Jump.** `LocationManager` runs the interstellar jump flow (`system-warp_transition.md` §2.4, §2.5) with these changes: no jump range or arrival rule; the charge is `jump_gate_charge_sec` (2 s); the toll is taken from the wallet when the jump is accepted (one toll for the fleet; given back if the charge ends without a jump); the travel heading is the ring axis in the direction the ship crossed, so the lead keeps its heading and the escorts form up on the far side of the ring. Escorts within `escort_warp_radius` fly to their warp slots by thrust and jump with the lead (§2.5); nothing is placed.

**Arrival.** At the partner gate location, `pass_exit_m` past the partner ring on its axis, facing out along it, at the fleet exit speed; then the thrust brake (§5 of the warp spec). Only the spawn of the arriving ships is placed. Other arrivals at a gate location (an in-system warp) use the entry ring as before.

Cost: the toll, and the drive drains `charge_energy_rate` only while charging, so the shorter charge is the cheaper jump.

## 7. UI (placeholder; `UITokens` only)

- **Near prompt** (`DockPanel`, held toast `gate_prompt`): a free ship in Pilot mode within `use_radius_m` of a known common gate. Text `G  GATE → <PARTNER SYSTEM> · <toll>`: `NO TOLL` or `TOLL n CR · FLY THROUGH TO PAY`. The destination is the partner system id, as the galaxy map names systems; the prompt shows only for a found gate.
- **Dock key** (`dock`, G): with no station in the dock request range and a gate prompt up, it sends `request_gate_jump("")` (auto fly-through). A station in range keeps the key.
- **Local map** (`LocalMapView`): known gate sites draw as a ring marker with the site name. Top right while the shown location's gate is known: `GATE → <PARTNER> · <toll>`; beyond `use_radius_m` it adds the distance and cruises to the gate (`request_cruise`, stops 2 km away), inside it starts the auto fly-through.
- **Galaxy map** (`GalaxyMapUI`): a line (`ACCENT_DIM`) from each found gate system to its partner (`GateNetwork.known_links(PlayerState.found_gates)`). No line before a gate is found; none for ancient gates. A found gate's partner counts as reachable (route line). Selected: `CHARGE` = the gate charge and the button `VIA GATE`, which shows `FLY THROUGH THE GATE TO <PARTNER>` and returns to Pilot.

## 8. Not built yet

1. Done 2026-12-24: the ring is a kit (`system-sites_kits.md` §4).
2. Escorts do not fly through the hole one by one: they fly to their warp slots past the ring (they cross the ring plane near the lead; the tube has collision).
3. The local map does not draw the galaxy link; the system map does not mark the gate as a way out.

## 9. Dead ends

Measured (`GateCheck`, seed 8675309, base jump range 1 500, 2026-12-16): 6 023 of 80 000 systems (7.5 %) reach no other star; 143 of them (2.4 % of the dead ends) hold a gate. Gates do not fix all dead ends, and they do not need to: stars out of reach are by design until the player has a better ship or ship systems (user, 2026-12-16).

## 10. Open

- Toll amounts and the share of gates with a toll (placeholder values, §3); who receives it (today a sink); whether escorts pay per ship.
- Whether a toll buys faction standing, and what an attacker at the gate does.
- Gate model and prompt design (placeholder prompt built, §7).
- Whether a hostile or pirate-held gate can be closed.
- Routing on the galaxy map: whether reach counts gates for planning only or also for the route line.
