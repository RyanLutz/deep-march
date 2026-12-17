extends Resource
class_name SiteCondition

## One condition of SiteWeight.any_of (system-sites.md §4.2): true when min_value <= stat <= max_value.
## `value` not empty (star_type, planet_type): true when the stat equals it as text (hazard sites).

@export_enum("local_population", "lawlessness", "star_type", "planet_type") var stat: String = "local_population"
@export var min_value: float = 0.0
@export var max_value: float = 1.0
@export var value: String = ""
