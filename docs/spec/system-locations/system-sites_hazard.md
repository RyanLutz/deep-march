# Hazard Sites
*Tier 3 — Starter spec for the sites system. Status: fleshed out 2026-12-17 (user interview); only the S6 minefield marker is built. Not built. Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Sites that hurt or hinder: minefield, radiation or ion storm zone. Category `hazard`. Natural (ignore local population); the storm overlaps the nebula idea.

## Decided

- A minefield is a field of mines that explode near a ship. Pirate hideouts use it as a defense. Damage goes through the damage system (`system-weapons`).
- A radiation or ion storm zone affects sensors and shields inside its area. It overlaps the system nebula foreground (`system-nebula.md` §9, a thick cloud that affects detection radius). Settle which owns it before building.

## Decisions (user, 2026-12-17)

First hazard set, each acting through existing systems:

| Hazard | Effect |
|---|---|
| Minefield | Small bodies that explode when a ship comes close. Damage goes through the damage system. Used by pirate hideouts and some wreck fields. A scan shows the mines |
| Ion storm | **An event inside a nebula cloud**, not a site (user). While it lasts, in the storm area, it cuts sensor range and weakens shield recharge. See `docs/ideas/system-events.md` and `system-nebula.md` |
| Radiation zone | Slow hull damage over time inside the zone, so a ship does not linger |
| Gas or plasma cloud | Drag that slows a ship inside it. Near gas giants, where gas pockets live |

### Mines (user, 2026-12-17)

- A mine sits still and has a **trigger radius**. It explodes when a ship comes within that radius. Damage and blast radius are data.
- Mines are hidden from the eye at long range and from the map. A **scan** shows them.
- Shooting a mine sets it off early, so a patient player can clear a field from a distance.
- Hideouts get dense fields near their station.
- Exploded mines are not replaced at once. The field refills by tick catch-up like an asteroid cluster (`system-sites_natural.md` §4).

The nebula itself is not a hazard site. The nebula spec owns the thick foreground cloud (`system-nebula.md` §7, "later"); the nebula spec is a draft with open points (§9) and must be settled with the events idea (todo).

### Where hazards appear (user, 2026-12-17)

| Hazard | Where |
|---|---|
| Minefield | Pirate hideouts, wreck fields, a few belts: places where something is worth protecting |
| Radiation zone | Near neutron stars and blue giants, in some spatial rifts, near a reactor wreck |
| Gas or plasma cloud | Locations around gas giants, where gas pockets live |
| Ion storm | An event inside nebula clouds. Only in systems with a nebula strength above 0; a stronger nebula gets more |

Each hazard (except the ion storm) is a site in the site tables of the location kinds, so counts are data set by the same modifiers as other sites (star type, nebula strength, belt density). Natural locations away from people get more; populated locations get almost none. A hazard acts on every ship in its area, AI ships included.

## Placeholder first

Built (S6): site `minefield` (category `hazard`, `params.placeholder = true`) in the `pirate_hideout` site table (`system-sites.md` §5.1). It is a marker only: no mines, no damage.


A minefield is a ring of small bodies that deal damage on contact. A storm zone is a circle with a visual tint and a sensor range penalty.

## Not built yet

1. Mines: bodies with a trigger radius, damage through the damage system, scan reveals them, shooting detonates them, refill by tick.
2. The radiation zone and the gas or plasma cloud as site zones with their effects (hull damage over time; drag).
3. Site table entries per kind (counts and modifiers) and the nebula strength modifier.
4. The ion storm: with the events system and the nebula foreground.

## Open

- Values: trigger and blast radius, damage, drag and hull damage rates, counts per kind.
- How a zone looks (tint, particles) and how it shows on the map.
- Overlap with the nebula foreground and who owns the storm effect (`system-nebula.md` §7, §9).
- Whether a hazard can be seen before a scan, other than mines.
