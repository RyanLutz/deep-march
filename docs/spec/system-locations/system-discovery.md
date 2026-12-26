# Discovery of Locations and Sites
*Tier 3 — Starter spec for the sites system. Status: decisions added 2026-12-16 (user interview); Build Step 10 (2026-12-17) built the three tiers, a basic scan, location pips, group and manual sharing (placeholders, §Build 10). Placeholder built in S4 (`system-sites.md` §6). Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/discovery.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

How locations and sites become known to a player.

## Decided

- All sites are hidden until found. Sites of an allied faction are visible (`friendly.md`).
- The server stores the discovered sites per player (`PlayerRecord.discovered_sites`) and sends the client only visible sites.
- Finding a site gives `discover_xp` once.
- First visit to a system: the system map shows only the arrival location. The others appear as the player discovers them, remembered per player. Generation is cheap and deterministic, so nothing is preloaded: only the player's knowledge is hidden.
- Before a first visit the galaxy map shows only catalog facts (star type).
- Exploration locations show a special marker after landing.

## Decisions (user, 2026-12-16)

### Finding a site: three tiers (both approach and scan)

| Tier | When | What the player gets |
|---|---|---|
| Contact | A body is physically in range of the eye or sensors | An unnamed contact. The object can be seen and targeted like an asteroid. It is not discovered. This settles `system-sites.md` §12 point 17: the 3D body can be visible before discovery |
| Approach | The ship comes within `SitesConfig.discover_radius_m` | The site is discovered: name, kind, map marker, `discover_xp` once (built, S4 placeholder) |
| Scan | The player starts an active scan | Finds what approach cannot: smuggler caches, stations out of sight, the contents of a wreck. Scan range and detail are data and grow with upgraded components |

Rule 5 of `system-sites.md` ("hidden until discovered") now means: the name, the kind, the marker and the contents are hidden. A solid body in plain view is a contact.

### Finding a location

A location is a place on the system map other than the arrival location. Three ways:

1. **System scan (long scan).** The player scans from the arrival location after arrival. A base scan shows **pips only** (a position, no kind, no owner), and only inside a range. Upgraded components give a longer range and more detail (kind, owner, size). Range and detail steps are data.
2. **Clues.** A prop or site names another location (a dead probe with a log, an ancient ruin that points to a gate).
3. **Faction data.** A populated system's owner shares its locations with allied players. The data may also be sold at a market (open, with the economy spec).

A location the player has entered is remembered (built, S2/S4). A pip becomes a named location when the player enters it, or when a better scan resolves it.

### Multiplayer sharing

- Players in a group **share discoveries while they are in the same location** (a place on the system map, not only the same position). Discoveries of locations and sites made during that time go to all members who are present. Precious data (gate codes, technologies, lore, leads) is not shared by the group (user 2026-12-17); it goes only by manual sharing.
- **Entering a group transfers no earlier data.** What a player knew before stays theirs. What a group learned before a player joined is not given to them.
- **Manual sharing:** a player may choose to send a discovery to another player. The UI and the cost, if any, are open.
- `discover_xp` goes only to the player who found the site.

## Placeholder first

Discovery by approach is built as in S4. The tiers, the scan, pips and sharing are built as placeholders (Build 10, below). A debug key reveals all (not built).

**Built (S4, placeholder, 2026-12-15):** the server checks each player's controlled ship every
`SitesConfig.discover_check_interval_sec`; a site within `SitesConfig.discover_radius_m` (5000 m) is
discovered once and `site_discovered(peer_id, location_id, site_key, discover_xp)` goes out (instance bus,
and the discovering peer only). Allied = same faction or a `SitesConfig.visible_owners` owner (neutral, `independent`); no relation data yet. Visited locations moved
to the server `PlayerRecord.visited_locations`. Scan, pips and sharing: Build 10 below. Not built: the debug key,
saving. Details: `system-sites.md` §6.

**Gate codes (S9):** discovering a site that carries `params.gate_code` (ancient ruin, ancient gate) adds the
code to `PlayerRecord.known_gate_codes` for good; the server sends the list to the peer (`PlayerState.client_set_gate_codes`).
A jump gate location is always on the system map; an ancient gate location once its code is known (`system-sites_ancient_gate.md` §4).

## Build 10 (2026-12-17, placeholder values)

Values are data in `SitesConfig` (`data/sites_config.tres`, group Discovery). They are placeholders; component upgrades come later.

| Value | Placeholder | Use |
|---|---|---|
| `discover_radius_m` | 5000 | Approach tier range (unchanged, S4) |
| `contact_range_m` | 25000 | Contact tier range on the local map, from the controlled ship |
| `scan_range_m` | 40000 | Short scan range: sites and hidden objects, from the controlled ship at scan end |
| `scan_time_sec` | 4.0 | Scan duration. One scan at a time per player |
| `long_scan_range` | 40000 | Long scan range in system map units, from the current location's `system_position` |

