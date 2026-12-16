# Natural Sites
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. Placeholder entities built S12 (2026-12-16). Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Sites that are part of the place and need no people: asteroid cluster, very large asteroid, debris field, ice or gas pocket, comet or ice chunk. Category `natural`. All ignore local population (`population_driven = false`); counts come from `base_count` and the modifiers `belt_density`, `nebula_strength`, `star_type`, `owner`.

## Decided

| Site | Notes |
|---|---|
| Asteroid cluster | Today's `asteroids` spawn-table entry becomes this site. Small in planet and moon orbits, dense in belts |
| Very large asteroid | A unique asteroid type. A drilling or extraction station (mining rig) can be placed on it. A derelict asteroid base can be inside one (`system-sites_derelict.md`) |
| Debris field | Today's `Debris`. A loose field of wreck fragments |
| Ice or gas pocket | A small cloud to harvest for fuel. Gas pockets near gas giants. Harvest rules come with the mining idea (`docs/ideas/mining.md`) |
| Comet or ice chunk | A moving ice body to harvest. It moves by physics only |

Natural sites are placed like today's asteroid fields (`system-locations.md` §4.4): an area around a centre, kept clear of stations.

## Placeholder first (built S12, 2026-12-16)

Site entities: the common rules are in `system-sites.md` §6.1 (spawn path, scatter, budget, replication). All visuals
are placeholders (primitive meshes, no new art). Every value below is in the site's `params.entity`
(`content/sites/<id>/site.tres`) and tuned in play.

| Site | Entity |
|---|---|
| `asteroid_cluster_small` | 8 `Asteroid` bodies within 1 200 m of the site (`size_weights` large 0.1, medium 0.35, small 0.55) |
| `asteroid_cluster_dense` | 40 `Asteroid` bodies within 2 400 m (belt-like; large 0.15, medium 0.35, small 0.5) |
| `very_large_asteroid` | 1 `Asteroid` at the site, tier `large`, `scale` 6 (radius 54 m), `hp` 20 000, `mass` 20 000 (static-ish). No mining rig yet |
| `debris_field` | 20 box pieces with the `Debris` fragment size x 3 (4.5 x 1.5 x 3 m), dull brown, hp 30, within 800 m. Bodies that stay (unlike the fading `Debris` of a destroyed asteroid) |
| `ice_pocket` | 6 `Asteroid` bodies (small 0.6, medium 0.4) within 600 m, tinted pale blue; `harvest: true` does nothing yet |
| Landmarks (`*_landmark`, exploration kinds) | A beacon: a frozen cylinder (radius 10 m, height 60 m, glowing tint) at the site |

Kind spawn tables (S12): `planet_orbit`, `moon_orbit` and `belt` lost their kind-level `asteroids` entry. Their
asteroid cluster sites give the asteroids now; there is no double spawn. The belt keeps no separate field: its
`asteroid_cluster_dense` weight (`base_count` 1.5) always gives 1 or 2 dense clusters (40 to 80 asteroids; the old
field had 40, scaled by belt density up to 100). The density scaling of the old entry has no effect now; a
`belt_density` modifier on the cluster weight can take its place (tuned in play). Authored locations keep their own `asteroids` entries. `deep_space`, `pirate_hideout` and the
exploration kinds had no `asteroids` entry.

## Open (to flesh out)

- Hit points, scale and harvest amounts of the very large asteroid.
- How a mining rig attaches to a very large asteroid (physics, no teleport).
- Harvest rules and goods (`mining.md`, `economy.md`).
- Whether a comet moves along a path (a `traffic` site) or by free flight.
