extends Resource
class_name CommanderCondition

@export var invert: bool = false


func check(cmd: Commander) -> bool:
	return _test(cmd) != invert


func _test(_cmd: Commander) -> bool:
	return false
