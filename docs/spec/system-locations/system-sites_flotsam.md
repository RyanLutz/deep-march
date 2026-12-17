# Flotsam
*Tier 3 — Starter spec for the sites system. Status: decided 2026-12-17 (user interview), not built. Parent: `system-sites.md`. Related: `system-sites_prop.md`, `system-sites_derelict.md`, `system-sites_natural.md` §4 (the tick catch-up), `system-saving/system-saving.md`, `docs/ideas/system-events.md`.*

## 1. What flotsam is

Flotsam is a loose thing in a location that is **not a site**. A site is fixed: it is seeded, in the same place on every visit, can be discovered and shows on the map. Flotsam is placed **randomly each time a location is created**, has no map marker, gives no discovery experience, and is gone once taken. The reason (user, 2026-12-17): if a crate always sits in the same spot, players learn the spots and farm them. Random placement removes the spot to learn.

## 2. What is flotsam

| Flotsam | Gives |
|---|---|
| Cargo container | A small amount of goods, picked from the location's goods by seed |
| Cargo drop or pod cluster | More goods than a container |
| Escape pod | A survivor: a small credit payment or a clue to another location |
| Smuggler cache | Better goods. Hidden until a scan finds it. Pirate locations hold more |
| War husk | A wreck from combat. Rules in `system-sites_derelict.md`. Created by the war rate |

Not flotsam: asteroid clusters, very large asteroids, derelict ships, wreck clusters and graveyards, beacons, ruins, gates and landmarks. These are sites. The comet is an event (`docs/ideas/system-events.md`).

## 3. Data

`FlotsamDefinition` (`content/flotsam/<id>/flotsam.tres`, new): `id`, `display_name`, `entity` (the body, as for site bodies), `reward` (goods table, credits or a clue; data), `hidden_until_scanned` (bool).

`LocationKind.flotsam_table: Array[FlotsamWeight]` (new): `flotsam_id`, `cap` (the most that a location holds), `repop_per_tick`, `start_fraction` (the share of the cap on a first visit), and `modifiers` (the same `SiteModifier` stats as sites). All values are data.

## 4. Rules

1. **Placement:** random inside the location area, away from stations and sites. Positions are not deterministic across visits, by design. A test passes its own seed.
2. **State:** per location and per flotsam type, only a **count** and a **last tick** are saved (`system-saving.md` §3). Store built (Build 1): `SiteStateStore` row `<location id>#flotsam:<flotsam id>` (`system-sites_natural.md` §4); `start_fraction × cap` is the `start` argument. No positions. The exception is the war husk, which has an identity (ship class, owner, cargo left): it is saved as a record without a position.
3. **Catch-up:** as for natural sites (`system-sites_natural.md` §4). When the last player leaves, the count and the tick are stored. On entry the count rises by `ticks × repop_per_tick` up to the cap, and the objects are scattered at random spots. A location with a player in it is not updated. A first visit starts at `start_fraction × cap`.
4. **Taking:** taking an object lowers the count by one. An object is taken once.
5. **No discovery record:** flotsam is not in `discovered_sites` and gives no `discover_xp`. A scan can show it as a pip. A hidden type (smuggler cache) shows only after a scan.
6. **War husks:** the war rate (`system-sites_derelict.md`) adds husks as flotsam, with a ship class and owner, up to the cap.

## 5. Built so far

The shared count and tick store (`SiteStateStore`, Build 1, `system-sites_natural.md` §4). No flotsam yet. In S12 the container and escape pod were built as **site** bodies (`content/sites/container_prop`, `escape_pod_prop`). They must move to flotsam when this is built (todo).

## 6. Open

- Values: caps, `repop_per_tick`, `start_fraction`, reward amounts.
- How a pod clue is picked and what a rescue contact becomes.
- How a player takes flotsam (fly into it, a pickup key, a tractor) and cargo space.
- Whether flotsam is visible without a scan or only as a contact in range.
- Events and flotsam: whether an event can add flotsam (`system-events.md`).
