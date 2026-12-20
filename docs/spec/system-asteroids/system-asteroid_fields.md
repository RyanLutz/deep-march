# Asteroid fields: density, grid placement, bodies on demand
*Tier 3 — Draft, 2026-12-20 (user interview). Status: built 2026-12-20 (first look, values to tune in play). Parent: `system-asteroids.md` (meshes, sizes, richness, types), `system-locations/system-sites_natural.md` (goods, destruction, repopulation), `system-locations/system-sites.md` §6.1 (site entities), `system-netcode/system-netcode.md` §5.3 (replication). Replaces the count-and-radius scatter of an asteroid site.*

Rules of the parent specs apply: the server owns bodies, a client replica is a picture, everything stays on the XZ plane at Y = 0, ships and rocks move only by physics, every tunable is data.

## 1. Why

The old site scattered `count` rocks (40 in 2400 m, 8 in 1200 m) in a disc. The rocks were 5 to 40 m wide, so the gap between two rocks was about 670 m: a pilot camera at 200 m height usually saw none. A count per site does not follow the site size, and every rock was a physics body for the whole life of the location. This spec gives a site a size and a density, and it makes a rock a physics body only while a ship is near.

## 2. Decisions (user, 2026-12-20)

1. **Density is an area value, not a count.** A site has a radius and a density. The number of rocks follows from them. No site is "dense" or "small": there is one asteroid field kind with a range of sizes and densities.
2. **Site size:** radius 500 to 2000 m (rolled per site). **Density:** 0 to 1 (rolled per site).
3. **A noise map** sets the density inside the site, with a fall-off to zero at the edge.
4. **The exclusion radius is the grid.** Rocks are placed on a jittered grid whose cell is the exclusion diameter of the largest rock. A rock stays inside its own cell, so rocks never overlap, and no rejection loop is needed.
5. **Rock sizes double** (every limit): small 10 to 20 m, medium 20 to 40 m, large 40 to 80 m (`system-asteroids.md` "Size").
6. **Bodies on demand.** Every rock of a field is drawn at all times, but it is a physics body only while a ship is near. The body count follows the number of ships near rocks, not the site size.

## 3. Site data

`SiteDefinition.params.field` (new key; a site with `field` has no `entity` scatter):

| Key | Meaning |
|---|---|
| `radius_min`, `radius_max` | Site radius range, m (500, 2000 for `asteroid_field`) |
| `density_min`, `density_max` | Density range, 0 to 1 |
| `size_weights` | Tier weights for the rocks (as the old `entity.size_weights`) |
| `asteroid_type` | `rock` (default), `ice`, `strange` (`system-asteroids.md` "Types") |
| `destructible`, `harvest` | As the old `entity` keys (ice stays not destructible) |

