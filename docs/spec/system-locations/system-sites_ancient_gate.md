# Ancient Gates
*Tier 3 — Spec for the sites system. Status: built in S9 (2026-12-15, placeholder content); split from `system-sites_gate.md` on 2026-12-17; interview started 2026-12-17 (decisions below, more to come). Parent: `system-sites.md`. Sibling: `system-sites_gate.md` (common jump gates). Source: `docs/ideas/jump-gates.md`.*

## 1. Scope

The very rare `ancient_gate` location kind, the ancient ruin that gives access codes, and the code list. Common gates are in `system-sites_gate.md`.

## 2. Decided (user, 2026-12-15)

- About 100 in the whole galaxy, placed by a galaxy-level pass, not a per-system chance.
- A **network**: any ancient gate leads to every ancient gate whose code the player knows. Not pairs.
- No people: natural sites only. Hidden mysteries (open). It jumps the player far across the galaxy.
- Access by **codes**. A code unlocks one destination gate for good. Activating a gate shows the list of discovered codes; the player picks one, never types one. Visiting a gate gives its code. A code alone is enough to travel there.
- Each ancient ruin points to one gate, fixed by the generator.
- Ancient ruins: a rare natural site in normal locations with `any_of` local population ≤ 0.1 or lawlessness ≥ 0.5, so ruins are away from civilised factions.
- Ancient ruins may do other things too, when the player already knows a gate (user, to talk about later).

## 2.1 Decisions (user, 2026-12-17)

- **What spawns at an ancient gate location:** only natural sites and props. No people, no owner, no ships, no traffic, no stations.
- **Each ancient gate has one mystery**, picked from a short list by the seed, so it is the same on every visit. All are natural sites or props:
  1. A sealed vault that holds a technology (the same technology ids as wrecks, `system-sites_derelict.md`; learned once).
  2. An artifact or monument that gives experience and a piece of lore.
  3. A lead: a clue that points to another ancient gate or a ruin.
  A fourth kind, a guarded place with ancient defences, is left for later (it needs weapons on a site).
