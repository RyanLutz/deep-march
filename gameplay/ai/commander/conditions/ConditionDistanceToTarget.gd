extends CommanderCondition
class_name ConditionDistanceToTarget

## A ship of the group is within this distance of the target.
@export var within_m: float = 600.0


func _test(cmd: Commander) -> bool:
	return cmd.distance_to_focus() <= within_m
