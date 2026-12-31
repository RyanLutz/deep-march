@tool
extends AtomResource
class_name StreakAtomResource

## A line of light behind a `coast` shot (system-effects.md §4, §6 Shell trail). No node: ProjectileManager draws all
## streaks in one MultiMesh. Its colour is `color`; it fades to nothing at the tail.

## Metres behind the shot. Never longer than the flight so far.
@export_range(0.0, 1000.0, 0.1, "or_greater") var length: float = 200.0
@export_range(0.0, 100.0, 0.01, "or_greater") var width: float = 0.4


func has_node() -> bool:
	return false


func values() -> Dictionary[StringName, Variant]:
	return {&"length": length, &"width": width, &"color": color}
