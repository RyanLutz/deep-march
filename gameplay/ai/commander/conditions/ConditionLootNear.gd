extends CommanderCondition
class_name ConditionLootNear

## Loot flotsam lies within `radius_m` of the last kill (else of the group centre).
@export var radius_m: float = 1500.0


func _test(cmd: Commander) -> bool:
	return not cmd.loot_near(radius_m).is_empty()
