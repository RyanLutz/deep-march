extends CommanderCondition
class_name ConditionOwnLosses

## The group lost at least this share of its ships.
@export var fraction: float = 0.5


func _test(cmd: Commander) -> bool:
	return cmd.losses() >= fraction
