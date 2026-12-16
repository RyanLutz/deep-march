class_name SFStarRecord
extends RefCounted

## Unique catalog index.
var id: int

## Position in galaxy space (not world/scene space).
var galaxy_position: Vector3

## Recomputed on each warp — normalized direction from player system to this star.
var sky_direction: Vector3

## &"red_dwarf", &"yellow_dwarf", &"blue_giant", &"neutron_star", &"white_dwarf"
var star_type: StringName

## Derived from star_type + galactic position color gradient at generation.
var color: Color

## Angular size on sky dome; derived from type luminosity.
var apparent_size: float

## Luminosity weight; blue giants > 1.0, red dwarfs < 0.5.
var brightness: float

## Stable unique name (e.g. "sys_00421").
var system_id: StringName

## Deferred to Economy spec.
var faction_id: StringName


## Jump rule (system-galaxy_map.md §11): within the jump range (StarField.jump_range_for).
func can_reach(to: SFStarRecord) -> bool:
	return galaxy_position.distance_to(to.galaxy_position) <= StarField.jump_range_for(self)


## Jump charge time to `to` (system-warp_transition.md): longer for a jump nearer this system's range.
func jump_charge_time(to: SFStarRecord, min_sec: float, max_sec: float) -> float:
	var t := clampf(galaxy_position.distance_to(to.galaxy_position) / maxf(StarField.jump_range_for(self), 1.0), 0.0, 1.0)
	return lerpf(min_sec, max_sec, t)
