extends Resource
class_name AsteroidFieldConfig

## Asteroid field values (system-asteroids/system-asteroid_fields.md): data/asteroid_field_config.tres.
## Grid and noise (what the field looks like) and the bodies-on-demand rules (what is a physics body).

@export_group("Grid and density")
## Cell side (m) = exclusion diameter: one rock per cell. Keep it above the largest rock diameter + gap_m.
@export_range(40.0, 400.0, 1.0) var cell_m: float = 100.0
## Smallest gap between two rocks (m).
@export_range(0.0, 50.0, 0.5) var gap_m: float = 6.0
## Density noise: frequency (1 / m), octaves.
@export var noise_freq: float = 0.0015
@export_range(1, 5) var noise_octaves: int = 2
## How deep the voids are: a cell's chance runs from (1 - noise_depth) to 1 of the density.
@export_range(0.0, 1.0, 0.05) var noise_depth: float = 0.8
## Chance of a rock in a cell at density 1 on a noise peak.
@export_range(0.0, 1.0, 0.05) var p_max: float = 0.8
## Share of the radius over which the field fades to nothing at the edge.
@export_range(0.05, 1.0, 0.05) var edge_falloff: float = 0.35

@export_group("Bodies on demand")
## A rock gets a physics body when a ship is within this distance (m); it is freed beyond release_radius_m.
@export var activate_radius_m: float = 1000.0
@export var release_radius_m: float = 1200.0
@export var check_interval_s: float = 0.25
## At most this many bodies are made per check, and this many live in one instance.
@export var spawns_per_check: int = 40
@export var bodies_max: int = 400
## A rock is not made while a ship is closer than its radius plus this (m).
@export var spawn_clear_m: float = 20.0
## A body that moved, turned or runs faster than these is not freed (it was pushed).
@export var settle_move_m: float = 2.0
@export var settle_yaw_rad: float = 0.05
@export var settle_speed_mps: float = 0.5

@export_group("Drawing and repopulation")
## Drawn rocks beyond this distance from the camera are hidden (m).
@export var draw_distance_m: float = 6000.0
## Default share of the rocks that return per economy tick.
@export_range(0.0, 1.0, 0.01) var repop_frac: float = 0.05
