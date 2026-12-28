extends Resource
class_name StationDefinition

## A starting station layout (system-stations.md §6.2):
## content/stations/<id>/station.tres. Not the live state.

@export var id: StringName = &""
@export var display_name: String = ""
@export var faction: StringName = &""
## Role id of a generated station (empty for authored ones).
@export var role: StringName = &""
## Each entry: {"module_id": StringName, "cell": Vector3i, "rotation": int, "stage": int}.
@export var modules: Array[Dictionary] = []
## Highest stage.
@export var stage_max: int = 0
@export_group("Hollow asteroid")
## Size id in data/hollow_asteroid_config.tres. Empty = not a hollow asteroid (system-hollow_asteroid.md).
@export var hollow_size: StringName = &""
## One entry per ring sector, sector 0 centred on +X, then turning toward +Z:
## {"kind": "rock" | "station" | "gap" | "gate", "modules": [{"module_id": StringName,
## "along": float (m along the wall, + toward the next sector), "y": float, "facing": "pz" | "nz"}]}.
## A station module is fixed to the inner wall at the play plane, its +Z side (or with "nz" its -Z
## side) to the cavity centre.
@export var hollow_sectors: Array[Dictionary] = []
## Decorations on the cavity floor (bottom cap): {"module_id": StringName, "at": Vector3 (x, z from the
## cavity centre; y unused), "yaw_deg": float}. Visual only, no collision.
@export var hollow_floor: Array[Dictionary] = []
## Ring layout (system-hollow_asteroid.md §4): one module per station sector on an arm, all back edges
## on one ring, sky bridges between neighbours (broken at entries). Sector "along" and "y" are unused.
@export var hollow_ring: bool = false
@export_group("")
