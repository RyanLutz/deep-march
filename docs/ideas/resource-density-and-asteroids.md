# Resource density and asteroids

Status: raw. Source: user, 2026-12-18. The user remembers an earlier design talk (3+ months ago) that is not in this repo or in the session logs from 2026-12-04 on. This file records it again from the user's memory, so it is not lost.

## What the user wants

- **Resource density map.** A noise map at galaxy level gives each system a resource density value. It is similar to the inverse of the population map, but not the same. It drives the density and the value of the resource spawns in the system and in its locations.
- **Shared asteroid meshes.** On system load, 8 or 12 unique asteroid meshes are generated and used for all the small asteroids, at various sizes.
- **Meshes from a signed distance field (SDF).** General rules plus the seed build each mesh. An asteroid shows a little metal and a lot of rock. The ratio changes with the resource richness.
- **Richness varies inside a site.** Asteroids vary in richness, but a site skews one way or the other. Density of asteroids also varies with resource richness.
- **Strange asteroids** (crystals sticking out, or veins) spawn in strange systems (systems with a strange planet).

## Claude's notes (suggestions, not decided)

- The sites spec already has a location richness (`system-sites_natural.md` §4). Today it is a placeholder: `belt_density` times a per-kind factor. The resource map would replace the placeholder.
- Resource density of a system could be a blend of (1 - population density) and its own noise. The blend weight is data.
- A pasted note from the user (a Google answer) describes a raymarched SDF shader on a bounding box. It suits a few hero objects. It does not suit hundreds of asteroids (cost per pixel, no depth or shadow or glow fit, collision does not match). The mesh approach is in `docs/spec/system-asteroids/system-asteroids.md`. The SDF functions in the note (noise lumps, smooth subtraction for craters) are reused there.

## Open

- Where the resource map lives (galaxy generation spec) and its blend weight.
- Whether a system's richness also changes what goods appear, not only how much.

## Links

- Spec (draft): `docs/spec/system-asteroids/system-asteroids.md`
- `docs/ideas/galaxy-population-density.md`, `docs/ideas/mining.md`
