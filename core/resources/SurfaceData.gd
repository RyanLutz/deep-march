extends Resource
class_name SurfaceData

## A surface that a projectile can hit (system-projectile_data.md §9): data/surfaces/<id>.tres.

@export var display_name: String = ""
## Composite of an `effect` result that names no effect.
@export var default_effect: String = ""
## DamageTypeData property that multiplies damage on this surface.
@export var damage_multiplier: StringName = &"vs_hull"


## Surface id of a hit object.
static func of(target: Object) -> StringName:
	if target is Ship:
		return &"shield" if (target as Ship).active_shield() > 0.0 else &"hull"
	# A site body that holds no ore is a wreck, a container or a structure.
	if target is Asteroid and (not target is SiteBody or (target as SiteBody).look.has("ore_type")):
		return &"rock"
	if target != null and "shield_hp" in target and float(target.get(&"shield_hp")) > 0.0:
		return &"shield"
	return &"hull"
