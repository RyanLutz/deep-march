extends Resource
class_name CarrierConfig

## Carrier docking tunables (system-carrier_docking.md §2): data/carrier_config.tres.
## All first values are proposals.

## Capture: the ship is within this distance of the bay point (m).
@export var capture_distance_m: float = 12.0
## Capture: speed relative to the bay point at most this (m/s).
@export var capture_rel_speed: float = 8.0
## Capture: nose within this angle of the bay's inward direction (degrees).
@export var capture_heading_deg: float = 20.0
## Lane start: this far out from the bay point, along the bay's outward direction (m).
@export var lane_length_m: float = 150.0
## The lane start counts as reached within this distance (m).
@export var lane_arrive_m: float = 40.0
## The lane start counts as reached below this speed relative to it (m/s).
@export var lane_arrive_speed: float = 25.0
## Extra clearance around the carrier for the route to the lane start (m).
@export var route_clearance_m: float = 40.0
## Ships that wait for a busy bay hold this far apart behind the lane start (m).
@export var wait_spacing_m: float = 50.0
## A chase that does not capture within this time ends with `timeout` (s).
@export var chase_timeout_sec: float = 90.0
## Docked ships get this much hull back per second.
@export var repair_hull_per_sec: float = 5.0
## Launch: speed added along the bay's outward direction (m/s).
@export var launch_speed: float = 30.0
## Launch: no other ship within this distance of the bay point (m).
@export var launch_clear_m: float = 15.0
## A launched ship is clear (entry ends) at this distance from the bay point (m).
@export var launch_done_m: float = 120.0
## A launched ship that is not clear after this time ends anyway (s).
@export var launch_timeout_sec: float = 30.0
## Carrier destroyed: chance (0..1) that each docked ship escapes.
@export_range(0.0, 1.0) var escape_chance: float = 0.5
## An escaped ship launches with this fraction of its hull.
@export_range(0.0, 1.0) var escape_hull_fraction: float = 0.25
## A dock request needs the carrier within this distance (m).
@export var request_range_m: float = 3000.0
## The client shows the dock prompt within this distance of a carrier (m).
@export var prompt_range_m: float = 800.0
