# Building Ship Parts in Blender

Quick reference for authoring ship part meshes. The authoritative rules are in
`docs/spec/system-ship/system-ship.md` (§Faction colour scheme, §5 Parts GLB Structure).
For the content folder and `ship.tres`, use the `new-ship` skill.

## Vertex colour codes

Each colour channel counts as on (> 0.5) or off. Always paint exact 0 or 1 values.

| Paint (RGB) | Hex | Slot | Look comes from |
|---|---|---|---|
| 1, 0, 0 | `FF0000` | primary | faction colour + `primary_surface` |
| 0, 1, 0 | `00FF00` | secondary | faction colour + `secondary_surface` |
| 1, 1, 0 | `FFFF00` | glow | faction `glow_color` + `glow_strength` |
| 0, 0, 1 | `0000FF` | engine (glow + streamer) | faction `engine_color`; strength in `GameplayBalance.engine_glow_strength` |
| anything else | — | primary (reserved) | — |

Alpha is unused.

- Paint per face. All corners of a face must have the same code. Codes do not blend.
- The shader tests the code per pixel, but an engine point counts a face only when all three corners are pure blue.
- Do not paint exactly 0.5. The shader and the engine point finder treat 0.5 differently.

## Painting in Vertex Paint mode

1. Select the part mesh in Object Mode. Press **Ctrl+Tab** and pick **Vertex Paint**, or use the mode menu at the top left.
2. Set the brush colour to an exact value from the table. Set **Strength** to 1.0.
3. Turn on **Face Selection Masking** (face icon in the header). Select faces, then press **Shift+K** to fill them.
4. Check **Object Data Properties > Color Attributes** to confirm that the attribute exists and that the glTF export includes it.

## Engine points

- Each connected island of blue faces is one engine point. Faces that share a vertex position are in the same island.
- The point sits at the island's area-weighted centre. The exhaust direction is the average face normal.
- Paint each nozzle as its own island, with its faces pointing aft. Nozzles that touch merge into one point.
- `ShipFactory` adds `EngineEmpty_<category>_<n>` markers with an `EngineStreamer` at run time. Do not add engine empties by hand.

## Part file layout

- Each ship class has one parts file (`parts.blend` or `parts.glb`) in `content/ships/<class_id>/`. `ship.tres` → `assets.parts` names it.
- Each part is one named top-level object, for example `corvette_hull_standard`. Variants in `ship.tres` refer to these names.
- Collision: none needed. `ShipFactory` builds it from the part outline and ignores `-hitbox` objects (system-ship.md "Collision Shapes"). Stations still use `-hitbox` objects.
- Hardpoints: empties in the part, named `HardpointEmpty_<part>_<location>_<size>`, for example `HardpointEmpty_sharps_hp_wing_port_small`. The empty's `-Z` axis in Godot is the muzzle direction.
- Godot's import option **Nodes → Visible** must be **All** (the default) if a part has hidden objects.
- A `.blend` parts file needs Blender on every machine that imports the project.

## Faction styles

Modelling style per faction, confirmed by the user. Read the faction's section before modelling a part for it.

### Axum (user, 2026-12-05)

Reference: `content/ships/axum-fighter-1/parts.blend`, parts `core_1-steak`, `appendage_3-spikes`, `engine_2-tri` (the assembled look). The other parts in that file (`core_2-barrel`, `core_3-dagger`, `engine_1-spike`, `engine_3-slots`, `appendage_1-sharps`, `appendage_2-donut`) are not yet assigned; some belong to another faction.

**Core idea: a blade carrier.** Separate blades held off a small faceted hull.

- **Blades lead.** Thin, flat plates run along the ship and taper to long points. They reach well past the nose and are longer than the hull. From above the ship reads as a trident or fork.
- **Blades stand off the hull.** One dorsal blade high on a pylon, side blades low. Pylons are short, blocky and stepped. There is open space between blade and hull; from the side the blades form a layered stack.
- **Small faceted hull.** A long hexagonal (or octagonal) prism with chamfered edges, large flat facets, no curves. It narrows in steps toward the nose. The hull carries the blades; it does not dominate them.
- **Stocky engine.** A short, wide hexagonal block at the rear with nozzles set into the aft face. Heavy rear, sharp front.
- **Planes against solids.** Blades are thin sheets, the hull is a cut solid. That contrast is the style.
- **Silhouette.** Long, narrow, forward-pointing; dart or spear shapes, sharp points and needle tips.
- **Cross-section.** Hexagonal or octagonal prisms; faceted, gem-like shading. Nothing round, nothing plain boxy.
- **Low detail, large planes.** Few polygons, no greebles or panel lines. Detail comes only from a change of form: taper, step, chamfer, collar.
- **Stepped segments.** Sections join with small steps and waists (necks), stacked along a spine.
- **Symmetry.** Left-right symmetric.
- **Colour.** Primary (`FF0000`) covers most of the hull. Secondary (`00FF00`) as bands or collars around a prism, or as a whole blade or spike. Glow (`FFFF00`) as thin straight inset stripes along a part, on pylons and blade roots; not windows or dots.

### Sol (user, 2026-12-08)

Reference: the Luminary, `content/ships/sol/luminary/parts.blend`.

**Core idea: a sun with rays.** A round body, a crown around it.

- **Central sphere.** A large smooth sphere is the heart of the ship.
- **Squished-sphere hood.** The front crescent is a flattened half sphere. All its edges round off to a thin rim, at the front and at the sides.
- **Spiked halo.** A thin open ring behind the body, with long sharp spikes as sun rays. Open space shows between the ring and the body.
- **Round against sharp.** Smooth curved volumes, needle spikes.
- **Engine.** A flat blue ring around a domed boss on the aft face of the sphere. One ring, one plume.
- **Symmetry.** Left-right symmetric.
- **Colour.** The body is all primary (dark satin bronze). The halo is all secondary (glossy gold). Glow (bright yellow) is a thin line; its place is not decided (see `docs/todo.md`).
