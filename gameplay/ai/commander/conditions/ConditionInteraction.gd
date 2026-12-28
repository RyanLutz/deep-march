extends CommanderCondition
class_name ConditionInteraction

## The last interaction `interaction` with the target ended with one of `results` (empty: any result).

@export var interaction: StringName
@export var results: Array[StringName] = []


func _test(cmd: Commander) -> bool:
	var r := cmd.interaction_result(interaction)
	return r != &"" and (results.is_empty() or r in results)
