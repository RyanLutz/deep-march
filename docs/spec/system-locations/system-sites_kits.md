# Site Kits and Natural Bodies
*Tier 3 — Spec for the looks of the site bodies. Status: written 2026-12-24 (user: "hand author kits and set up natural object generation"). Parent: `system-sites.md` §6.1. Replaces the placeholder shapes. Style rules: `docs/ideas/site-visuals.md`.*

**Rule.** Nature is generated. Built things are kitbashed from hand-authored parts. Blender makes parts only. Godot assembles them from the seed.

## 1. Who makes what

| Site or flotsam | Method |
|---|---|
| Asteroids, ice pocket, very large asteroid, rock part of a debris field | Generated (`system-asteroids.md`) |
| Derelict ship, graveyard, war husk | `wreck` kit, chain assembly (§3) |
| Metal part of a debris field | `wreck` kit, one loose part per body |
| Container, cargo drop, escape pod, probes, buoy, dead satellite, mine | `props` kit, one part per body |
| Jump gate | `gate` kit, ring assembly (§4) |
| Collapsed gate (`ancient_ruin`) | kit `ancient` + kit `wreck`, mirror parts `mirror_*` (`system-sites_ancient_gate.md` §6.4) |
| Natural wonder | `landmarks` kit, one hand-made model |
| Black market, patrol checkpoint | station module parts at fixed places (§5) |
| Pirate outpost | pirate station modules (`system-stations.md`) |
| Spatial rift | effect, no mesh kit (`system-exploration.md`) |
| Strange planet, rogue body | no central body (`system-exploration.md`) |
| Crystal field, spire, labyrinth, leviathan ribs | kit `strange` |

## 2. Kit files

`content/site_kits/<kit>/parts.glb`, made by `assets/blender/sitekit/build_<kit>.py` (command line; the `.blend` next to the script is for viewing). One top-level mesh per part. Blender +Y is forward (Godot -Z), +Z is up, 1 unit = 1 m, detail level fits the game camera. Joins are empties `Mount_fore` / `Mount_aft` under the part (Blender adds a suffix; the prefix counts).

Vertex colour codes, exact 0 or 1 per face: red = paint, green = bare metal, red + green = light, blue = dark (burnt inside, openings), white = second paint. Shader: `gameplay/world/site_kit.gdshader`, one shared material; colours, wear, frost and light strength are instance values. Wear, scorch and frost are noise in object space, so there are no textures.

**Collision.** One convex hull per part, made in Godot from the part mesh and cached (`SiteKit`). No hitbox objects.

## 3. `shape = "kit"`: keys in `params.entity`

`kit` (kit id or a `.glb` path), `kit_sets` (list of part lists; as `husks`: object k uses set k modulo size), or `kit_roll` (§ below), `kit_look` {`paint`, `paint2`, `metal`, `light`, `light_strength`, `flicker`, `wear`, `frost`}, or `kit_faction` (paint colours of the site owner, else of this faction id). `parts` in the replicated `look` is the final list. `kit_scale` (default 1) enlarges the whole body: probes and buoys use 2.5, so that they read at play height.

**Wreck roll (`kit_roll`).** {`fore`, `mid`, `aft`: part name lists, `mid_min`, `mid_max`, `gap_max`, `tilt_deg`, `drop_end`}. `LocationSpawner` picks the names with an own stream (`hash([..., "kit"])`) and stores `parts` (fore to aft) and `kit_seed`. `drop_end` is the chance that the bow or stern is gone. `SiteKit` chains the parts by their mounts and adds the seeded gap and tilt, the same on every peer. The body origin is the middle of the chain.

**Rock share (`rock`).** {`share`, `tier`, `good`}: this share of the objects is a generated rock, not a kit part. Own stream.

## 4. Ring assembly

`kit_ring` {`segments` (part list, used in turn), `count`, `radius_m`}: `count` segments on an upright circle, hole axis on local Z. The hole stays open: `nav_radius` 0.

## 5. Fixed places

An entry of a part list is a name or {`part`, `kit` (other file), `at` [x, y, z], `yaw`, `scale`}. `at` is in metres.

## 6. Limits

A part is under 6 000 triangles (a landmark part: 10 000). A station module part (`kit` is a `.glb` path) uses the faction material of stations. Kits build once per process. `PerformanceMonitor` metric: `Sites.build_kit`.
