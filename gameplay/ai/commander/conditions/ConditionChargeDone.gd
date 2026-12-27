extends CommanderCondition
class_name ConditionChargeDone

## Every charge of the phase is this close to its fixed point (the first ship of each counts).
@export var within_m: float = 300.0


func _test(cmd: Commander) -> bool:
	return cmd.charge_left() <= within_m
