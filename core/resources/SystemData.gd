extends Resource
class_name SystemData

## Typed resource for solar system definitions. Replaces raw JSON system configs.

@export var system_id: String = ""
@export var display_name: String = ""
@export var archetype: String = ""
@export var galaxy_position: Array = [0.0, 0.0, 0.0]
@export var stars: Array = []
@export var planets: Array = []
@export var belts: Array = []
@export var spawn_zones: Array = []
## Test system (system-start_systems.md, 9b): takes no catalog star, so no map, start search or gate pass sees it.
@export var test_only: bool = false
## Counts as populated (SiteGenerator.is_populated).
@export var populated: bool = false
## The other end of this system's common gate (both name each other); empty = none.
@export var jump_gate_partner: String = ""
## Holds an ancient gate; its code is the glyph code of galaxy_position.
@export var ancient_gate: bool = false
