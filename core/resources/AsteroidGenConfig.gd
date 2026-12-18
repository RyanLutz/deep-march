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
@export_range(0.0, 0.5, 0.005) var noise_amp: float = 0.12
@export_range(0.1, 6.0, 0.05) var noise_scale: float = 1.4
@export_range(0.0, 0.3, 0.005) var noise_amp_fine: float = 0.04
@export_range(1.0, 16.0, 0.1) var noise_scale_fine: float = 4.5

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
## Metal patches (vertex colour R): noise scale and contrast.
@export_range(0.2, 8.0, 0.05) var metal_scale: float = 1.6
@export_range(0.5, 4.0, 0.05) var metal_contrast: float = 1.6
## Veins (vertex colour G, strange only): noise scale and band width.
@export_range(0.2, 8.0, 0.05) var vein_scale: float = 1.5
@export_range(0.01, 0.5, 0.005) var vein_width: float = 0.08

@export_group("Look")
@export var rock_color: Color = Color(0.22, 0.20, 0.18)
@export var metal_color: Color = Color(0.62, 0.55, 0.48)
@export var ice_color: Color = Color(0.72, 0.85, 1.0)
@export var strange_color: Color = Color(0.12, 0.12, 0.16)
@export var vein_color: Color = Color(0.1, 0.9, 0.8)
@export_range(0.0, 8.0, 0.05) var vein_glow: float = 1.2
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
