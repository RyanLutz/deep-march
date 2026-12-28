extends Resource
class_name HollowAsteroidConfig

## Hollow asteroid hideouts (system-hollow_asteroid.md): sizes, shell shape, top cap fade, gates.
## data/hollow_asteroid_config.tres.

## Size id -> {"outer_radius_m": float, "segments": int, "grid": int (surface nets cells across),
## "class_max": StringName (largest ship class through an entry)}.
@export var sizes: Dictionary = {}
@export_group("Shell")
## Outer half-height / outer radius.
@export_range(0.2, 1.0, 0.01) var height_scale: float = 0.5
## Cavity radius at the play plane / outer radius.
@export_range(0.3, 0.9, 0.01) var cavity_ratio: float = 0.7
## Cavity half-height / outer half-height.
@export_range(0.2, 0.9, 0.01) var cavity_height_ratio: float = 0.62
## Cavity shape exponent (2 = ellipsoid, higher = flatter floor and straighter walls).
@export_range(2.0, 8.0, 0.5) var cavity_power: float = 4.0
## Half-height of the ring band / outer half-height. Above it is the top cap, below it the bottom cap.
## Equal to entry_height: a thinner slab over an entry than one grid cell would vanish from the mesh.
@export_range(0.1, 0.9, 0.01) var ring_band: float = 0.3
## Half-height of an entry (gap or gate) / outer half-height. Not above ring_band.
@export_range(0.05, 0.8, 0.01) var entry_height: float = 0.3
## Rock noise on the outer surface, x the asteroid generator's noise.
@export_range(0.0, 1.0, 0.01) var outer_noise: float = 0.5
## Rock noise on the cavity wall, x the generator's noise.
@export_range(0.0, 1.0, 0.01) var cavity_noise: float = 0.25
## Colour of the cut faces of the pieces (flat, unlit).
@export var cut_color: Color = Color(0, 0, 0)
@export_group("Station parts")
## Depth the back of a wall module goes into the rock.
@export var wall_embed_m: float = 6.0
## Height a floor decoration sinks into the floor.
@export var floor_embed_m: float = 2.0
@export_group("Ring layout")
## Gap (m) between the nearest inner wall of the station sectors and the ring of module back edges.
@export var ring_standoff_m: float = 20.0
## Depth (m) an arm goes into the rock past the wall.
@export var arm_embed_m: float = 12.0
## Model of the arm and sky bridge parts (shared, faction coloured).
@export var ring_parts_model: String = "res://content/station_modules/shared/hollow_parts/hollow_parts.glb"
@export var arm_part: String = "hollow_arm"
## Arm length (m) in the model (along -Z from the module end).
@export var arm_length_m: float = 90.0
@export var bridge_part: String = "hollow_bridge"
## Segment length (m) in the model (along +Z); segments of one bridge share a scale in this range.
@export var bridge_length_m: float = 50.0
@export var bridge_scale_min: float = 0.8
## A bridge port: this far (m) from a module's back edge, on its side face.
@export var bridge_port_m: float = 25.0
@export_group("Flight")
## An entry's outer point: this far outside the nav circle. Its inner point: this fraction of the cavity radius.
@export var entry_outer_m: float = 120.0
@export_range(0.1, 1.0, 0.01) var entry_inner_ratio: float = 0.8
## Docking ships wait outside the entry: spacing (m) of the wait column.
@export var wait_spacing_m: float = 150.0
@export_group("Top cap fade")
@export var fade_sec: float = 0.6
@export_group("Gates")
## Gate module (shared station module with a door).
@export var gate_module: StringName = &"hollow_gate"
## A permitted ship within this distance (m) of a gate opens it.
@export var gate_open_radius_m: float = 700.0
## A gate closes this long after the last permitted ship left the radius.
@export var gate_close_delay_sec: float = 3.0
## Time (s) the door takes to open or close.
@export var gate_door_sec: float = 2.5
## Seconds between gate decisions (server).
@export var gate_tick_sec: float = 0.25
## Door thickness (m) of the collision box.
@export var gate_door_depth_m: float = 12.0


## The entry of `size` with its derived numbers in metres. Empty when the size is unknown.
func size_info(size: StringName) -> Dictionary:
	if not sizes.has(String(size)):
		return {}
	var s: Dictionary = sizes[String(size)]
	var r := float(s.get("outer_radius_m", 350.0))
	var h := r * height_scale
	return {"outer_radius_m": r, "segments": int(s.get("segments", 8)), "grid": int(s.get("grid", 48)),
		"class_max": StringName(s.get("class_max", &"corvette")), "half_height_m": h,
		"cavity_radius_m": r * cavity_ratio, "cavity_half_height_m": h * cavity_height_ratio,
		"band_m": h * ring_band, "entry_half_height_m": h * entry_height}
