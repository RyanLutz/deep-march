extends CommanderCondition
class_name ConditionHostileContact

## At least `min_count` hostile contacts (seen or remembered).
@export var min_count: int = 1


func _test(cmd: Commander) -> bool:
	return cmd.contacts.size() >= min_count