`good`, `drops`, `harvest_mult`, `repopulates`, `repop_frac` stay in `params` (`repop_frac`: share of the site's rocks that return per economy tick, replaces `repop_per_tick` for fields).

**Sites.** `asteroid_field` replaces `asteroid_cluster_small` and `asteroid_cluster_dense` (same table slots in every location kind, same `base_count` and `max_per_location`). `ice_pocket` becomes a field with `asteroid_type = "ice"` (radius 300 to 800 m, own density range). `debris_field` (box husks) and `very_large_asteroid` (one unique body) are not fields and are unchanged.

**Rolled values.** `radius` and `density` are rolled when the site is generated, from `hash([galaxy seed, location id, "field", pick index])`, not from the generation stream (rule 7: no other draw moves). `SiteGenerator` writes them into the site dictionary (`field: {radius, density}`); its footprint for placement is the rolled radius (`footprint_m` is not used for a field). An authored site (test locations) without them gets the same roll from its site key; an authored `params.field.radius` or `density` overrides.

## 4. Generation (pure, same on every peer)

`AsteroidFieldGen.rocks(site_key, radius, density, cfg, size_weights, world_cfg)` returns the rocks of a site. Inputs only: no node, no RNG state outside the call. Server, host and remote clients get the same list.

1. **Noise.** One `FastNoiseLite` (`simplex_smooth`, fbm, `noise_octaves`, frequency `noise_freq`, seed `hash(site_key + "/field_noise")`). Coordinates are relative to the site centre. `n01 = 0.5 + 0.5 × noise`.
2. **Grid.** Cells of `cell_m` metres, anchored at the site centre. A cell is used when its centre is inside the site radius. Cell id = `((i + 32768) << 16) | (j + 32768)`.
3. **Chance of a rock in a cell:** `p = density × p_max × lerp(1 − noise_depth, 1, n01) × edge`, with `edge = smoothstep(0, 1, (1 − d / radius) / edge_falloff)` clamped to 0..1 (`d` = distance of the cell centre to the site centre). `p_max` keeps gaps at the peaks; `noise_depth` sets how deep the voids are; `edge_falloff` is the share of the radius over which the field fades.
4. **Per cell,** RNG seeded with `hash([site_key, i, j])`, draws in this order: `u_exist`, `u_rank`, tier (by `size_weights`), offset x, offset z, yaw. The cell holds a rock when `u_exist < p`.
5. **Size and place.** Diameter from `WorldConfig.asteroid_diameter(tier, cell id)`. The rock centre is placed inside the cell with `gap_m / 2` of margin and its own radius to every cell edge, so two rocks are never closer than `gap_m`. `cell_m` must be at least the largest diameter plus `gap_m` (80 + 6 for 100: check at load).
6. **Rank.** Rocks are sorted by `u_rank`; a rock's `rank` is its place. `population` N (§7) keeps the rocks with `rank < N`.
7. **Richness and type** of a rock: as `system-asteroids.md` (site lean, location richness, strange fraction), with the cell id as the object index.

Expected counts (`density` 1; measured 2026-12-20): radius 2000 m about 420 rocks, radius 500 m about 30. Density 0.5 halves them. Hard limit: one rock per cell, so at most 100 rocks per km².

Both the exclusion (one rock per `cell_m` square) and the density are data: `AsteroidFieldConfig` (`data/asteroid_field_config.tres`): `cell_m` 100, `gap_m` 6, `noise_freq` 0.0015, `noise_octaves` 2, `noise_depth` 0.8, `p_max` 0.8, `edge_falloff` 0.35.

## 5. Bodies on demand (server)

One `AsteroidField` node per field site (`gameplay/world/AsteroidField.gd`), child of the instance, registered in the instance registry as kind `asteroid_field` (never replicated as an entity). It holds the rock list, a map cell to rock, the set of destroyed cells (`gone`), the live bodies (cell to `SiteBody`) and `population`.

- **Check** every `check_interval_s` (0.25): for each ship of the instance (player and AI) near the field (distance to the centre under the radius plus `activate_radius_m`), every cell within `activate_radius_m` (1000 m) of the ship that holds a rock which exists (rank under `population`, not in `gone`) and has no body gets a body. At most `spawns_per_check` (40) per check and `bodies_max` (400) live bodies per instance (a warning once at the cap; rocks nearest to a ship come first).
- **Release.** A body is freed (no destruction, no debris, no drop) when no ship is within `release_radius_m` (1200 m) and it is **settled**: moved less than `settle_move_m` (2 m) from its home, turned less than `settle_yaw_rad` (0.05) and slower than `settle_speed_mps`. A body that was pushed away stays a body (it keeps its own place) until it settles or is destroyed. It is not freed in the middle of a collision.
- **Home.** A rock's home is its generated place. A body that is freed has not moved from home (that is the settle rule), so the drawn rock and the body agree. A body that was pushed is never freed: it lives as long as the instance.
- **Spawn overlap.** A body spawned on demand is not created while a ship hull overlaps its circle (the rock stays virtual until the ship leaves it). Arrival points and warp scatter consult `AsteroidField.rock_near(pos, r)` (virtual rocks too) so a ship does not arrive inside a rock (`LocationManager._scatter`).
- **No spin.** A field rock does not spin on its own (the drawn rock and the body must agree when one replaces the other). A hit still turns it.
- **Body.** `SiteBody` as before (`look` carries the site key, richness, type, good, drops, `field_cell`); mass, health, collision shape from the tier and size step as today. New bus signal `asteroid_spawned(asteroid)` [I] after the body is in the tree.
- **Destroyed.** `SiteBody._destroy` of a body with `field_cell` calls the field: the cell joins `gone`, the alive count (`population` minus `gone`) falls by one, the drop and debris happen as today, `field_changed` is emitted.
- **Obstacles.** `GroupPath.obstacles` also asks every `asteroid_field` for its virtual rocks (`AsteroidField.virtual_obstacles(min_radius)`: rocks with no body, as `[centre, radius]`), so a group order plans around rocks that do not have bodies yet. The body of a rock is not listed twice.
- **Contacts.** Targets, the local map and scans see only bodies (a rock appears when its body does). The field's rocks beyond `activate_radius_m` are drawn but are not contacts, cannot be hit by a shot and do not stop a projectile. (Limit, accepted: a long shot passes through a rock more than 1000 m from every ship. Weapon range is data; set `activate_radius_m` above the longest weapon range if that matters.)

## 6. Drawing (all peers that draw)

Every rock is one `MeshInstance3D` of the shared system mesh at its size, with the instance shader values of `AsteroidMeshBuilder.apply_look` (richness, type colour, veins), `visibility_range_end` = `draw_distance_m` (6000) and the engine mesh LOD. (`MultiMesh` is not used: it has no per-instance shader parameters, and the camera sees tens of rocks at a time, not hundreds.) The drawn rock is hidden while its body exists, when the rock is in `gone`, or when its rank is not under `population`. The dedicated server and headless checks build no visuals (`DisplayServer.get_name() == "headless"`).

- **Host.** Draws the server field (§5) directly.
- **Remote client.** Builds its own field node from the same generator (`LocationSpawner.fields_of(def)`: the site data is derived, as stations are; no new payload). The replica is a picture: it holds the visuals only. A replica body (`client_spawn`, `look.field_cell`) hides its drawn rock when it appears and shows it again when it is freed.
- **State message.** The server emits `field_changed(site_key, population, gone_cells)` [I] when a peer enters (full state of each field) and on each destruction (the new cell). It is mirrored to the client bus (`GameEventBus.field_changed`, scope [G]). The client applies it: `population` replaces the value, `gone_cells` are added.

## 7. Population and repopulation

`system-sites_natural.md` §4 stands, with these changes for a field:

- `population_max` = the number of rocks the generator makes (not authored). `repop_per_tick` = `population_max × repop_frac` (`repop_frac` 0.05 per economy tick, data).
- Rocks with `rank < population` exist. The store holds one number per site as before (`SiteStateStore` row, `count`).
- **Destroyed rocks while the location lives** are in `gone` (they do not return until the instance is rebuilt). When the last player leaves, the stored `count` = `population` (live rocks). On the next entry the catch-up gives a new `population`, `gone` is empty, and the rocks with `rank < population` exist: which individual rocks were destroyed is not remembered (as before).
- A repopulating site in a location with a player in it is frozen (as before).

## 8. Data (`AsteroidFieldConfig`, `data/asteroid_field_config.tres`)

`cell_m`, `gap_m`, `noise_freq`, `noise_octaves`, `noise_depth`, `p_max`, `edge_falloff`, `activate_radius_m`, `release_radius_m`, `check_interval_s`, `spawns_per_check`, `bodies_max`, `spawn_clear_m`, `settle_move_m`, `settle_yaw_rad`, `settle_speed_mps`, `draw_distance_m`, `repop_frac` (default for sites that do not set it). Loaded by path (as `asteroid_gen.tres`).

## 9. Saved state

None new. `SiteStateStore` rows as before (`system-saving.md` §3).

## 10. Performance

- Metrics: `AsteroidField.check` (ms per check, all fields), counts `AsteroidField.bodies` and `AsteroidField.rocks`.
- Check cost: only ships within a field's reach are tested, and only cells around them. Ships in the same cell share the work (the set of wanted cells is rebuilt only when a ship changes cell or a body appears or goes).
- Target (to measure): under 0.3 ms per check with 20 ships near fields; bodies under `bodies_max`.
- Draw: one node per rock. Rocks beyond `draw_distance_m` are not drawn. A field of 500 rocks costs 500 nodes and nothing else while out of view.

## 11. Build checks (`test/AsteroidFieldCheck.tscn`, headless)

Same inputs give the same rocks (two builds); no two rocks closer than `gap_m`; every rock inside its cell and within one cell of the site radius; count grows with density (0, 0.25, 0.5, 1) and with radius; density 0 gives no rock; the edge ring (outer `edge_falloff`) is sparser than the core; rank is a permutation; rolled radius and density are inside the data ranges and the same on two calls; sizes follow the doubled ranges; a field instance with one ship builds only bodies within `activate_radius_m`, never more than `bodies_max`; a ship that leaves frees the settled bodies (and keeps a pushed one); a destroyed rock stays gone and `population` falls; `catch_up` gives the rocks with the lowest ranks; `field_changed` carries the state; an arrival `_scatter` is never inside a virtual rock; group-path obstacles include virtual rocks and not bodies twice.

## 12. Open

- Values (`cell_m`, `noise_*`, `p_max`, activation radii) are tuned in play.
- Several rock sizes per cell (small rocks in the gaps of a big one) if a field looks too regular.
- The local map shows the bodies that exist; an outline or dots for the whole field is a UI task.
- Backdrop rocks (`asteroid_field` layer) reusing the real meshes: not part of this spec.

## Built (2026-12-20)

`AsteroidFieldConfig`, `AsteroidFieldGen`, `AsteroidField` (`gameplay/world/`), `LocationSpawner.fields_of` / `run` branch / catch-up / `site_counts`, `SiteGenerator.site_field` and the rolled footprint, signals `asteroid_spawned` and `field_changed` (mirrored, `SnapshotServer` sends spawns and the field state on entry), `GroupPath` and `_scatter` use the virtual rocks, `SiteBody` hooks (`field_cell`, no spin). Sites `asteroid_field` and `ice_pocket`. Checks: `test/AsteroidFieldCheck.tscn`; look: `test/AsteroidFieldLiveTest.tscn` (`-- --start test_hub --start-location test_hub/belt_1 --shots <dir>`). Not built: metrics `AsteroidField.rocks`, remote-client run (replica is checked headless only), kind-specific density ranges.
