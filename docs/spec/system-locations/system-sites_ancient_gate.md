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
- **In the world:** the same ring and fly-through as the common gate (`system-sites_gate.md` §3), with no toll. Each player must first **wake** the gate (§6.3). A woken gate shows a list of known gates on the galaxy map (§6.3); choosing a row starts the auto fly-through, as docking does. The galaxy map shows no link lines for ancient gates, because the jump is blind.
- **Waking** (user, 2026-12-21): one press of the dock key near the gate, kept for that player (§6.3). The older idea file `docs/ideas/ancient-gate-waking.md` is covered by it.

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

- **Near prompt** (`DockPanel`, held toast `gate_prompt`): the ship is within `ancient_radius_m` of an ancient gate it knows (site visible). Not woken: `G  WAKE ANCIENT GATE`. Woken: `G  ANCIENT GATE · <n> GATES`. Same place and style as the station dock prompt.
- **No code list on the local map** (removed 2026-12-21). The local map has no ancient gate button.
- **Dock key** (G) with the prompt up: not woken sends `request_gate_wake`; woken opens the gate menu (§6.3).
- **Galaxy map:** no link line for ancient gates (unchanged). **System map:** an `ancient_gate` location is listed once its code is known.
- Gate model: mirror sphere that opens into a toroid (§6.2). The common gate keeps its frozen torus ring.

## 6.2 Gate model: mirror sphere that opens into a toroid (user, 2026-12-21; replaces the three rings of 2026-12-20)

The gate is one giant mirrored sphere (radius 300 m in the game: `outer_m` 150 × site scale 2). A space-time rift opens in its middle when a player uses it: the sphere heats up, bursts, and collapses into a toroid whose hole shows the destination. Site entity `shape: "gate_orb"` (`SiteBody` builds `AncientGateOrb`). The mesh is built in code (`SphereMesh`, `TorusMesh`); there is no model file.

- **Use radius:** one radius, `GatesConfig.ancient_radius_m` (2 000 m; the sphere is 300 m, so the band to fly in is wide), for the near prompt, `request_gate_wake`, `request_gate_jump` (`gate_too_far`) and the fly-through approach. A common gate keeps `use_radius_m` (4 000 m). A chosen code (`PlayerRecord.gate_choice`, set by `request_gate_jump(code)`) is still cleared when its player leaves the radius, so a stale choice cannot start a jump.
- **Open means (user, 2026-12-21):** the gate is woken for the player. The picture uses the local player's woken set (`PlayerState.woken_gates`) and needs the local ship in the location; it has no radius. The server opens the gate when a player with the gate woken has a controlled ship (not an escort) in the instance; the nearest such ship sets the collision facing. Another player's wake does not show on your screen; it only keeps the gate open in the shared collision.
- **Timeline.** One clock `t` (seconds) per peer. While open it runs forward to `T_end`; while closed it runs back to 0, `collapse_rate` times faster. The picture and the collision are both functions of `t` (same rule, same numbers). Times from `GatesConfig`: `heat_sec`, `burst_sec`, `cool_sec`.

  | `t` | Picture | Shape |
  |---|---|---|
  | 0 | mirror sphere (metal, rough 0), heat 0 | sphere |
  | 0 .. `heat_sec` | heat 0 → 1: emission follows the ramp `heat_colors` (dark red, red, yellow, white, blue) and the strength grows to `heat_emission_max` | sphere |
  | `heat_sec` .. + `burst_sec` | heat 1 (blue-white). `pulse_count` shock rings leave the gate in a vertical plane that faces the ship (an emissive ring grows to `pulse_radius_m` and fades). At half of `burst_sec` the mesh swaps to the toroid under the flash. | sphere, then toroid from the half |
  | + `burst_sec` .. + `cool_sec` | heat 1 → 0: the toroid cools back to a mirror finish. The portal fades in over `portal_fade_sec` after the swap. | toroid |
  | `T_end` and open | stays cooled: mirror toroid with the portal | toroid |

  Closing runs `t` back, so the portal fades, the toroid turns back into the sphere (the swap point) and the heat goes to 0. The shock rings show on the forward run only.