**Tiers.**
- **Contact (client).** Every site body is replicated (S12), so the contact tier needs no new data. The local map draws a body (asteroid kind: `SiteBody`, `Asteroid`) of an unknown site, flotsam or a loose asteroid only within `contact_range_m` of the controlled ship; a body of a site the player knows is drawn at any distance. A contact site body is a hollow marker named `Contact   [unknown]`. No controlled ship: no contacts. Stations stay hidden until their site is known (a station has no contact marker: the remote replica does not build it, §6). Ships are not changed: their detection is `system-sensors` (not designed).
- **Approach (server).** As S4: a site within `discover_radius_m` is discovered: name and kind (the local map names the body `<site name>   [<category>]`), marker, `discover_xp` once. New: a site whose entity has `hidden_until_scanned` (minefield) is never discovered by approach.
- **Scan (server).** `GameEventBus.request_scan()` (G→I). `RequestRouter` → `DiscoveryService.start_scan(rec)`: refused with `no_ship` (no controlled ship in an instance) or `busy` (a scan runs). The server sends `scan_started(duration_sec)` to the peer, and after `scan_time_sec` runs `DiscoveryService.scan(rec)` from the controlled ship's position then:
  1. Each site of the location within `scan_range_m` and not yet discovered is discovered as by approach (`discover_xp`, codes and mystery finds to the scanning player), hidden types included. A discovered minefield shows its mines.
  2. Each flotsam body with `hidden_until_scanned` within `scan_range_m` goes into `PlayerRecord.scanned_objects` (net id → true; cleared on every location entry; the body has no site record).
  3. The long scan: each location of the same system within `long_scan_range` of the current location, not visited, goes into `PlayerRecord.location_pips` (location id → true).
  The server then sends `PlayerState.client_set_scan(pips, objects, ore_scans)` (`ore_scans`: scan positions that mark ore, `system-mining.md` §4.6) and `scan_completed(site_count, pip_count)` (G owner). The wreck contents and trap warning are not shown (needs a scan display; derelict spec).
- **Client UI.** The local map has a SCAN button at the top right (`UITokens.style_button`) and the `scan` action (key C) sends `request_scan`. While a scan runs the button reads SCANNING and the map draws the scan range ring; the map also draws the contact range ring around the controlled ship.

**Location pips.** One scan action runs the short and the long scan together (placeholder: no separate long scan action). It can run in any location, not only the arrival. A pip shows on the system map as a hollow dot with no name, kind or owner (`Unknown signal` in the list, with WARP): warping there and entering makes it a visited, named location. `PlayerState.location_pips` arrives with `client_set_discovery(visited, sites, pips)` on each entry and with `client_set_scan`. Upgraded scans that resolve a pip are not built.

**Group sharing.** There is no group system yet. `PlayerRecord.group_id` (int, 0 = no group) defines the group; nothing sets it in play yet (a group UI and request are later). When a player discovers sites (approach or scan), scans hidden objects or gets pips, every other player with the same non-zero `group_id` whose record is in the same location instance gets the same site keys, objects and pips: `site_discovered` with `discover_xp` 0 to that peer, the client sets refreshed. Not shared by the group: gate codes, technologies, lore and leads (precious data, user 2026-12-17): the member gets the site key but learns nothing from its params. Codes go only by `request_share_gate_code`. Data from before joining is never sent (nothing is sent when `group_id` changes).

**Manual sharing.** `GameEventBus.request_share_discovery(item: String, to_peer: int)` (G→I). `item` is a site key (`<location id>@<index>`) or a location id. `RequestRouter` checks the argument types (`bad_request`), then `DiscoveryService.share_discovery(from, to, item)`: the sender must have the site in `discovered_sites`, or the location in `visited_locations` or `location_pips` (`unknown`); the target must be another connected player (`no_target`) whose controlled ship is in the same location instance (`not_here`). A site key gives the target the site (as a group share: no `discover_xp`, no code, technology, lore or lead); a location id gives the target a pip. Then `discovery_shared(from_peer, to_peer, item)` goes to both (G client). No cost and no UI yet (open).

**Saved state.** `discovered_sites`, `visited_locations`, `location_pips` are per player saved state, in memory only (`system-saving.md` §3). `scanned_objects` and the scan in progress are not saved.

**Test.** `test/DiscoveryCheck.tscn`: tiers by range on the local map, approach skips hidden sites, scan reveals sites and hidden flotsam in range only, pips in range only, busy and no-ship refusals, group share (same group and location only, no precious data), manual share rules and malformed requests.

## Not built yet

1. Component upgrades of scan range and detail (needs the ship systems design); a separate long scan; pip detail steps (kind, owner, size).
2. Clues and faction data as ways to find a location.
3. A group system (forming, UI) over `PlayerRecord.group_id`; a share UI.
4. The debug key that reveals all.
5. Scan display of wreck contents and traps.

## Open

- Experience and what it unlocks (`discover_xp` is only announced).
- Scan detail steps and which components upgrade them (base values are placeholders in `SitesConfig`).
- Cost and UI of manual sharing.
- Whether faction data can be bought.
- How the scan fits `system-sensors/system-ship_identification.md` (detection and identification ranges are not designed yet).

## Large natural objects (user 2026-12-21)

Large natural objects are always visible on the maps. System map: a location kind with `always_known` (belt, planet and moon orbit, wonders). Local map: a site with `always_visible` (asteroid field, very large asteroid, debris field, ice pocket, gas cloud, radiation zone, landmarks) draws as a ring at its size, with its name. This replaces "hidden until discovered" for their position and name on the maps only. Discovery, `discover_xp` and hidden objects do not change.
