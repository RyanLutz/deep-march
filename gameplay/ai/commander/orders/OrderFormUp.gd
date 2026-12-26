extends CommanderOrder
class_name OrderFormUp

## Fly in formation on the first ship of `on_role`. A ship may still engage on its own.

@export var on_role: StringName = &""


func issue(cmd: Commander, key: StringName, ships: Array) -> void:
	var anchor := cmd.first_of_role(on_role)
	if anchor != null:
		cmd.send_formation(key, ships.filter(func(s: Ship) -> bool: return s != anchor), anchor)
