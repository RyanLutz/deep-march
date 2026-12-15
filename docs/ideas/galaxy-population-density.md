# Galaxy population density and reach

Status: raw (user, 2026-12-15). Not decided, not built.

## Reach

- Civilization must be hard to find. At the start only about 3 to 6 systems are reachable. Today the galaxy map spec counts about 2 000 reachable stars in one jump range, which is far too many (user).
- Better ships unlock more range. Reach is based on a radius.

- Jump gates (user, 2026-12-15): about 100 in the galaxy. They cross vast swaths the normal jump range cannot. See [location contents](location-contents.md).

## Population density map

- Population density is not even. It comes from a noise map.
- Idea (user): Voronoi noise. Population collapses into the bands, or the space between cells, of a Voronoi map, subtracted from the star density map. The centers of the spiral arms are denser than the gaps between them.
- The center of the galaxy is occluded, so it stays unknown.
- A larger, zoomed noise map controls how factions are spread at the start.

## Links

- Sites spec: `docs/spec/system-locations/system-sites.md` §7 reads `population_density(system)` (0 to 1) from this map. Until this map exists, the value is flat.
- Galaxy map spec: `system-galaxy_map.md` (jump range, NEARBY list).
- [Start systems](multiplayer-start-systems.md) and [faction presence](pirate-presence.md).

## Questions (Claude)

- Does reach grow with ship upgrades only, or also with fuel and discovered gates?
- Does the density map change when the player builds stations (see [station construction](station-construction.md))?
