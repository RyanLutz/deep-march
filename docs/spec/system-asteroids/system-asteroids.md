# Asteroids: generated meshes, richness and types
*Tier 3 — Draft, 2026-12-18 (user interview); sizes doubled and field placement moved to `system-asteroid_fields.md` 2026-12-20. Status: built (first look, to be tuned by hand), 2026-12-18. Parent: `system-locations/system-sites_natural.md` (sites, richness, goods) and `system-locations/system-sites.md` (§6.1 site objects). Idea: `docs/ideas/resource-density-and-asteroids.md`. Replaces the placeholder sphere of `Asteroid.setup_mesh` (todo, user 2026-12-02: "improve visual fidelity").*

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

## Size (user, 2026-12-18)

Each asteroid has its own size inside its tier. Diameter ranges (data, `world_config.tres` `asteroid_size`): **small 10 to 20 m, medium 20 to 40 m, large 40 to 80 m** (doubled 2026-12-20 by the user; they were 5 to 40 m). Adjacent tiers touch at the boundary.

- **Steps.** The range is cut in `asteroid_size_steps` (5) equal steps, ends included: small 10, 12.5, 15, 17.5, 20 m; medium 20, 25, 30, 35, 40; large 40, 50, 60, 70, 80. The step is `posmod(hash([mesh_pick, 17]), steps)`, where `mesh_pick` is the value that already picks the shared mesh (site key and object index, or the spawn position). Server and clients get the same size, nothing is sent. Steps keep the collision shapes shared: one convex shape per (mesh, step), cached, at most `mesh_count` x tiers x steps (150).
- **Scale.** `scale_factor` = diameter / 10 (radius = 5 x scale_factor, as before). Visual and collision use the same step. No non-uniform stretch (the collision would not match).
- **Health.** `asteroid_hp[tier]` is the health at the middle of the tier range. Health = `asteroid_hp[tier] x (diameter / middle) ^ asteroid_hp_exponent` (3 = volume; data). A `look.hp` of a site object stays exact (no size scaling).
- **Drops.** Not decided (open).
- `asteroid_scale` in `world_config.tres` is removed. `very_large_asteroid` (unique mesh) and the site `scale` factor are unchanged.

## System rock colour (user, 2026-12-20)

Each system has one rock colour. Rocks of type `rock` in the play plane and the backdrop rocks (`system-locations.md` §4.5) use it, so a system looks like itself. Ice, strange and metal keep their colours.

- **Natural by construction.** The colour is not a free hue. The seed `hash(galaxy_seed + system_id + "/rock_color")` picks two entries of `rock_palette` (data, `AsteroidGenConfig`: charcoal, grey, brown, rust, tan-grey, slate, all dark and low in saturation) and a mix factor, then a small jitter in HSV (`rock_hue_jitter` 0.02, `rock_sat_jitter` 15 %, `rock_val_jitter` 20 %). A mix of two natural colours with a small jitter stays natural: no green, purple or bright colours can come out.
- **API.** `AsteroidMeshBuilder.rock_color(system_id, galaxy_seed)` (cached); `apply_look(mi, type, richness, rock_color)` takes it for type `rock`. Server and clients get the same colour from the same seed; nothing is sent or saved.
- **Check.** `AsteroidMeshCheck`: same seed same colour, every colour inside the natural limits (saturation under 0.5, value 0.10..0.34, and hue 0..0.14 or 0.5..0.68 whenever saturation is over 0.1), several systems give several colours.

## Mesh generation

**Field.** `sdf(p)` for a unit asteroid, in a cube of side `domain` (about 3):
- Base: an ellipsoid with a seeded axis ratio in `1 .. axis_ratio_max`.
- Lumps: 1 to `lump_max` smaller ellipsoids joined with a smooth union (`lump_smooth`).
- Roughness: `FastNoiseLite` 3D at two scales, `noise_amp` and `noise_amp_fine` (seed from the mesh seed).
- Craters: `crater_count` spheres removed with a smooth subtraction (`crater_smooth`).
- Strange variant: `spike_count` thin capsules joined at random points of the surface (crystals).

