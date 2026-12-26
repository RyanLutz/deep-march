extends Resource
class_name AsteroidGenConfig

## Asteroid generator values (system-asteroids.md): data/asteroid_gen.tres. Shape and look of the shared
## asteroid meshes. Edit in the inspector, save, press Space in test/AsteroidLab.tscn to see it.

@export_group("Meshes")
## Unique meshes built per system (decision 1).
@export_range(1, 16) var mesh_count: int = 10
## Triangle budget per mesh; a mesh over it fails AsteroidMeshCheck (it is not cut down).
@export var tri_max: int = 6000
## Surface nets cells per side: normal and very large asteroid.
@export_range(8, 96) var grid_n: int = 28
@export_range(8, 128) var grid_n_large: int = 48
## Side of the cube the field is sampled in (unit asteroid: keep it above 2.5).
@export_range(2.5, 6.0, 0.1) var domain: float = 3.0

## Collision hull: simplify it (about 30 points, blocky) or keep the full convex hull (about 400 points).
@export var convex_simplify: bool = false

@export_group("Mesher")
## surface_nets: the original (grid_n, no LOD). surface_nets_lod: grid_n_lod plus LODs. radial_lod: icosphere
## pushed to the SDF surface along its rays, adaptive refinement, LODs. radial_two_shell: rock shell and a
## second shell (metal, or crystals for strange) in one mesh, vertex alpha = shell id, LODs.
## All four read the same Field genes: one seed gives one shape.
enum Mesher { SURFACE_NETS, SURFACE_NETS_LOD, RADIAL_LOD, RADIAL_TWO_SHELL }
@export var mesher: Mesher = Mesher.RADIAL_TWO_SHELL
## surface_nets_lod: cells per side (normal asteroid).
@export_range(8, 64) var grid_n_lod: int = 20
## radial_lod: icosphere subdivision level (3 = 642 vertices), +1 for a very large asteroid.
@export_range(1, 5) var ico_level: int = 3
## Adaptive refinement: split an edge when its midpoint, moved to the surface, is further than this from the
## linear midpoint (unit asteroid, radius about 1), up to adapt_max_level extra levels.
@export_range(0.001, 0.2, 0.001) var adapt_tolerance: float = 0.025
@export_range(0, 6) var adapt_max_level: int = 3
## radial_two_shell: icosphere level of the rock shell and of the metal shell.
@export_range(1, 5) var rock_level_c: int = 2
@export_range(1, 5) var metal_level_c: int = 3
## Metal shell radius = rock radius + (metal height - metal_threshold) x metal_amplitude - metal_min_offset.
## At richness 0 the shell sits under the rock; richness lifts it by richness x (amplitude x (threshold - metal_full) + min_offset), so richness 1 shows metal where the mask is above metal_full.
## Keep metal_min_offset above adapt_tolerance, or the shells z-fight.
@export_range(0.0, 0.5, 0.005) var metal_amplitude: float = 0.12
@export_range(0.0, 1.0, 0.01) var metal_threshold: float = 1.0
@export_range(0.0, 0.2, 0.001) var metal_min_offset: float = 0.04
## Crystal cone (strange, radial_two_shell): sides.
@export_range(3, 12) var crystal_sides: int = 6

@export_group("LOD and hull")
## LOD index arrays per mesh (the native `lods` of the surface): the first n levels of ImporterMesh.generate_lods
## (each level about half the triangles of the one before). 0 = none.
@export_range(0, 6) var lod_levels: int = 4
## Normal merge angle in degrees for ImporterMesh.generate_lods (the importer setting of the same name).
@export_range(0.0, 180.0, 1.0) var lod_normal_merge_angle: float = 25.0
## LOD key = the size the engine gives that level x this (the engine switches when key / distance falls under
## rendering/mesh_lod/lod_change/threshold_pixels).
@export_range(0.01, 4.0, 0.01) var lod_key_scale: float = 1.0
## Collision hull: most points (support points over evenly spread directions). 0 = the full convex hull.
@export_range(0, 400) var hull_points_max: int = 80

@export_group("Shape")
## Radius of the base ellipsoid (before the mesh is scaled to bounding radius 1).
@export_range(0.3, 1.2, 0.01) var base_radius: float = 0.8
## Longest axis over shortest axis, at most.
@export_range(1.0, 3.0, 0.01) var axis_ratio_max: float = 1.5
@export_range(0, 6) var lump_max: int = 3
## Lump size and distance from the centre, relative to base_radius.
@export_range(0.1, 1.0, 0.01) var lump_radius_min: float = 0.35
@export_range(0.1, 1.0, 0.01) var lump_radius_max: float = 0.6
@export_range(0.0, 1.2, 0.01) var lump_offset_min: float = 0.4
@export_range(0.0, 1.2, 0.01) var lump_offset_max: float = 0.9
## Smooth union width of the lumps.
@export_range(0.01, 1.0, 0.01) var lump_smooth: float = 0.25

@export_group("Roughness")
## Rock shell noise: displaces the rock surface (two layers and a blend).
@export var rock_noise: AsteroidNoiseShell = AsteroidNoiseShell.make(
		AsteroidNoiseShell.layer(1.4, 0.12), AsteroidNoiseShell.layer(4.5, 0.04))

