# Pirates
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. First scope built (S6). Parent: `system-sites.md` (§5.1 `pirate_hideout`, §10 spawns). Source: user decisions (`docs/ideas/pirate-presence.md`, `docs/ideas/faction-pirate.md`; ideas, not authoritative).*

Rules of the parent spec apply here: sites are hidden until found (§6), sites use their own RNG stream (rule 7), every count is data set in play, and ships move by thrust only. Fleshing out is in `docs/todo.md`.

## Scope

The pirate clans in the world: where pirates live, what spawns, and later the raids out of their hideouts.

## Decided and built (S6, placeholder values)

- **Hideout.** Location kind `pirate_hideout` (`system-sites.md` §5.1 S6): rare (`chance` 0.1 per system), owner picked from the kind (`LocationKind.owner_pool`, see "Hideout owners"), one small pirate station, a black market marker, a minefield placeholder, a small asteroid cluster, a debris field for the wreck graveyard. Never the arrival, never the start location.
- **Raiders at home.** The hideout spawns 4 raiders (chance 0.8) at its pirate station: the one placeholder raider (`axum-fighter-1`, `axum_fighter_patrol`, AI profile `default`). They loiter at the station and engage players in detection range. Existing AI only.
- **Belt raiders.** Unowned belts keep the 60 % chance of 3 raiders. Owned belts spawn none (spawn-table `owner: "none"`, `system-locations.md` §4.4).

## Free Raiders removed (user, 2026-12-30)

The `pirate` faction ("Free Raiders") does not exist. `rust_warlords` took its assets: its station modules
(`content/station_modules/pirate/`, so Rust has two module sets), its husk technologies, the belt raiders,
the cargo ambush (`EconomyConfig.ambush_faction`), the war husks (`WreckConfig.war_pirate_faction`) and its
enemies. The Skiff kit (`assets/blender/shipgen/pirate_skiff_*.py`) is a Rust asset. The pool has 3 owners,
so the owner of a given hideout can differ from before. Text below that names `pirate` is history.

## Hideout owners (2026-12-26)

- **Pool (proposal).** A hideout is owned by `maelstrom_syndicate`, `rust_warlords` or `corsair_fleet`
  (`LocationKind.owner_pool`). The pick is `hash([galaxy_seed, location id, "/kind_owner"])`, equal
  chance each (proposal). It uses no generation stream, so other seeded content does not move.
- **Station.** The hideout station is built from the owner's station kit (`system-stations.md` §6.1.4).
  An owner with `FactionData.hideout_stations` gets one of those fixed layouts (see "Corsair hideout").
- **Black market (proposal).** `FactionData.black_market` is true for the pool factions. Their
  stations trade as a black market and take no contracts. Code names no faction id.
- **Hideout rules (proposal).** A hideout of any owner is never the arrival, never the start hub and
  never a start location (`SiteGenerator.is_hideout`). Cargo ambushes treat it as pirate space.
- **Guards (proposal).** Each owner has its own `ships` entries in the kind, filtered by `owner`, at the
  `pirate_outpost` site, AI profile `default`. No code names a clan. Each entry rolls its own `chance`:

  | Owner | Ships | Chance |
  |---|---|---|
  | `maelstrom_syndicate` | 3 Spark / 2 Splice / 1 Overclock | 0.8 / 0.8 / 0.3 |
  | `rust_warlords` | 3 Scrapper / 2 Pursuer / 1 War-Rig | 0.8 / 0.8 / 0.3 |
  | `corsair_fleet` | 3 Skiff / 2 Cutter / 1 Sloop | 0.8 / 0.8 / 0.3 |

  The clans have no commander doctrine. Each ship uses the single-ship AI.
- **Note.** Clans can also own a whole populated system (system owner rule). Their outposts there now
  use the clan kit and trade as a black market.

## Corsair hideout: two layouts (2026-12-27)

User: sea-style pirates make their homes on very large asteroids, like a skull island. Flying into
rocks and dwellings inside them is a later idea (`docs/ideas/asteroid-dwellings.md`), not built.
The choices below are proposals.

### Layout A: the skull cove (`corsair_station_a`)

- **Rock (proposal).** The station core `corsair_core_skull` is the rock: 400 x 450 m, about 40 m
  above the play plane. From above it is a skull: two eye hollows with fires, a nose hole, teeth, and
  two jaws round a cove that opens to +Z. The village (gun towers, sail masts, shacks, lanterns,
  jetties) sits on the rock. No parked ships.
