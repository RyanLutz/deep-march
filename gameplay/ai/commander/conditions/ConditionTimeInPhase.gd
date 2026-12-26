extends CommanderCondition
class_name ConditionTimeInPhase

@export var seconds: float = 30.0


func _test(cmd: Commander) -> bool:
	return cmd.phase_time >= seconds
