# Exploration Locations
*Tier 3 — Spec for the sites system. Status: kinds built (S10a, 2026-12-16); experience and landing rewards not built (S10b, waits for the experience design). Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Whole locations that exist to be found: natural wonder, strange planet, rogue body, spatial rift. One location kind per wonder (`system-sites.md` §5.1): `strange_planet`, `rogue_body`, `natural_wonder`, `spatial_rift`.

## Decided

- **Same planet rules (user, 2026-12-24).** A strange planet and a rogue body follow the same rules as any other planet, also for the location angle: the planet can be outside the camera view. The location is what is special.
- **A body spawns its location (rule 12).** A strange planet and a rogue body are bodies that the system generator places. The body's planet type names its location kind. A location never spawns a body.
- **A natural wonder and a spatial rift are placed by chance** in a system. They are not tied to a body.
- **Contents.** One landmark site, a few natural sites, no population-driven sites.
- **Owner.** None. The kinds have `population_factor` 0 and no fixed owner, so the system owner rule (`system-sites.md` §5 Owner) gives them none.
- **Never the arrival, never a forced hub.** `LocationKind.exploration = true` keeps a location of the kind out of the arrival pick (rule 10) and out of the search-start hub (§8).
- **Found.** Finding a site is the S4 discovery event: `site_discovered(peer_id, location_id, site_key, discover_xp)`, once per player and site. The landmark carries `discover_xp`.
- **Hidden.** The system map shows an exploration location only when the player has visited it (`PlayerState.knows_location`). Its sites are hidden until discovered (§6).
- A double star view is not discoverable: double stars exist in every background.

