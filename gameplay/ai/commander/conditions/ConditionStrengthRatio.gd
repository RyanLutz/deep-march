extends CommanderCondition
class_name ConditionStrengthRatio

## Own strength (hull + shield) over the strength of the seen hostiles is at least `ratio`.
@export var ratio: float = 1.0


func _test(cmd: Commander) -> bool:
	return cmd.strength_ratio() >= ratio