- **Facing (picture, user 2026-12-21):** the toroid is an effect. Each client turns it toward its own ship (yaw, at most `face_turn_dps`; held still while the ship is closer than `face_lock_m`; modulo 180°) and tilts it up by `view_tilt_deg` so the hole shows to the top-down camera. Nothing is sent over the network; two players see two different poses. The pulse rings and the portal disc turn with it.
- **Facing (collision, server):** the hole axis is horizontal and points at the nearest ship that opens the gate (same turn rule, no tilt: ships fly at Y = 0 through the hole). So the picture can differ from the collision in tilt; the flight path is the collision's.
- **Mirror:** the game background is a composite, not an environment sky: the galaxy stars (main camera), the system sky (sun, nebula, planets) and the celestial pass (dust, drifting rocks). The mirror shader samples the galaxy and the system sky only (user, 2026-12-24: the galaxy, the nebula and the sun; no ships, no weapons) at the screen position moved by the surface normal (a lens look), adds a rim (Fresnel) and takes the star lights for specular. The galaxy has its own screen texture (`GameCamera.backdrop_textures()[1]`, user 2026-12-24): stars are also on visual layer 3, and a second pass draws only that layer, only while a node of group `ancient_mirror` exists. Ships are not reflected.
- **Portal:** the toroid hole holds a disc that shows the destination location's system sky: a second `SystemSky` (`portal` mode: no bus, not the active sky) built for the destination of the chosen code (`GateNetwork.system_of_code`, `GateNetwork.gate_location`), sampled with the screen position. It exists only while `t` is past the swap or the gate is closing. It shows the sky only, not ships or the destination gate.
- **Collision (server, `SiteBody`):** sphere of radius 300 m while `t` < swap; toroid (hole axis +Z of the body's yaw child, `inner_m` 75 → hole radius 150 m, `outer_m` 150 → 300 m) from the swap. The torus shape follows the collision yaw. There is no collision damage in the game yet, so the extra damage of a hit waits for it (§7).
- **Fly-through waits for the toroid:** `request_gate_jump` is refused with `gate_opening` (toast `GATE OPENING`) until the server clock `t` is past the swap point (the hole is open). So choose a code, wait for the burst, then fly through.
- All numbers are `GatesConfig` exports (group "Ancient gate orb"), not code.

## 6.4 The ancients and the collapsed gate (user, 2026-12-24; replaces the stone ruin)

**The ancients.** A vanished civilization whose technology is far beyond the present. They bent space and time. Nothing of theirs is stone, and nothing carries runes or writing: every object is one polished, homogeneous material with no seams, panels or lights, in pure curves. When two gates connect, the space between them collapses and merges. Only gates are left of them: working ones and collapsed ones.

**Collapsed gate** (site id stays `ancient_ruin`, name "Collapsed Gate"). A gate sphere (radius 300 m) that stopped partway through its collapse.
- **Shells** (kit `ancient`, parts `mirror_*`): large pieces of the sphere with clean edges, moved apart. The lower bowl is under the play plane, the rim pieces stand on it with wide gaps. The top is open, because the camera looks down into it. Material: the gate mirror (`ancient_gate_orb.gdshader`).
- **Folded shards** (`look.folds`, `AncientFold`): shards joined in pairs through space. A ship that touches one leaves its partner with the same speed, and with the same direction relative to the shard. Pairs are fixed. A folded shard has no collision, reflects a wrong (reversed) sky that ripples, and both shards of a pair have the same faint tint. Plain shards are solid. Ships in cruise pass (they do not collide). Shots are not folded.
- **Slow time** (`params.zone`, kind `time`): strongest in the centre, zero at `radius_m`. Ships: `drag_max` as in a gas cloud, so thrust still moves them. Shots and missiles: speed and lifetime x (1 - `shot_slow` x intensity). Beams, controls and the interface are not slowed. No fog and no wind.
- **Frozen scene:** ships broken apart in the moment of the collapse, an explosion stopped halfway, and shots fixed in space (static kit parts).
- **Gate code:** as the ruin before (§4). Nothing is tuned by hand (user, 2026-12-24). Frequencies are only a sound (§6.5). A found code stays with the player for the whole save (user, 2026-12-24).

## 6.5 Hum (user, 2026-12-24)

Aesthetic only: no information, no tuning, no control. Every ancient gate gives off a low hum when the local ship comes near (`AncientHum`, client). The sound is binaural: each tone is a few Hz apart between the left and the right ear, so headphones give a slow beat (4 Hz). Silent from 2 500 m, loudest at the gate. Each system has its own note. A collapsed gate hums the note of its system with false tones, a faster beat (7 Hz) and drop-outs. Loops: `tools/make_ancient_hum.gd`.

## 6.3 Waking and the gate menu (user, 2026-12-21)

- **Wake:** `GameEventBus.request_gate_wake()` (dock key near a gate that is not woken). The server checks: a controlled ship in space with no warp (`no_ship`, `busy`), in an ancient gate location with a visible gate site (`no_gate`, `gate_unknown`), within `ancient_radius_m` (`gate_too_far`). It sets `PlayerRecord.woken_gates[system_id] = true` and sends the set to the client (`PlayerState.woken_gates`, with the code lists). A woken gate stays woken for that player: the orb heats and opens from clock 0 on each visit, with no further input.
- **Saved state:** `woken_gates` is in the register of `system-saving.md` §3 (not saved yet, as the codes).
- **Gate menu:** the dock key at a woken gate opens the galaxy map in gate mode (`PlayerState.request_mode("galaxy_map")`, then `GalaxyMapUI.show_gates()`). The map zooms out and pans until the current system and every known gate fit the area `UITokens.GATE_MENU_AREA` (clear of the right panel and the tabs); the zoom is the scroll zoom's depth change, limited by the map's zoom range. Every known gate system is marked with a ring and its code. The right panel lists the known gates (instead of NEARBY and RECENT): the code only, plus the system name once the player has visited that system (`PlayerState.visited_locations` has its gate location). The gate of the shown location is not listed. A row selects the star (as a nearby row) and fills SELECTED; the button `FLY THROUGH` sends `request_gate_jump(code)`, closes the map to Pilot mode, and the auto fly-through starts as at a station dock. If the toroid is not formed, the jump is refused with `gate_opening` as before.
- **Known gate:** a gate whose code is in `known_gate_codes` (`GateNetwork.system_of_code`).
- Strings are `UITokens.GATE_TEXT_*`. Numbers are `GatesConfig`.

## 6.1 Not built yet

- Showing the learned technology, lore and leads (no tech system, no log).
- A UI action for sharing codes, and a toast for the receiver.
- The fourth mystery (guarded place), what a ruin does for a known gate, the gate model, waking, in-game decoding.

Built in Step 8: glyph code (§4), blind jump list and fly-through (§5, §6), mystery sites (§5.1), sharing request (§5.2), kind site rule (§5.1).

## 7. Open

- Real mystery content (values, lore text), and what the lead does for the player (a map mark? a conversation?).
- What a ruin does when its gate is already known (user: later).
- Placement: spread (12 000 apart today) and how far a jump goes. Charge time (3 s today).
- How a gate code looks on screen: the letters are a placeholder, and glyphs do not fit the ancients (§6.4).
- A UI for sharing codes; whether the group should replace "same location".
- Gate model: §6.2 (mirror sphere, toroid). Open: the extra damage of a hit (the game has no collision damage yet); the picture is tilted for the camera, so the hole you see is not exactly the flight path; the portal shows the sky only; a real reflection of ships; a ship inside the sphere when it closes.
- In-game decoding (later). Waking is built (§6.3); a cost for waking is still open (`docs/ideas/ancient-gate-waking.md`).
