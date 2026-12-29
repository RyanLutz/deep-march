@tool
extends Resource
class_name ProjectileTrigger

## One condition and its results (system-projectile_data.md §5).

@export_enum("impact", "time", "distance", "proximity", "destroyed", "interval") var condition: String = "impact":
	set(v):
		condition = v
		notify_property_list_changed()
## `impact` only: "any" or a surface id (data/surfaces/). A trigger for one surface replaces the "any" trigger.
@export var surface: String = "any"
## time and interval: seconds. distance and proximity: metres.
@export var value: float = 0.0
@export var results: Array[ProjectileResult] = []


func has_result(kind: String) -> bool:
	return results.any(func(r: ProjectileResult) -> bool: return r.kind == kind)


func _validate_property(p: Dictionary) -> void:
	if (p.name == "surface" and condition != "impact") or (p.name == "value" and condition in ["impact", "destroyed"]):
		p.usage = PROPERTY_USAGE_STORAGE
