# Saving
*Tier 2 — System Spec. Status: empty register, started 2026-12-16 (user). Only the arena presets are written to disk today; `SiteStateStore` holds site rows in memory (Build 1). The world is generated from the galaxy seed; this spec lists only state that the seed cannot rebuild.*

## 1. Purpose

Lists everything that must survive a restart, which spec owns it, and when it is written and read. Design of the save file itself (format, slots, cloud, versioning) is open and comes after the register is filled.

## 2. Rules (decided)

| # | Rule |
|---|---|
| 1 | Generated content is never saved. It is rebuilt from `galaxy_seed` and ids (`system-locations.md` §5.1). Only **changes** to it are saved. |
| 2 | State is saved by its owner system and listed in the register (§3). A system that adds state that must survive a restart adds a row in the same change. |
| 3 | Idle world state is not simulated. It is stored as a value plus the tick when it was last written, and caught up when a player returns (`system-sites_natural.md` §4). |
| 4 | Server owns saved state. The client saves nothing but its settings. |

## 3. Register

Each row: what, owner spec, status. "Not saved" means it exists in memory for the session only.

| State | Owner spec | Status |
|---|---|---|
| Player record: ship identity, loadout, credits, cargo, fleet layer | `system-netcode.md` (`PlayerRecord`), `system-economy.md` | Not saved |
| Ship part damage (missing HP per part, in the ship transfer record `"parts"`) | `system-weapons/phase-damage_resolution.md` §Part damage | Not saved (like the hull) |
| Crew per ship (`{sailors, marines}`, in the ship transfer record `"crew"`) | `system-crew/system-crew_and_boarding.md` §3 | Decided 2026-12-28; built in memory (live ship and record); save not built |
| Discovered sites, visited locations, location pips, known gate codes | `system-discovery.md` (`PlayerRecord.discovered_sites`, `visited_locations`, `location_pips`), `system-sites_ancient_gate.md` | Built in memory (Build 10); not saved. Scanned objects and the scan in progress are not saved state |
| Ancient mystery finds: technology ids, lore ids, lead places | `system-sites_ancient_gate.md` §5.1 (`PlayerRecord.known_technologies`, `known_lore`, `known_leads`) | Not saved |
| Woken ancient gates (system ids, per player) | `system-sites_ancient_gate.md` §6.3 (`PlayerRecord.woken_gates`) | Not saved |
| Found common gates (galaxy map links) | `system-sites_gate.md` §3 (`PlayerRecord.found_gates`) | Not saved |
| Shared and manually shared discoveries (group) | `system-discovery.md` Build 10 | Built in memory: a share writes into the receiver's own sets above (no separate group record). `PlayerRecord.group_id` not saved |
| Site population and last-updated tick per repopulating site | `system-sites_natural.md` §4 | Built in memory (`SiteStateStore`, Build 1; `to_dict` / `from_dict` ready). Not written to disk |
| Derelict site population count (same site record as natural sites) | `system-sites_derelict.md` | Built in memory (`SiteStateStore` row kind `site`, per_tick 0; no disk) |
| War husk list: ship class, owner, cargo left (no positions) | `system-sites_derelict.md` | Decided; only the count (flotsam row `war_husk`) is kept, the record is not built |
| Flotsam count and last tick per location and type | `system-sites_flotsam.md` §4 | Store built (`SiteStateStore` row kind `flotsam`); flotsam not built |
| Ship loadouts (parts, core, modules, weapon modules, switched-off modules) and hold items per ship, station item storage per player | `system-loadout.md` §11 | Decided; not built |
| Goods storage per station per player (`PlayerRecord.goods_storage`) | `system-mining.md` §11 | Decided; save not built |
| Ships docked in carrier bays (records kept with the carrier, `Ship.bay_records`) | `system-stations/system-carrier_docking.md` §3 rule 11 | Built in memory (rides with the carrier record); save not built |
| Loaded projectile per hardpoint (`loadout["projectiles"]`) and rounds in the magazine (ship transfer record `"supply"`) | `system-weapons/system-weapon_data.md` §2.5, §2.7 | Built in memory (2026-12-29); save not built |
| Drawn weapon loadout per AI ship (`Ship.npc_loadout`: ship transfer record `"loadout"`, raid record ship `"loadout"`) | `system-weapons/system-weapon_data.md` Faction loadout tables | Built in memory (2026-12-29); save not built |
| Saved loadouts (name, hull, parts, core, modules, weapons) per player | `system-loadout.md` §13 | Built 2026-12-31 for the arena: `user://arena_loadouts.cfg`, written on save and delete |
| Arena presets (match setups) | `system-arena/system-arena.md` §14.4 | Built 2026-12-31: `user://arena_presets.cfg`, written on save and delete |
| Station stock and prices | `system-economy.md` | Open: check the economy spec |
| AI group records (faction, ships, pilot of each ship, system, task, losses) | `system-ai_commander.md` §7 | Records built in memory (raid groups only); save not built |
| Pilots (named NPC: name, job, skill, faction, ship; spare pool `PlayerRecord.pilots`, ship record key `"pilot"`) | `system-ai/system-pilots.md` §6 | Built in memory (2026-12-28); save not built |
| Built or captured stations, claims (RTS, station construction) | `docs/ideas/station-construction.md` | Idea only |
| Chosen start system and difficulty | `system-start_systems.md` | Not saved |
| Galaxy seed | `core_spec.md`, `world_config.tres` | Data, not saved state |

## 4. Open

- Save file format, slots, versioning and migration.
- When the server writes (on location sleep, on timer, on exit).
- Dedicated server versus single player: one store or two.
- Multiplayer: which state is per player and which is per world.
- Group state (shared discovery) and its lifetime.
- Whether the economy tick counter is saved or derived from world time. Today world time is the server process clock (`SiteStateStore.world_tick`, `system-sites_natural.md` §4); after a restart it starts at 0, so stored ticks from a save would be in the future (catch-up then counts 0 ticks). Saving needs a saved world time.

## 5. Routing (how other specs point here)

Every spec that holds state across visits has a **Saved state** line that points to the register row (`system-saving.md` §3). New rows are added when the state is decided, not when it is built. The register is the one place to answer "does this survive a restart".
