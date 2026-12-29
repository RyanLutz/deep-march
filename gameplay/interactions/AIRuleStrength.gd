extends InteractionAIRule
class_name AIRuleStrength

## `yes` when the senders' hull + shield is at least `ratio` × that of the target side (ships of its
## faction within `side_radius_m`), else `no` (system-ship_interactions.md §5).

@export var ratio: float = 2.0
@export var side_radius_m: float = 2000.0
@export var no: StringName = &"refuse"


func pick(bus: LocationEventBus, senders: Array, target: Ship, _terms: Dictionary = {}) -> StringName:
	var side := bus.registry.query_radius(&"ship", target.global_position, side_radius_m) \
		.filter(func(s: Node) -> bool: return s is Ship and (s as Ship).faction == target.faction)
	return choice_id if _strength(senders) >= ratio * _strength(side) else no


static func _strength(ships: Array) -> float:
	var sum := 0.0
	for s in ships:
		if s is Ship and is_instance_valid(s):
			sum += (s as Ship).hull_hp + (s as Ship).shield_hp
	return sum