@export_group("Craters")
@export_range(0, 10) var crater_count: int = 3
## Crater radius, relative to base_radius.
@export_range(0.05, 0.8, 0.01) var crater_radius_min: float = 0.2
@export_range(0.05, 0.8, 0.01) var crater_radius_max: float = 0.35
@export_range(0.0, 0.5, 0.01) var crater_smooth: float = 0.1

@export_group("Strange")
## Crystal spikes of the strange variant.
@export_range(0, 24) var spike_count: int = 8
@export_range(0.1, 1.5, 0.01) var spike_length_min: float = 0.5
@export_range(0.1, 1.5, 0.01) var spike_length_max: float = 1.0
@export_range(0.01, 0.3, 0.005) var spike_radius: float = 0.1
## Chance that a rock asteroid of a strange system is strange (from its own stream).
@export_range(0.0, 1.0, 0.01) var strange_fraction: float = 0.3
## How fast a spike turns from body to crystal along its length (bigger = sharper).
@export_range(1.0, 20.0, 0.1) var crystal_blend: float = 6.0

@export_group("Material masks")
## Metal patches (vertex colour R): noise shell (result x 0.5 x contrast + 0.5) and contrast.
@export var metal_noise: AsteroidNoiseShell = AsteroidNoiseShell.make(
		AsteroidNoiseShell.layer(1.6, 1.0, 2), AsteroidNoiseShell.layer(4.0, 0.0, 2))
@export_range(0.5, 4.0, 0.05) var metal_contrast: float = 1.6
## Veins (vertex colour G, strange only): noise scale and band width.
@export_range(0.2, 8.0, 0.05) var vein_scale: float = 1.5
@export_range(0.01, 0.5, 0.005) var vein_width: float = 0.08

@export_group("Look")
@export var rock_color: Color = Color(0.22, 0.20, 0.18)
## System rock colour (system-asteroids.md): two palette entries mixed, then a small HSV jitter. All entries are dark
## and dull, so no mix can look unnatural. `rock_color` is the colour outside a system (lab, bench).
@export var rock_palette: Array[Color] = [Color(0.15, 0.145, 0.14), Color(0.22, 0.215, 0.21), Color(0.22, 0.185, 0.15),
		Color(0.26, 0.2, 0.16), Color(0.27, 0.245, 0.2), Color(0.17, 0.185, 0.21)]
@export_range(0.0, 0.1, 0.005) var rock_hue_jitter: float = 0.02
@export_range(0.0, 0.5, 0.01) var rock_sat_jitter: float = 0.15
@export_range(0.0, 0.5, 0.01) var rock_val_jitter: float = 0.2
@export var metal_color: Color = Color(0.62, 0.55, 0.48)
@export var ice_color: Color = Color(0.72, 0.85, 1.0)
@export var strange_color: Color = Color(0.12, 0.12, 0.16)
@export var vein_color: Color = Color(0.1, 0.9, 0.8)
@export_range(0.0, 8.0, 0.05) var vein_glow: float = 1.2
## Crystalline ore (system-mining.md §4.5): plain crystal colour, and how far (mesh radii) a crystal sinks
## into the rock at richness 0, so a rich rock shows more crystal.
@export var crystal_color: Color = Color(0.78, 0.74, 0.9)
@export_range(0.0, 1.0, 0.01) var crystal_sink: float = 0.2
## Share of the crystal colour in the rock, so a poor crystalline rock also shows its type.
@export_range(0.0, 1.0, 0.01) var crystal_tint: float = 0.2
@export_range(0.0, 1.0, 0.01) var rock_roughness: float = 0.95
@export_range(0.0, 1.0, 0.01) var ice_roughness: float = 0.45
@export_range(0.0, 1.0, 0.01) var metal_roughness: float = 0.38
@export_range(0.0, 1.0, 0.01) var metal_metallic: float = 0.45
## Metal mask threshold at richness 1 (lower = more metal when rich). At richness 0 nothing is metal.
@export_range(0.0, 1.0, 0.01) var metal_full: float = 0.4
## Softness of the rock to metal border.
@export_range(0.0, 0.5, 0.005) var metal_edge: float = 0.08
## Surface detail of the shader (brightness and bump).
@export_range(0.5, 40.0, 0.1) var detail_scale: float = 6.0
@export_range(0.0, 1.0, 0.01) var detail_strength: float = 0.35
@export_range(0.0, 2.0, 0.01) var bump_strength: float = 0.5

@export_group("Richness")
## r_i = clamp(L + lean x lean_gain + gauss(0, spread), 0, 1)
@export_range(0.0, 1.0, 0.01) var lean_gain: float = 0.3
@export_range(0.0, 0.5, 0.01) var spread: float = 0.12
## Drops: units x (drop_min + (1 - drop_min) x r_i)
@export_range(0.0, 1.0, 0.01) var drop_min: float = 0.5
## Richness of an asteroid without a site (spawn table asteroids).
@export_range(0.0, 1.0, 0.01) var plain_richness: float = 0.3
