extends CommanderCondition
class_name ConditionTargetDestroyed

## The target of the group was destroyed in this phase.


func _test(cmd: Commander) -> bool:
	return cmd.target_destroyed
