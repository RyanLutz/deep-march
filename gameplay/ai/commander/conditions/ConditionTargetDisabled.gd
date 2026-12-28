extends CommanderCondition
class_name ConditionTargetDisabled

## This system of the target is disabled or broken (system-tethers_and_disruption.md §3).
@export var system: StringName = &"engines"


func _test(cmd: Commander) -> bool:
	var t := cmd.focus_ship()
	return t != null and t.systems.state(system) in [SystemDisruption.DISABLED, SystemDisruption.BROKEN]
