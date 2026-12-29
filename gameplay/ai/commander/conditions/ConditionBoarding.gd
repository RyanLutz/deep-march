extends CommanderCondition
class_name ConditionBoarding

## The last boarding of the group on the target ended with one of `results` (empty: any end). `won` and the
## refusals do not count as an end (system-crew_and_boarding.md §5).
@export var results: Array[StringName] = []


func _test(cmd: Commander) -> bool:
	var r := cmd.boarding_result()
	return r != &"" and (results.is_empty() or r in results)
