extends Resource
class_name TrafficType

## A traffic type (system-sites_traffic.md, Decisions): content/traffic_types/<id>/traffic_type.tres.
## The folder name is the id. A traffic site names its type in `params.traffic_type`.

@export var id: StringName = &""
## Route rule: trade = station to station and entry point to station; industry = station to a
## resource site; patrol = a loop of the site's `waypoints` points on its `footprint_m` circle.
@export_enum("trade", "industry", "patrol") var route: String = "trade"
## Ship classes: the first entry whose `kind` and `owner` match (empty = any) is used.
## Each: {ship_class, variant, kind?, owner?}.
@export var ships: Array[Dictionary] = []
@export var ai_profile: String = "trader"
## Pilot levels of this type (id -> weight) and its commander's level; empty = the faction's.
@export var skill_mix: Dictionary = {}
@export var commander_skill: StringName = &""
## Stop time at a station or gate node (s).
@export var station_dwell_sec: float = 20.0
## Stop time at other nodes: entry points, resource sites, patrol points (s).
@export var node_dwell_sec: float = 10.0
## Industry: site ids that are resource nodes.
@export var resource_sites: Array[StringName] = []
## Flotsam id dropped where a ship of this type is destroyed ("" = none). Not counted, not saved.
@export var drop_flotsam: StringName = &""
## Reserved for the tracked layer (docs/ideas/traffic-layers.md). Not used.
@export var tracked: bool = false
