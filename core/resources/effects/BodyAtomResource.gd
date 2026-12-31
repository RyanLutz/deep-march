@tool
extends AtomResource
class_name BodyAtomResource

## The projectile itself (system-effects.md §4, §6 Projectile body). No node: ProjectileManager draws all bodies in one
## MultiMesh; Missile and ArcProjectilePool draw their own.

## Size (m) along the flight and across it.
@export_range(0.0, 100.0, 0.01, "or_greater") var length: float = 3.0
@export_range(0.0, 100.0, 0.01, "or_greater") var width: float = 3.0
## Colour of the middle; it goes smoothly to `rim_color`. Alpha counts only for an arc.
@export var core_color: Color = Color.WHITE
@export var rim_color: Color = Color.WHITE


func has_node() -> bool:
	return false


func values() -> Dictionary[StringName, Variant]:
	return {&"length": length, &"width": width, &"core_color": core_color, &"rim_color": rim_color}