- **Where a code is learned:** only at an ancient ruin, and at an ancient gate (scanning it gives that gate's own code). There are no other places that give a code. Clues that lead to ruins and gates can come from conversations and from data on pods (flotsam), but they give a place, not a code.
- A ruin's code is for a random gate (fixed by the seed, §4). With any one gate found, a ruin code gives somewhere to go.
- **Sharing:** a player can share a code with another player, manually.
- **Cost:** a jump costs nothing: no toll, no fuel. A drain on power or shields would only be an annoyance, because the far side is empty.
- **Risk:** by chance only. The ancient gate location itself is always quiet (natural sites and props only). The system around it, or the systems near it, might be dangerous, but nothing in the code makes it so: no hostile flag, no marking, no share of gates set as dangerous. It is ordinary generation (pirates, lawlessness) that the player meets blind.
- **Blind jump:** the destination is completely unknown before the jump. No danger hint, no region info, no system id in the code list. The player learns where a code leads only by arriving. A code is just a code (the destination is still the gate that owns it).
- **Network:** an ancient gate can jump to any other ancient gate whose code the player knows.
- **The code is a coordinate in an alien script.** The only hint of where a gate leads is its code: the destination's galaxy position, written in an unknown glyph system. A player who studies it can learn to read it. Decoding is **up to the players** for now: the game gives no decoding help (user, 2026-12-17; may expand later, `docs/ideas/jump-gates.md`). The game keeps one fixed glyph system, so a player can crack it by comparing codes with gate positions.
- **In the world:** the same ring and fly-through as the common gate (`system-sites_gate.md` §3), with no toll. When the ship is near, a prompt shows the list of known codes (code only, no destination hint). Choosing a code while inside the zone and flying through the hole starts the jump. The docking key flies the ship through for you. The galaxy map shows no link lines for ancient gates, because the jump is blind.
- **Waking** the gate is an idea for later (`docs/ideas/ancient-gate-waking.md`).

## 3. Galaxy pass (built S9)

Part of `gameplay/world/GateNetwork.gd`, after the common gates. Data: `GatesConfig`.

**Ancient gates.** Seeded draws (`hash(galaxy_seed + "/ancient_gates")`) of catalog indices; a system is taken when it is naturally unpopulated, not a common gate system, not the start system, and at least `ancient_min_separation` (12 000) from every taken ancient gate. Stops at `ancient_gates` (100) or `ancient_tries` (20 000).

**Location.** `ancient_gate` kind (`LocationKind.galaxy_pass`), order 61, 40–90 km from the star, population factor 0 (no owner, no population-driven site), entry ring 3 km. It is never the arrival.

## 4. Sites and codes

| Site | Category | Where | Notes |
|---|---|---|---|
| `ancient_gate_structure` | gate | `ancient_gate`, count 1, at the centre | No owner: hidden until discovered. `params.gives_gate_code = "self"` |
| `ancient_ruin` | derelict | `planet_orbit`, `moon_orbit`, `belt`, `deep_space`: `base_count` 0.01, max 1, `any_of` local population ≤ 0.1 or lawlessness ≥ 0.5 | `params.gives_gate_code = "ruin"`. `discover_xp` 50 |

`ancient_gate` also has `debris_field` 0.5.

- **Own stream.** `SiteWeight.own_stream`: the ruin rolls and places on `hash(galaxy_seed + location id + "/sites/" + site id)` after the other sites.
- **Code format.** 8 hex digits `XXXX-XXXX` from `hash(galaxy_seed + system id + "/gate_code/" + salt)`; the salt grows on a clash, so codes are unique. `GateNetwork.code_of` / `system_of_code`.
- **Code fixed per ruin.** A generated site with `gives_gate_code` gets `params.gate_code`: `"self"` the gate's own code; `"ruin"` the code of ancient gate `posmod(hash(galaxy_seed + location id + "/ruin/" + site index), count)`.
- **Learning.** When the server discovers a site (S4) whose entry has `params.gate_code`, the code goes into `PlayerRecord.known_gate_codes` (never removed; in memory until PlayerRecord is saved) and `PlayerState.client_set_gate_codes` sends the full list to that peer, also on every location entry.
- **System map.** An `ancient_gate` location is listed once its code is known (`PlayerState.knows_location`).

## 5. Use (server authoritative, built S9)

`GameEventBus.request_gate_jump(code)`. `RequestRouter.gate_jump_check` refuses unless: the sender has a controlled ship in space with no warp active (`no_ship`, `busy`); its location is a gate kind with a gate site (`no_gate`); the gate site is visible (`gate_unknown`); the ship is within `use_radius_m` (4 000 m) of the gate (`gate_too_far`); the code is in `known_gate_codes` (`code_unknown`) and names another system (`same_location`). Then `gate_jump_requested` goes to `LocationManager`, which runs the interstellar jump flow with the charge `ancient_gate_charge_sec` (3 s). Arrival is at the destination gate's entry ring.

## 6. UI (placeholder, `LocalMapView`)

The button `ANCIENT GATE · n CODES` opens the list of known codes (code and system id, placeholder; the 2026-12-17 decision is a blind jump, so the system id must go), except the gate's own; a row sends `request_gate_jump(code)`. No codes: one disabled row `NO ACCESS CODES`. Gate model: a frozen torus ring (dark teal, S12).

## 6.1 Not built yet

- The code format: today a hash in hex (`XXXX-XXXX`, §4). It must become the destination's galaxy position in a fixed glyph alphabet. Alphabet, length and quantisation are data and open. Codes stay unique per gate.
- The ring as the way in, the near prompt with the code picker, fly-through and the docking key (as the common gate, `system-sites_gate.md` §8).
- The blind jump in the list: show only the code, not the system id.
- The mystery sites and their seeded pick per gate.
- Manual code sharing between players.

## 7. Open

- Which mysteries exist as content, their values, and the seeded pick per gate.
- What a ruin does when its gate is already known (user: later).
- Placement: spread (12 000 apart today) and how far a jump goes. Arrival and the charge time (3 s today).
- The glyph system: alphabet, length, quantisation.
- Gate model (the placeholder is a ring).
- Waking (`docs/ideas/ancient-gate-waking.md`) and in-game decoding (later).
