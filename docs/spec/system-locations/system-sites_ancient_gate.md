# Ancient Gates
*Tier 3 — Spec for the sites system. Status: built in S9 (2026-12-15, placeholder content); split from `system-sites_gate.md` on 2026-12-17; interview 2026-12-17; Build Step 8 (2026-12-17) built §6.1. Parent: `system-sites.md`. Sibling: `system-sites_gate.md` (common jump gates). Source: `docs/ideas/jump-gates.md`.*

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
- **Code format (Step 8).** The code is the gate system's catalog galaxy position in a fixed glyph alphabet: per axis `cell = floor((pos - glyph_origin) / glyph_step)`, written as `glyphs_per_axis` glyphs of `glyphs` (base = its length, most significant first); the three axis groups (x, y, z) are joined with `glyph_group_sep`. Data (`GatesConfig`, placeholder): `glyphs` = `ABCDEFGHIJKLMNOPQRSTUVWXYZ` (the UI fonts render no symbols; checked 2026-12-17: Orbitron and Share Tech Mono lack them), `glyphs_per_axis` 2 (676 cells per axis), `glyph_step` 1 000, `glyph_origin` (-105 000, -105 000, -105 000), `glyph_group_sep` `-`. Example `AB-CD-EF`. Codes are unique with no salt: two ancient gates are at least `ancient_min_separation` (12 000) apart, and a step of 1 000 is far below 12 000 / sqrt(3). `GateCheck`/`AncientGateCheck` fail if a gate position is out of the grid or two codes clash; the salt rule is gone. `GateNetwork.encode_position(pos)` gives the code of a position, `decode_code(code)` gives `[centre of the cell]` (empty for a code that is malformed, has a glyph outside the alphabet or is out of the grid). `code_of` and `system_of_code` keep their API (`system_of_code` finds the gate whose own code equals the decoded cell's code, else `&""`). The game gives no decoding help and has no decode UI (§2.1).
- **Code fixed per ruin.** A generated site with `gives_gate_code` gets `params.gate_code`: `"self"` the gate's own code; `"ruin"` the code of ancient gate `posmod(hash(galaxy_seed + location id + "/ruin/" + site index), count)`.
- **Learning.** When the server discovers a site (S4) whose entry has `params.gate_code`, the code goes into `PlayerRecord.known_gate_codes` (never removed; in memory until PlayerRecord is saved) and `PlayerState.client_set_gate_codes` sends the full list to that peer, also on every location entry.
- **System map.** An `ancient_gate` location is listed once its code is known (`PlayerState.knows_location`).

## 5. Use (server authoritative; rebuilt in Step 8)

Two requests. `GameEventBus.request_gate_choose(code)` stores the chosen code on `PlayerRecord.gate_choice` (refused with `code_unknown` when the sender does not know it) and the server tells the client (`PlayerState.client_set_gate_choice`). `request_gate_jump(code)` uses the gate of the shown location. At an ancient gate a non-empty code first becomes the choice; `""` uses the choice. `RequestRouter.gate_jump_check` refuses unless: the sender has a controlled ship in space with no warp active (`no_ship`, `busy`); its location is a gate kind with a gate site (`no_gate`); the gate site is visible (`gate_unknown`); the ship is within `use_radius_m` (4 000 m) of the gate (`gate_too_far`); the choice is in `known_gate_codes` (`code_unknown`, also for no choice) and names another system (`same_location`).

**Way in (the ring, as the common gate, `system-sites_gate.md` §6).** A request that passes the checks starts the auto fly-through (`request_gate_pass`: approach, ring, exit; thrust only). The ring crossing inside the hole (`RequestRouter._physics_process`, same code as the common gate) starts the jump with the chosen code. With no choice a crossing does nothing. A crossing that fails a check is refused as any request. The jump request clears the choice. There is no toll, no fuel, no energy cost beyond the charge drain of the drive (the charge is `ancient_gate_charge_sec`, 3 s). Any ancient gate leads to any other whose code is known. Arrival is at the destination gate's entry ring as before (unchanged; the ring-exit arrival of the common gate is not used because the far side has no partner).

## 5.1 Mystery sites (Step 8)

One mystery per ancient gate location: the site `ancient_mystery` (category `prop`, `own_stream`, count 1) carries `params.mystery` from `GateNetwork.mystery_of(system_id, seed)`, rolled from `hash(seed + system id + "/mystery")`, so it is the same on every visit and no other generation moves. The pick is by weight among `GatesConfig.mysteries` (placeholder, data):

| Kind | Weight | Content |
|---|---|---|
| `vault` | 1 | a technology id: seeded pick from the lists of `data/wreck_config.tres` `technologies` (all factions, sorted); learned once into `PlayerRecord.known_technologies`; xp 150 |
| `artifact` | 1 | a lore id from the list `GatesConfig.lore` (placeholder text keys); learned once into `PlayerRecord.known_lore`; xp 200 |
| `lead` | 1 | a place: the system id of another ancient gate (seeded, never its own); stored in `PlayerRecord.known_leads` (a place, never a code); xp 100 |

On discovery (`DiscoveryService.check`) the mystery is learned like a code and the xp of the mystery replaces the site's `discover_xp`. Nothing shows the learned technology, lore or lead to the player yet (the tech system and the log do not exist: §7). A guarded place stays for later.

