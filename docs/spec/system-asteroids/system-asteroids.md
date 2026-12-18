# Asteroids: generated meshes, richness and types
*Tier 3 — Draft, 2026-12-18 (user interview). Status: built (first look, to be tuned by hand), 2026-12-18. Parent: `system-locations/system-sites_natural.md` (sites, richness, goods) and `system-locations/system-sites.md` (§6.1 site objects). Idea: `docs/ideas/resource-density-and-asteroids.md`. Replaces the placeholder sphere of `Asteroid.setup_mesh` (todo, user 2026-12-02: "improve visual fidelity").*

Rules of the parent specs apply: the server owns bodies, a client replica is a picture, ships and asteroids stay on the XZ plane, every tunable is data.

## Scope

How an asteroid looks and how its richness is set. Not in scope: mining, harvest, destruction, debris (see `system-sites_natural.md`, `docs/ideas/mining.md`).

## Today (as built)

`Asteroid.setup_mesh` makes a `SphereMesh` (radius 5 × tier scale) with one flat grey material and a `SphereShape3D`. `SiteBody.setup_mesh` makes primitives (`sphere`, `box`, `cylinder`, `torus`, `husk`) and one tint for the whole body. Backdrop rocks are 7-segment spheres in a `MultiMesh`. No mesh is generated.

## Decisions (user, 2026-12-18)

1. **Shared meshes per system.** On system load the game builds `mesh_count` (data, 8 to 12) unique asteroid meshes. Every small and medium asteroid of the system uses one of them, at a size set by its tier. Seed: `hash(galaxy_seed + system_id + "/asteroid_meshes")`, so server and clients build the same shapes.
2. **Built from a signed distance field (SDF), meshed on the CPU.** General rules plus the seed give each shape (below). A raymarched shader on a bounding box is not used for fields: it costs per pixel for every asteroid on screen, it does not write depth, shadows or glow the way a mesh does, and its collision would not match. (It may suit one hero object later.)
3. **Metal and rock.** An asteroid shows a lot of rock and a little metal. The share follows its richness.
4. **Richness varies inside a site.** A site leans rich or poor. Each asteroid varies around that lean.
5. **Strange asteroids** (crystals, veins) spawn in strange systems: a system with a planet of type `strange_planet` (`system-exploration.md`).

## Mesh generation

**Field.** `sdf(p)` for a unit asteroid, in a cube of side `domain` (about 3):
- Base: an ellipsoid with a seeded axis ratio in `1 .. axis_ratio_max`.
- Lumps: 1 to `lump_max` smaller ellipsoids joined with a smooth union (`lump_smooth`).
- Roughness: `FastNoiseLite` 3D at two scales, `noise_amp` and `noise_amp_fine` (seed from the mesh seed).
- Craters: `crater_count` spheres removed with a smooth subtraction (`crater_smooth`).
- Strange variant: `spike_count` thin capsules joined at random points of the surface (crystals).

