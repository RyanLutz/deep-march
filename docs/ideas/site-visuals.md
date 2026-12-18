# Site visuals

Status: raw (user, 2026-12-18). Nothing is decided. Do after the Godot 4.8 upgrade and the native feature audit (`docs/todo.md`, next phase).

## User's idea
- Continue the sites and ambience work, now with a focus on visuals, since the data objects are set up.
- Every site, prop, hazard, gate and wonder uses placeholder shapes today. The art list is in `docs/todo.md` ("Art to build or buy").

## Open (Claude's questions, to ask in an interview)
- Which sites matter most for the first visual pass (what the player sees most: asteroids, wrecks, gates, stations)?
- Look: stylised or realistic, one palette per faction or per location kind?
- Built in Blender with the shipbuilding skill, bought, or generated in Godot (shaders, particles)?
- Hazard looks (mines, radiation, gas, ion storm) and how they show on the maps.

## Decisions and proposals (2026-12-18)

Style rule (Claude's proposal, the user went on with it; confirm): five categories by what the player must learn. **Hazard:** one hue per hazard and one motion per hazard. **Faction structure:** faction kit and colour, lights on means active. **Derelict and dead:** grey, no lights or failing lights. **Natural:** star light only, no glow, resource shows as a tint. **Wonder and ancient:** the only things with strong glow and unusual colour. Rules for all: readable as one coloured mark at map range; only hazards and wonders glow; size matches the gameplay radius; map windows keep their grey and wire look; a scan makes a site brighter and never adds a new colour.

Done so far:
- Hazards: radiation zone, gas cloud, mine (`system-sites_hazard.md`, built 2026-12-18; the gas fog works only below 2000 m, high zoom open).
- Strange planet: planet is the landmark, two looks, unique sites (`system-exploration.md`).
- Asteroids: generated SDF meshes, richness and types (`system-asteroids.md`, draft).
Next: rogue body, natural wonder, spatial rift (they share one cylinder today), then the pirate hideout, small sites, gates and stations.
