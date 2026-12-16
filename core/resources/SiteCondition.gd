extends Resource
class_name SiteCondition

## One condition of SiteWeight.any_of (system-sites.md §4.2): true when min_value <= stat <= max_value.

@export_enum("local_population", "lawlessness") var stat: String = "local_population"
@export var min_value: float = 0.0
@export var max_value: float = 1.0