**Only natural sites and props.** `LocationKind.allowed_site_categories` (empty = any). The kind `ancient_gate` lists `gate`, `natural`, `prop`; `SiteGenerator` skips and warns on a site of another category. The kind has no flotsam and no spawn table with ships. `AncientGateCheck` checks every generated gate location.

**Where codes come from.** Only `gives_gate_code` sites (`ancient_gate_structure` "self", `ancient_ruin` "ruin"). Nothing else (pods, wrecks, mysteries, conversations) carries `params.gate_code`; they may give a place (`known_leads`), never a code. Checked in `AncientGateCheck`.

## 5.2 Sharing codes (Step 8)

`GameEventBus.request_share_gate_code(code, to_peer: int)`, server: the sender must know the code (`code_unknown`), the target must be another connected player (`no_target`) whose controlled ship is in the same location instance as the sender's (`not_here`; the player group does not exist yet, the location is the group). The target learns the code as from a ruin (`DiscoveryService.learn_code`), gets the code list, and `code_shared(from_peer, to_peer)` goes to both on the global bus (client toast: later). A code the target already knows: accepted, nothing changes. The sender keeps the code. Request only: no UI button yet (§7).

## 6. UI (placeholder)

- **Near prompt** (`DockPanel`, held toast `gate_prompt`): the ship is within `use_radius_m` of a known ancient gate: `G  ANCIENT GATE · <n> CODES` plus, with a choice, `· <CODE> · FLY THROUGH`, else `· PICK A CODE`. Only the code, no destination hint, no system id, no name.
- **Code list** (`LocalMapView`, button `ANCIENT GATE · n CODES`, enabled inside `use_radius_m`): rows show the code only (not the gate's own); a row sends `request_gate_choose(code)`; the chosen row is marked `>`. No codes: one disabled row `NO ACCESS CODES`.
- **Dock key** (G) with a prompt up and a code chosen: `request_gate_jump("")` (auto fly-through). With no choice a toast `PICK A CODE FIRST` shows.
- **Galaxy map:** no link line for ancient gates (unchanged). **System map:** an `ancient_gate` location is listed once its code is known.
- Gate model: three rings that move (§6.2). The common gate keeps its frozen torus ring.

## 6.2 Gate model: three rings (user, 2026-12-20)

The gate is a dynamo of 3 identical rings (one mesh, `assets/blender/ancient_gate.glb`, source `ancient_gate.blend`; outer 300 m, inner 260 m before the site scale; the gate site scale is 2, so 600 m and 520 m in the game; hole axis along the gate heading). All 3 share the gate centre. Site entity `shape: "gate_rings"` (`SiteBody` builds `AncientGateRings`).

- **Use radius:** an ancient gate uses `GatesConfig.ancient_radius_m` (1 000 m) for everything: the near prompt, the code list button, `request_gate_choose` (`gate_too_far`), `request_gate_jump` (`gate_too_far`) and the choice reset. A code cannot be chosen from farther away. A common gate keeps `use_radius_m` (4 000 m).
- **Choice reset:** the server clears `PlayerRecord.gate_choice` (and tells the client) when the chosen player's ship is in the gate's location and farther than `ancient_radius_m` from the gate.
- **Closed** (the gate is not open, below): each ring tumbles slowly about its own random axis (`tumble_dps_min`..`max`), from a random start. The seed is the gate site key, so every client draws the same start.
- **Open:** the 3 rings turn together (`align_sec`) into one pose with the hole axis along the gate heading, side by side along that axis (`ring_spacing_m`), and stop. The player flies through. When it closes, they tumble again from where they are.
- **Open means:** a player ship in the location is within `ancient_radius_m` and its player has a chosen code. The client picture uses the local player (`PlayerState.gate_choice`, the local ship); the server uses every player ship in the instance. So a second player with no choice sees tumbling rings while the server treats the gate as open for the first player. The picture does not move ships and is not replicated.
- **Collision (server, `SiteBody`):** closed: one sphere of the ring outer radius (600 m; the tumbling rings are a solid obstacle). Open: the frozen ring (torus, §6 gate shape) so the hole is clear. The shape switches with the state, at once. There is no collision damage in the game yet, so the extra damage of a ring hit waits for it (§7).
- All numbers are `GatesConfig` exports (group "Ancient gate rings"), not code.

## 6.1 Not built yet

- Showing the learned technology, lore and leads (no tech system, no log).
- A UI action for sharing codes, and a toast for the receiver.
- The fourth mystery (guarded place), what a ruin does for a known gate, the gate model, waking, in-game decoding.

Built in Step 8: glyph code (§4), blind jump list and fly-through (§5, §6), mystery sites (§5.1), sharing request (§5.2), kind site rule (§5.1).

## 7. Open

- Real mystery content (values, lore text), and what the lead does for the player (a map mark? a conversation?).
- What a ruin does when its gate is already known (user: later).
- Placement: spread (12 000 apart today) and how far a jump goes. Charge time (3 s today).
- The glyph system as a game design (real alien glyph art needs a font with the glyphs; placeholder is letters).
- A UI for sharing codes; whether the group should replace "same location".
- Gate model: §6.2 (three rings). Open: the extra damage of a ring hit (the game has no collision damage yet), glyph texture on the ring face, collision while the rings turn from closed to open (the switch is instant today).
- Waking (`docs/ideas/ancient-gate-waking.md`) and in-game decoding (later).