- **Props in exploration locations (user, 2026-12-17).** Exploration locations may hold a few props from the normal prop list (`system-sites_prop.md`): a research probe, a memorial buoy, a dead probe with a log. They add flavour and clues where the place already feels special; a dead probe can hint at the next wonder. They are entries in the kinds' site tables with small counts (built 2026-12-17: `research_probe`, `memorial_buoy`, `dead_probe` on `strange_planet`, `rogue_body`, `natural_wonder`, `spatial_rift`, base count 0.2 to 0.3, `own_stream`, so no other generation shifts; test locations in `test_hub`), so it is data only, and they follow the normal discovery rules. (Ancient gate locations stay natural only.)
- **Experience comes later (user, 2026-12-17).** Nothing here awards experience yet. `discover_xp` only rides on the signal.
- **Finding an exploration location** is the normal location discovery of `system-discovery.md`: a long scan pip, a clue, faction data. The special marker shows only after landing (decided before). Nothing separate (Claude's reading of the discovery spec; confirm).

## Generation (built S10a)

**Planet type to location kind.** `SolarSystemArchetype.planet_type_kinds` (`data/solar_system_archetypes.tres`): planet type → location kind id. A planet whose type is in the map gets only that `at_planet` kind. A planet whose type is not in the map gets every `at_planet` kind that is not a value of the map (today `planet_orbit`). So the default kind of a planet stays `planet_orbit`. Moons of a strange planet keep their `moon_orbit` locations.

**Own streams.** The bodies use their own RNG streams, so the archetype, star, planet and belt draws of every system stay the same:

1. **Strange planet.** Stream `hash(galaxy_seed + system_id + "/strange_planet")`. One draw: below `generation.strange_planet_chance`, a second draw picks one planet of the system; its `planet_type` becomes `strange_planet`. Its orbit, size and moons stay.
2. **Rogue body.** Stream `hash(galaxy_seed + system_id + "/rogue_body")`. One draw: below `generation.rogue_body_chance`, the stream draws an angle, a visual radius (`planet_visual_radius_min..max`) and a depth. The body has type `rogue_body`, no moons and no stations. It is appended as the last entry of `planets` after `SystemLayout.apply`, so the layout of the other bodies does not change. It sits outside every body and belt: orbit radius = the outermost Exclusion Zone or belt edge + its own zone + `belt_room`.

Authored systems (`content/systems/<id>/system.tres`) get neither body.

**Wonder and rift.** `natural_wonder` and `spatial_rift` use the `random` placement with `count` 1 and a `chance` (the kind's own RNG, `system-locations.md` §5.1), so they never move another location. `order` 62 and 63 (after every other kind; the body kinds have 60 and 61).

A system that rolls nothing is byte-identical to before. The golden file of `LocationKindCheck` changes only for a system that gets an exploration location.

## Placeholder values (tuned in play)

| Value | Where | Value |
|---|---|---|
| Strange planet chance per system | `solar_system_archetypes.tres` `generation.strange_planet_chance` | 0.002 |
| Rogue body chance per system | `generation.rogue_body_chance` | 0.001 |
| Natural wonder chance per system | `content/location_kinds/natural_wonder/kind.tres` `chance` | 0.003 |
| Spatial rift chance per system | `content/location_kinds/spatial_rift/kind.tres` `chance` | 0.001 |
| Wonder and rift distance from the star | kind `distance`, `distance_max` | 20 000 – 80 000 |
| Landmark sites | `content/sites/<kind>_landmark/site.tres` | category `natural`, `discover_xp` 100, not population-driven, no scene (marker only), `params.landmark = true` |
| Natural sites | kind `site_table` after the landmark | `asteroid_field`, `debris_field`, `ice_pocket` (`base_count` 0.3 – 0.8, at most 1 each) |
| Planet look | `data/planet_visuals.tres` | profiles `strange_planet`, `rogue_body` |

The landmark is the first weight of each table (`base_count` 1, at most 1), so it is site index 0.

## Strange planet: look and sites (user, 2026-12-18)

Status: planet look 1 and the unique sites are built (2026-12-24); planet look 2 (machine world) is not built.

- **What is special (user, 2026-12-24).** The background planet follows the same rules as any other planet, only with a strange look. The special part is what spawns in the location: other asteroids and unique sites. The location has no central object: `strange_planet_landmark` keeps only its data (`discover_xp`, map label, discovery event).
- **Two looks, chosen by the planet seed.** (1) Crystal and vein world: the current profile (dark body, teal glowing veins that pulse, teal and violet atmosphere). (2) Machine world: a new surface mode `machine` in the planet shader (`PlanetVisualProfile.surface_mode` 3): dark shiny metal panels laid out as rectangular blocks, teal seams glowing in the gaps, a strong specular highlight and rim light from the star (there is nothing to reflect in black space, so the shine comes from the star light and the shader). Both keep one location kind and one site table.
- **Unique sites** (only in the strange planet kind's site table, own streams; kit `strange`, `system-sites_kits.md`; dark crystal with teal light):
  - **Crystal field** (`crystal_field`): 45 loose crystal clusters in a 450 m circle. A destroyed cluster drops `strange_crystal`, a good found only here; trade hubs buy it.
  - **Crystal spire** (`crystal_spire`): one formation about 300 m wide, always on the map. A navigation point.
  - **Crystal labyrinth** (`crystal_labyrinth`): two rings of crystal wall (radius 125 m and 235 m) with gaps round a bright heart. An obstacle to fly through; the heart gives nothing yet.
  - **Leviathan ribs** (`leviathan_ribs`): the ribs and horned skull of a dead giant, about 600 m long. A lane inside the ribs is open.
  - **Mote veil** (`mote_veil`): a patch of violet haze and twinkling teal motes, radius 1600 m. A hazard zone of kind `drag` with `drag_max` 0, so it has no effect on ships.
- **Strange asteroids** in strange systems: `system-asteroids.md` (Types).
- **Strange system:** a system with a planet of type `strange_planet`.

## Rogue body: look and sites (Claude's design, user said "go with it", 2026-12-18)

Status: built 2026-12-24 (planet look, light angle, ice shard field, frozen wreck, no landmark mesh); vapor vent, star energy and slow blue dust are not built. Mood: cold, dark and silent (not strange, not dangerous).

- **What is special.** As for the strange planet: a normal background planet with its own look; the sites make the location special. `rogue_body_landmark` keeps only its data (`discover_xp`, map label, discovery event) and has no 3D mesh; the cylinder goes.
- **Planet look** (`data/planet_visuals.tres`, profile `rogue_body`, data only): almost black rock, a faint ice-blue shine on the limb (thin cold atmosphere shell, very low density, no glow), larger pale polar caps (`polar_extent` up from 0.3). No emissive features: glow belongs to the strange planet and the wonders.
- **Light.** The kind sets `override_light_elevation` with `light_min_elevation_deg` 0 (`system-locations.md` §4.5): the star light runs along the play plane, so ships and rocks are dark silhouettes with a thin bright edge. Star light energy is lowered for this kind (data). No new code.
- **Unique sites** (only in this kind's site table, small counts, own stream): **ice shard field** (a cluster of the `ice` asteroid type of `system-asteroids.md`, soft blue-white shine, good `water_ice`), **frozen wreck** (a derelict husk with a frost look: pale rim and specular, no lights; site `derelict_ship` with a `frost` look value), **vapor vent** (a slow plume of cold vapor `GPUParticles3D` drifting in the dark; no collision, no damage, no gameplay effect). Dust in the location is faint blue-white and slow.
- **Sound.** None added. Silence is part of the mood.
- **Data.** Planet profile values, the kind's lighting override and star energy, the three site `.tres` files and their entries in the kind's site table.

## Spatial rift: look (Claude's design, 2026-12-24)

A tear in space, standing upright at the landmark, about 240 m long and 50 m wide. A jagged bright edge (violet to white) round a dark window that shows warped, shifted stars. Slow drifting shards and dust move into it. It is the strongest glow of its location. Class `SpatialRift` (`gameplay/world/SpatialRift.gd`), child of the landmark `SiteBody` (`shape` `rift`). It is a picture only: no collision, no damage. Values are in the site's `params.entity`.

## Not built yet

- Prop entries in the four kinds' site tables (small counts, placeholder).
- The landing reward and the special marker (with the experience design).

## Open (S10b and later)

- **Landing reward.** "Landing gives points" (user). What a landing is and what it gives wait for the experience design (`system-sites.md` §12 point 6).
- **Special marker** after landing: waits for the same design.
- Experience design (points, what they unlock). `discover_xp` rides on the signal; nothing awards it.
- The wonders: art, background, events, landmark scenes.
- Strange moons (the idea says "strange planet or moon"): not generated.
