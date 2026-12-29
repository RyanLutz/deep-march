extends Resource
class_name HardpointSizeConfig

## Hardpoint and weapon sizes (system-weapon_data.md "Hardpoint sizes"). Data: data/hardpoint_sizes.tres.
## A hardpoint accepts only a weapon of its own size.

## Size name -> mount diameter in metres, smallest first. 0 = set by the ship model.
@export var mount_diameters: Dictionary = {}
## Longest barrel from the mount centre, in mount diameters.
@export var barrel_limit_diameters: float = 3.0
## Spinal mount: fixed only, at most one per ship, never on a turret.
@export var spinal: StringName = &"SX"
## LEGACY: name suffix of HardpointEmpty nodes in models built before the scale.
@export var legacy_names: Dictionary = {}


## The size of a name suffix; "" if it is no size.
func from_name(suffix: String) -> StringName:
	var size := StringName(legacy_names.get(suffix, suffix))
	return size if mount_diameters.has(String(size)) else &""