**Mesher.** Surface nets on a grid of `grid_n` cells per side (24, data) in GDScript (C# is only for `ProjectileManager`). The vertex of a cell that crosses the surface is the mean of its edge crossings; normals come from the SDF gradient (central differences). Output through `SurfaceTool` to an `ArrayMesh`. Godot has no built-in SDF mesher (SDFGI is a lighting feature), so the mesher is ours. Build on a worker thread (`WorkerThreadPool`); the location waits for the system's meshes before it shows asteroids.

**Material channels, baked in vertex colour.** R = `metal_mask` (a second noise field, 0..1, patches and veins of metal). G = `vein_mask` (a thin band of noise, strange variant only). The mesh is shared; no per-asteroid mesh data.

**Collision.** Server only. A `ConvexPolygonShape3D` from `Mesh.create_convex_shape(true, true)` of the mesh scaled to the tier size (physics shapes do not scale, so one shape per mesh and tier, cached). Replaces the `SphereShape3D`. `nav_radius` stays the radius of the bounding circle.

**The very large asteroid** is one unique mesh from its own seed (`hash(site_key)`) at a larger `grid_n` (data).

**Dedicated server.** Builds the meshes (it needs them for collision) and draws nothing.

## Look: one shader

`asteroid_rock.gdshader` (spatial, lit by the star light and the ambient light). Per-instance values (`set_instance_shader_parameter`): `richness` (0..1), `type_color` (rock tint), `vein_color`, `vein_glow`.
- Rock: dark, rough, dull.
- Metal: where `metal_mask` is above `1 - richness` (soft edge): brighter, lower roughness, glints. A richer asteroid shows more metal from the same mesh, so the player reads the richness before a scan. A scan shows the exact value.
- Strange: `vein_mask` bands glow (colour from the planet's strange profile, teal), crystals use a bright faint-emissive material. Strong glow and unusual colour are for wonders only (style rule, `docs/ideas/site-visuals.md`).
- One shared `ShaderMaterial`; no `StandardMaterial3D` per body.

## Richness

- **Location richness `L`** (0..1): as in `system-sites_natural.md` §4. Its source will become the resource density of the system (`docs/ideas/resource-density-and-asteroids.md`); until then the placeholder stays.
- **Site lean:** `lean` in -1..1 from the site's own stream (`hash(site_key + "/lean")`).
- **Asteroid richness:** `r_i = clamp(L + lean × lean_gain + gauss(0, spread), 0, 1)`, from the site stream and the object index, so it is the same on every peer. Carried in `look.richness` (the spawn message already carries the `look`, `system-netcode.md` §5.3).
- **Count:** unchanged: `population_max` follows `L` (§4). Density of the cluster follows richness through that value.
- **Drops:** units dropped = `drops[tier] × (drop_min + (1 - drop_min) × r_i)`.
- Values `lean_gain`, `spread`, `drop_min` in `data/asteroid_gen.tres` (see Built so far).

## Types

`look.asteroid_type` in the site `params.entity` (data): `rock` (default), `ice` (blue-white, soft shine, no metal channel; `ice_pocket`), `strange`. A system flag overrides: in a **strange system**, each natural-site asteroid of type `rock` is strange with chance `strange_fraction` (data, from its own stream), so belts show a mix. Sites with an explicit type (ice) keep it. Strange planet locations and the sites unique to them (`system-exploration.md`) use `strange` always.

## Data (`data/asteroid_gen.tres`)

`mesh_count`, `grid_n`, `grid_n_large`, `domain`, `axis_ratio_max`, `lump_max`, `lump_smooth`, `noise_amp`, `noise_amp_fine`, `crater_count`, `crater_smooth`, `spike_count`, `lean_gain`, `spread`, `drop_min`, `strange_fraction`, and tier scales (existing `asteroid_scale`).

## Built so far (2026-12-18)

- **Data:** `AsteroidGenConfig` (`core/resources/AsteroidGenConfig.gd`) saved as `data/asteroid_gen.tres`, loaded by path (not through `world_config.tres`). It holds every key of the Data section below (mesh and shape, roughness, craters, spikes, `lean_gain`, `spread`, `drop_min`, `strange_fraction`), plus `tri_max`, mask scales, `metal_full`, `metal_edge`, colours, roughness, glow, `convex_simplify`, `plain_richness` (richness of a spawn-table asteroid without a site). Tier scales stay in `world_config.asteroid_scale`.
- **Mesher:** `gameplay/world/AsteroidMeshBuilder.gd`: static, `build_arrays(seed, cfg, strange, grid_n)` is pure. Surface nets over the SDF (ellipsoid, smooth lumps, craters, noise only near the surface, cone spikes for strange), normals from the gradient, bounding radius 1. Output is an `ArrayMesh` from arrays (no `SurfaceTool`). Vertex colour R = metal, G = vein, B = crystal (spike mask, added: the crystals need their own mask). Each triangle is turned to face along its vertex normals (a twisted quad otherwise leaves a hole). Meshes of a system are cached by system id + galaxy seed + variant (`normal` / `strange`) and built on `WorkerThreadPool`; `LocationSpawner.run` starts the build and waits for it at the end; the first asteroid waits too.
- **Look:** `asteroid_rock.gdshader`, one shared `ShaderMaterial` (config values), per-instance `richness`, `type_color`, `metal_gain`, `gloss`, `vein_color`, `vein_glow` through `AsteroidMeshBuilder.apply_look` (not set on the dedicated server).
- **Bodies:** `Asteroid.setup_mesh` and `SiteBody` shape `sphere` without `tint` / `glow` use a shared mesh (index = hash of site key and object index; position for a plain asteroid), scaled by tier, with a convex shape cached per (mesh, size). Tinted spheres, box, cylinder, torus and husk are unchanged. `very_large_asteroid` has `unique_mesh` (own seed, `grid_n_large`).
- **Richness and types:** `LocationSpawner.site_objects_of` fills `look.richness`, `look.asteroid_type`, `look.obj_index` for natural sphere sites. Strange system = a planet or moon of type `strange_planet` in the system manifest (`SiteGenerator.has_strange_planet`; no new flag on `SystemData`, generated systems have none). Locations of kind `strange_planet` use `strange` always. `ice_pocket` is `asteroid_type = "ice"` (its tint is gone). `SiteBody.drop_units` follows the drop formula (rounded).
- **Measured (this machine, 12 meshes, grid 28):** about 75 ms a mesh, 380 ms for all 12 on the worker threads, about 1900 triangles a mesh, full convex hull about 420 points.
- **Checks:** `test/AsteroidMeshCheck.tscn`. Look lab: `test/AsteroidLab.tscn`. Metric `Asteroids.build_meshes` (request to first use).
- **Not built:** backdrop rocks reusing the meshes, level of detail, skipping the lower half, wonders with a hero shader, harvest by richness.

## Saved state

None. Meshes and richness come from seeds.

## Performance

New metric `Asteroids.build_meshes` (whole build, ms). Target (to be measured, not yet known): under 0.5 s for 12 meshes on a worker thread, no frame stall. Triangle budget per mesh: `tri_max` (data). Meshes are shared, so memory is `mesh_count` meshes per system.

## Build checks (`test/AsteroidMeshCheck.tscn`, headless)

Same seed gives the same vertex hash; `mesh_count` in range; each mesh is closed (no boundary edges) and under `tri_max`; the convex shape point count is under a limit; `metal_mask` covers 0..1; build time within the budget; richness of a site is the same on two builds; drops rise with richness; a strange system gives some strange asteroids and a normal system none.

## Open

- Grid size, triangle budget, crater and spike counts (tuned in play).
- `strange_fraction`.
- Skip the lower half of the mesh: asteroids only turn about Y and the camera looks down, but a tilting camera would show it.
- Backdrop rocks (`asteroid_field` layer) reusing these meshes.
- Looks for other types (carbonaceous, and so on).
- Level of detail for far asteroids.
