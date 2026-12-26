extends Resource
class_name CommanderOrder

## One order of a tactic phase. `key` identifies the order slot (role), so the commander sends
## the order signals only when the order changes.


func issue(_cmd: Commander, _key: StringName, _ships: Array) -> void:
	pass