**Mesher.** Surface nets on a grid of `grid_n` cells per side (24, data) in GDScript (C# is only for `ProjectileManager`). The vertex of a cell that crosses the surface is the mean of its edge crossings; normals come from the SDF gradient (central differences). Output through `SurfaceTool` to an `ArrayMesh`. Godot has no built-in SDF mesher (SDFGI is a lighting feature), so the mesher is ours. Build on a worker thread (`WorkerThreadPool`); the location waits for the system's meshes before it shows asteroids.

**Mesher variants (2026-12-18, compare; `mesher` in `data/asteroid_gen.tres`, default `surface_nets`).** All four read the same `Field` genes (one seed gives one shape, lumps, craters, noise, spikes and metal field), so they compare fairly.
- `surface_nets`: the mesher above, no LOD.
- `surface_nets_lod` (A): surface nets at `grid_n_lod` (20) plus LODs.
- `radial_lod` (B): an icosphere (`ico_level`, 3 = 642 vertices, +1 for a very large asteroid); each vertex moves along its ray from the centre to the SDF zero (sphere tracing from outside, Newton steps from the neighbour estimate for new vertices). Adaptive refinement: an edge is split when its midpoint, moved to the surface, is further than `adapt_tolerance` from the linear midpoint, up to `adapt_max_level` rounds (edges are marked, so there are no cracks); capped by `tri_max`. Normals from the SDF gradient. Vertex colours as in surface nets. Limit: a ray meets a thin spike only if a vertex lies near its axis, so B draws strange spikes only as far as the density allows.
- `radial_two_shell` (C): one mesh, one surface, one index buffer. Shell 0 is the rock (as B, coarser: `rock_level_c`, spikes left out of the SDF). Shell 1 is the metal shell (rock and ice meshes) or crystals (strange meshes: a closed cone of `crystal_sides` sides per spike). **Vertex colour A is the shell id** (0 rock, 1 second shell); R = metal mask (rock) or metal height (metal shell), G = vein, B = crystal. The metal shell is a radial shell: radius = rock radius + (metal height - `metal_threshold`) x `metal_amplitude` - `metal_min_offset`, on an icosphere of `metal_level_c`. UV.x holds the mesh scale (1 / bounding radius before the scaling to 1). The shader lifts the metal shell along its direction by `richness` x `metal_gain` x (`metal_amplitude` x (`metal_threshold` - `metal_full`) + `metal_min_offset`) x UV.x, so a richer asteroid pushes more metal through the rock from the same mesh; at richness 0 the shell is under the rock by `metal_min_offset` (keep it above `adapt_tolerance`, or the shells z-fight). The seam is the depth test (sharp per pixel). The shader picks the metal or crystal look from the shell id; `shell_mode` (set from the mesher) switches the old metal-mask blend off. Ice keeps `metal_gain` 0: its metal shell stays hidden. The collision hull takes the envelope (rock, crystals, metal shell lifted at richness 1).

**LOD.** `lod_levels` (4) index arrays per mesh through the native `lods` of `ArrayMesh.add_surface_from_arrays` (the default is now `radial_two_shell`; `surface_nets` has none). Indices come from `ImporterMesh.generate_lods` (meshoptimizer, the model importer call; `SurfaceTool.generate_lod` is deprecated) with `lod_normal_merge_angle` (25). It keeps the vertices, so colours, shell ids and normals stay; each level has about half the triangles of the one before; levels that do not shrink are dropped. The key of a level is the size the engine gives it x `lod_key_scale` (the engine uses a level when key x scale / distance falls under `rendering/mesh_lod/lod_change/threshold_pixels` of pixels). See Measured (compare) for the threshold.

**Material channels, baked in vertex colour.** R = `metal_mask` (a second noise field, 0..1, patches and veins of metal). G = `vein_mask` (a thin band of noise, strange variant only). The mesh is shared; no per-asteroid mesh data.

**Collision.** Server only. A `ConvexPolygonShape3D` of the mesh scaled to the tier size (physics shapes do not scale, so one shape per mesh and tier, cached). Replaces the `SphereShape3D`. `nav_radius` stays the radius of the bounding circle. **Hull limit:** `hull_points_max` (80; 0 = the full convex hull): the points are the mesh vertex farthest along that many directions spread evenly over the sphere (at most that many, fewer after duplicates), taken from the envelope of the mesh (for the two-shell mesher: both shells). The hull of these points stays inside the full hull; `AsteroidMeshBuilder.hull_error` measures the gap (Hausdorff distance of the two hulls over 1500 directions; about 0.04 to 0.06 of the radius at 80 points). The full hull has 150 to 380 points and makes the physics step about 15 times slower in the bench.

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
- **Count and density:** a field site's rocks come from its radius and density (`system-asteroid_fields.md`); the old `entity.count` and `radius` scatter is gone for asteroid sites. `population_max` is the number of rocks the field makes.
- **Drops:** units dropped = `drops[tier] × (drop_min + (1 - drop_min) × r_i)`.
- Values `lean_gain`, `spread`, `drop_min` in `data/asteroid_gen.tres` (see Built so far).

## Types

`look.asteroid_type` in the site `params.entity` (data): `rock` (default), `ice` (blue-white, soft shine, no metal channel; `ice_pocket`), `strange`. A `rock` with crystalline ore is drawn as `crystalline` (crystal mesh set, plain colour, no glow; `system-mining.md` §4.5), so both mesh sets are built for each system. A system flag overrides: in a **strange system**, each natural-site asteroid of type `rock` is strange with chance `strange_fraction` (data, from its own stream), so belts show a mix. Sites with an explicit type (ice) keep it. Strange planet locations and the sites unique to them (`system-exploration.md`) use `strange` always.

## Data (`data/asteroid_gen.tres`)

`mesher`, `grid_n_lod`, `ico_level`, `adapt_tolerance`, `adapt_max_level`, `rock_level_c`, `metal_level_c`, `metal_amplitude`, `metal_threshold`, `metal_min_offset`, `crystal_sides`, `lod_levels`, `lod_normal_merge_angle`, `lod_key_scale`, `hull_points_max`, `mesh_count`, `grid_n`, `grid_n_large`, `domain`, `axis_ratio_max`, `lump_max`, `lump_smooth`, `noise_amp`, `noise_amp_fine`, `crater_count`, `crater_smooth`, `spike_count`, `lean_gain`, `spread`, `drop_min`, `strange_fraction`, and tier sizes (`world_config.asteroid_size`).

## Noise layers (user, 2026-12-18)

The default mesher is `radial_two_shell` for all types. Each shell has at most **two** noise layers and one blend. More layers only if two prove too few (the user wants to try without).

**Shells.** `rock_noise` (displaces the rock shell: today `noise_*` and `noise_*_fine`) and `metal_noise` (the metal mask and the metal shell height: today `metal_scale`). Both are an `AsteroidNoiseShell` resource in `AsteroidGenConfig`. The vein mask (strange) keeps its one noise. The crystal shell is cones, no noise.

**`AsteroidNoiseLayer`** (resource): `noise_type` (simplex_smooth, simplex, perlin, cellular, value, value_cubic), `fractal` (none, fbm, ridged, ping_pong), `octaves` 1 to 6, `gain`, `lacunarity`, `frequency`, `amplitude`, `shaping` (none, billow = 2|n| - 1, ridge = 1 - 2|n|), for cellular: `cellular_return` (cell_value, distance, distance2, distance2_sub = distance to the cell edge, which gives cracks) and `cellular_jitter`. The raw noise is clamped to -1..1 before shaping. Layer value `v = shaped noise x amplitude`. The seed of a layer is fixed by shell and layer index (as today: `mesh_seed + k x 7919`), so one asteroid seed gives one shape.

**`AsteroidNoiseShell`** (resource): `layer_a`, `layer_b`, `blend` (add, multiply, max, min), `blend_strength` 0 to 1 (`s`). Result:
- add: `v_a + s x v_b`
- multiply: `v_a x lerp(1, 0.5 + 0.5 x n_b, s)` (B is a 0..1 mask; its amplitude is not used)
- max: `lerp(v_a, max(v_a, v_b), s)`
- min: `lerp(v_a, min(v_a, v_b), s)`

Rock shell: the result is added to the SDF near the surface (as `noise_amp x n_coarse + noise_amp_fine x n_fine` today). `margin` = `|amp_a| + |amp_b|` + 2 cells (a bound for every blend). Metal shell: `metal = clamp(0.5 + result x 0.5 x metal_contrast, 0, 1)` (as today).

**Defaults reproduce today's look exactly** (same seeds, same triangle counts, determinism check stays). `FastNoiseLite` defaults to fbm with 5 octaves and the old rock noises used that, so: rock A simplex_smooth fbm 5 octaves f 1.4 amp 0.12, B simplex_smooth fbm 5 octaves f 4.5 amp 0.04, add, s 1. Metal A simplex_smooth fbm 2 octaves f 1.6 amp 1, B fbm 5 octaves f 4.0 amp 0, add, s 1. `noise_amp`, `noise_scale`, `noise_amp_fine`, `noise_scale_fine` and `metal_scale` leave `AsteroidGenConfig`.

**Lab panel** (`test/AsteroidLab`, test tool only): one slider, option list or toggle per exported setting of `AsteroidGenConfig` and of the four layers and two shells, built from the property list (hints give the ranges). A change rebuilds after 0.25 s (clear the mesh cache). The info line shows triangles, build time and hull points. Polygon budget settings are in the panel: `ico_level`, `metal_level_c`, `adapt_tolerance`, `lod_levels`, `hull_points_max`. Keys: P hides or shows the panel, Save writes `data/asteroid_gen.tres`, Reset reloads it. The panel never changes game code paths.

## Built so far (2026-12-18)

- **Data:** `AsteroidGenConfig` (`core/resources/AsteroidGenConfig.gd`) saved as `data/asteroid_gen.tres`, loaded by path (not through `world_config.tres`). It holds every key of the Data section below (mesh and shape, roughness, craters, spikes, `lean_gain`, `spread`, `drop_min`, `strange_fraction`), plus `tri_max`, mask scales, `metal_full`, `metal_edge`, colours, roughness, glow, `convex_simplify`, `plain_richness` (richness of a spawn-table asteroid without a site). Tier size ranges, steps and health exponent are in `world_config` (`asteroid_size`, `asteroid_size_steps`, `asteroid_hp_exponent`).
- **Mesher:** `gameplay/world/AsteroidMeshBuilder.gd`: static, `build_arrays(seed, cfg, strange, grid_n)` is pure. Surface nets over the SDF (ellipsoid, smooth lumps, craters, noise only near the surface, cone spikes for strange), normals from the gradient, bounding radius 1. Output is an `ArrayMesh` from arrays (no `SurfaceTool`). Vertex colour R = metal, G = vein, B = crystal (spike mask, added: the crystals need their own mask). Each triangle is turned to face along its vertex normals (a twisted quad otherwise leaves a hole). Meshes of a system are cached by system id + galaxy seed + variant (`normal` / `strange`) and built on `WorkerThreadPool`; `LocationSpawner.run` starts the build and waits for it at the end; the first asteroid waits too.
- **Look:** `asteroid_rock.gdshader`, one shared `ShaderMaterial` (config values), per-instance `richness`, `type_color`, `metal_gain`, `gloss`, `vein_color`, `vein_glow` through `AsteroidMeshBuilder.apply_look` (not set on the dedicated server).
- **Bodies:** `Asteroid.setup_mesh` and `SiteBody` shape `sphere` without `tint` / `glow` use a shared mesh (index = hash of site key and object index; position for a plain asteroid), scaled by tier, with a convex shape cached per (mesh, size). Tinted spheres, box, cylinder, torus and husk are unchanged. `very_large_asteroid` has `unique_mesh` (own seed, `grid_n_large`).
- **Richness and types:** `LocationSpawner.site_objects_of` fills `look.richness`, `look.asteroid_type`, `look.obj_index` for natural sphere sites. Strange system = a planet or moon of type `strange_planet` in the system manifest (`SiteGenerator.has_strange_planet`; no new flag on `SystemData`, generated systems have none). Locations of kind `strange_planet` use `strange` always. `ice_pocket` is `asteroid_type = "ice"` (its tint is gone). `SiteBody.drop_units` follows the drop formula (rounded).
- **Measured (this machine, 12 meshes, grid 28):** about 75 ms a mesh, 380 ms for all 12 on the worker threads, about 1900 triangles a mesh, full convex hull about 420 points.
- **Checks:** `test/AsteroidMeshCheck.tscn`. Look lab: `test/AsteroidLab.tscn`. Metric `Asteroids.build_meshes` (request to first use).
- **Noise layers (2026-12-18):** `AsteroidNoiseLayer` and `AsteroidNoiseShell` (`core/resources/`), `rock_noise` and `metal_noise` in `AsteroidGenConfig` (the old `noise_*` and `metal_scale` settings are gone). `AsteroidMeshBuilder.Field` builds its own `FastNoiseLite` per layer (`rock_a`, `rock_b`, `metal_a`, `metal_b`; seeds k = 1, 2, 3, 5; vein k = 4) and reads the shells through `AsteroidNoiseShell.value`; `metal_at(p)` gives the metal height. The default layers use `fractal = fbm`, 5 octaves (the `FastNoiseLite` default the old noises had; metal 2 octaves), so the defaults give the same meshes: triangle counts and vertex hashes equal for seeds 1 to 3, rock and strange, all four meshers. Lab: settings panel built from `get_property_list()`, P key, Save / Reset, `-- --demo-layers <dir>`. Check: `_check_noise` (old triangle counts, new noise types and all blends, displacement inside the margin).
- **Not built:** backdrop rocks reusing the meshes, skipping the lower half, wonders with a hero shader, harvest by richness.

## Measured (compare, 2026-12-18, this machine, 1280x720, display capped at 120 Hz so GPU time is the measure)

Rock meshes, 10 per set, build on one thread (`AsteroidBench`, `AsteroidLab`). GPU ms: 100 asteroids in the pilot camera (45 deg tilt, fov 75), no shadows, LOD threshold 1 px. Physics: 100 asteroids + 10 bumpers, 300 frames (the figures vary by about 30 % between runs).

| mesher | triangles LOD0/1/2 | build ms/mesh (strange) | hull points (gap) | GPU ms 200 m / 500 m | physics ms avg/max (full hull) |
|---|---|---|---|---|---|
| surface_nets | 1854 | 79 (128) | 74 (0.058) | 1.12 / 0.94 | 1.2 / 1.4 (17 / 78) |
| surface_nets_lod | 931/465/185 | 33 (51) | 70 (0.051) | 0.81 / 0.56 | 1.7 / 2.6 (25 / 117) |
| radial_lod | 1860/930/371 | 85 (211) | 66 (0.057) | 0.88 / 0.57 | 1.4-4.0 / 1.8-13.8 (28 / 132) |
| radial_two_shell | 2147/1072/428 | 46 (33) | 62 (0.032) | 0.94 / 0.61 | 1.4 / 1.8 (26 / 125) |

- **Hull limit:** 80 points make the physics step about 15 times cheaper than the full hull (150 to 380 points) and cost 0.03 to 0.06 of the radius at the hull surface.
- **LOD threshold** (`rendering/mesh_lod/lod_change/threshold_pixels`, default 1): the key of a level is its mean edge length, so a level is used when its edges project under that many pixels. Triangles drawn at 200 m, surface_nets_lod: 76k (1 px), 43k (2 px), 22k (4 px); at 500 m all asteroids are at LOD 2 from 4 px. In the pictures (`docs/screens/asteroids/compare/`, and `lod_px4/`) 2 px shows no difference at 200 or 500 m; 4 px starts to blur the coarse surface_nets_lod at 200 m. The project setting is not changed (it also acts on every other mesh with LODs); 2 is the value to use.
- **Two-shell and LOD:** `generate_lod` keeps the vertices, so shell ids and colours survive; the check proves that no LOD triangle mixes shells.

## Saved state

None. Meshes and richness come from seeds.

## Performance

New metric `Asteroids.build_meshes` (whole build, ms). Target (to be measured, not yet known): under 0.5 s for 12 meshes on a worker thread, no frame stall. Triangle budget per mesh: `tri_max` (data). Meshes are shared, so memory is `mesh_count` meshes per system.

## Build checks (`test/AsteroidMeshCheck.tscn`, headless)

Same seed gives the same vertex hash; `mesh_count` in range; each mesh is closed (no boundary edges) and under `tri_max`; the convex shape point count is under a limit; for every mesher (rock and strange): deterministic data and LOD keys, `mesh_count` meshes on the workers, triangles under `tri_max`, closed (for two shells every shell, they share no vertex), envelope inside radius 1, hull points under `hull_points_max`, LOD arrays valid (fewer indices each level, indices in range, one shell id per triangle in the two-shell mesher), both shells present; `metal_mask` covers 0..1; build time within the budget; richness of a site is the same on two builds; drops rise with richness; a strange system gives some strange asteroids and a normal system none.

## Open

- Grid size, triangle budget, crater and spike counts (tuned in play).
- `strange_fraction`.
- Skip the lower half of the mesh: asteroids only turn about Y and the camera looks down, but a tilting camera would show it.
- Backdrop rocks (`asteroid_field` layer) reusing these meshes.
- Looks for other types (carbonaceous, and so on).
- Level of detail for far asteroids.
