extends CommanderCondition
class_name ConditionTargetCargo

## The target carries cargo worth at least `min_value` credits.

@export var min_value: int = 500


func _test(cmd: Commander) -> bool:
	return cmd.has_focus() and cmd.focus_cargo_value() >= min_value
