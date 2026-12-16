# Discovery of Locations and Sites
*Tier 3 — Starter spec for the sites system. Status: decisions added 2026-12-16 (user interview), only the S4 approach placeholder is built. Placeholder built in S4 (`system-sites.md` §6). Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/discovery.md`).*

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

## Placeholder first

Discovery by approach: a site becomes discovered when the player ship is within a radius. A debug key reveals all.

**Built (S4, placeholder, 2026-12-15):** the server checks each player's controlled ship every
`SitesConfig.discover_check_interval_sec`; a site within `SitesConfig.discover_radius_m` (5000 m) is
discovered once and `site_discovered(peer_id, location_id, site_key, discover_xp)` goes out (instance bus,
and the discovering peer only). Allied = same faction or a `SitesConfig.visible_owners` owner (neutral, `independent`); no relation data yet. Visited locations moved
to the server `PlayerRecord.visited_locations`. Not built: the debug key, scan, location discovery,
saving. Details: `system-sites.md` §6.

**Gate codes (S9):** discovering a site that carries `params.gate_code` (ancient ruin, ancient gate) adds the
code to `PlayerRecord.known_gate_codes` for good; the server sends the list to the peer (`PlayerState.client_set_gate_codes`).
A jump gate location is always on the system map; an ancient gate location once its code is known (`system-sites_gate.md` §4).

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

- Players in a group **share discoveries while they are in the same location** (a place on the system map, not only the same position). Discoveries of locations, sites and gate codes made during that time go to all members who are present.
- **Entering a group transfers no earlier data.** What a player knew before stays theirs. What a group learned before a player joined is not given to them.
- **Manual sharing:** a player may choose to send a discovery to another player. The UI and the cost, if any, are open.
- `discover_xp` goes only to the player who found the site.

## Placeholder first

Discovery by approach is built as in S4. The contact tier exists only because every site body is visible (S12). A debug key reveals all (not built).

**Built (S4, placeholder, 2026-12-15):** the server checks each player's controlled ship every
`SitesConfig.discover_check_interval_sec`; a site within `SitesConfig.discover_radius_m` (5000 m) is
discovered once and `site_discovered(peer_id, location_id, site_key, discover_xp)` goes out (instance bus,
and the discovering peer only). Allied = same faction or a `SitesConfig.visible_owners` owner (neutral, `independent`); no relation data yet. Visited locations moved
to the server `PlayerRecord.visited_locations`. Not built: the debug key, scan, location discovery,
saving. Details: `system-sites.md` §6.

**Gate codes (S9):** discovering a site that carries `params.gate_code` (ancient ruin, ancient gate) adds the
code to `PlayerRecord.known_gate_codes` for good; the server sends the list to the peer (`PlayerState.client_set_gate_codes`).
A jump gate location is always on the system map; an ancient gate location once its code is known (`system-sites_gate.md` §4).

## Not built yet (to build, in this order)

1. Scan action and the scan range and detail data (`SitesConfig` or a scan config), with component upgrades (needs the ship systems design).
2. Location pips on the system map and the long scan.
3. Group sharing and manual sharing (server: `PlayerRecord`, a group record).
4. The local map spec change: decision 3 of `system-local_map.md` ("all objects in the location are always known, no sensor range") must read: bodies are contacts; names and kinds follow discovery.

## Open

- Experience and what it unlocks (`discover_xp` is only announced).
- Scan values: range, duration, detail steps, which components upgrade them.
- Cost and UI of manual sharing.
- Whether faction data can be bought.
- How the scan fits `system-sensors/system-ship_identification.md` (detection and identification ranges are not designed yet).