- **Solid.** The core footprint is U shaped (`cells`), so the cove is free. The rock has three convex
  hitboxes (cranium, two jaws). It is the station's static body: ships cannot pass it.
- **Dock.** One module `corsair_cove_pier` in the cove with one landing berth (up to corvette). The
  lane leaves the cove to +Z. Docking, services and the black market are the normal station rules.

### Layout B: the base on the flank (`corsair_station_b`)

User: "another variation where is just stuck to the side of a very large asteroid."

- **Rock.** The core `corsair_core_flank` has no model. It is a generated asteroid (user,
  2026-12-27: the same technique as the other asteroids): `AsteroidMeshBuilder.large_mesh(station key,
  galaxy seed)`, with the asteroid shader and the rock colour of the system. So each hideout has its
  own rock, the same on the server and a client.
- **Module data** (`StationModuleDefinition`, "Generated rock"): `rock_radius_m` 340 (bounding
  radius), `rock_height_scale` 0.5 (keeps the top under the camera), `rock_face`,
  `rock_face_width_m`, `rock_face_heights` (the volume of the base), `rock_turns` 48, `rock_braces`,
  `rock_brace_model`, `rock_embed_m`. All values are proposals. Built by `StationRock`.
- **Seating.** Of `rock_turns` turns, the one with the flattest face toward the base is used. The rock
  is then moved until its farthest surface point in the base volume is 0.5 m behind the back edge of
  the deck: the rock buries no part of the base.
- **Contact.** Each `rock_braces` entry casts a ray from the back or underside of the deck to the real
  surface (`AsteroidMeshBuilder.surface_faces`). A strut (`brace_segment`) or a gangway
  (`brace_walk`) reaches that point and ends in an anchor plate. A sloped strut that misses goes
  level. Five gangways and five under struts. Their length follows the rock (to about 200 m).
- **Collision.** The triangles of the drawn surface (static concave shape), and one box per gangway.
- **Base (proposal).** `corsair_flank_deck` (300 x 100 m) on the +Z side: deck, houses, cargo crane,
  two gun towers.
- **Dock.** Two `corsair_cove_pier` modules under the deck, two landing berths.

### Both layouts

- **Fixed layout.** `corsair_fleet.tres` has `hideout_stations = [corsair_station_a,
  corsair_station_b, corsair_hollow_small]` (`content/stations/`; the hollow layout is a hollow
  asteroid, `system-hollow_asteroid.md`; `rust_warlords.tres` lists `rust_station_a` and
  `rust_hollow_large`, 2026-12-27). In a hideout location, `LocationSpawner.tables_of` picks
  one with `hash([galaxy_seed, location id, "/hideout_layout"])` and puts it on the station entry (a
  site's own `station_id` wins). Outposts in Corsair-owned populated systems do not use it: no
  station role lists a Corsair core, so they keep the fallback kit. Code names no faction id.
- **Rock colour.** A module mesh whose name ends with `_rock` keeps its own vertex colours.
- **Guards.** Same rules as the other owners, plus the spawn-entry key `min_radius` = 450 m, so no
  guard starts inside the rock.
- **Effect on seeded content.** The pool has 4 owners now, so the owner of a given hideout can differ
  from before. Positions, sites and all other locations do not move.
- **Test.** `test_hub/corsair_1` ("Test Corsair Hideout", A) and `test_hub/corsair_2` ("Test Corsair
  Flank", B).

## Open (to flesh out)

- Raids (`pirate-presence.md`): pirates warp from their controlled systems into nearby lawless or unsecured systems. Open: spawn rules, the cap per region, which systems are sources and targets, when a system counts as unsecured.
- Hideout placement "far from civilization": needs the `lawlessness` stat (`system-sites.md` §12 point 14); then an `any_of` condition replaces the flat chance.
- More ship roles from the Corsair kit (`faction-pirate.md`: skiff to man-o'-war) to replace the placeholder raider.
- Pirate station behaviour: docking rules for players, black market (`system-sites.md` §12 point 10), turret platforms, patrol checkpoint.
- Minefield damage (`system-sites_hazard.md`).
- Faction relations: hostility is the `enemies` group and the `player` detection group today, not faction data.

## To confirm: raider repopulation (user idea, 2026-12-16)

Raiders at a hideout may refill by economy tick, capped, with the same catch-up count as natural sites (`system-sites_natural.md` §4). Saved state: `system-saving.md` §3. Confirm when pirate presence is fleshed out.
