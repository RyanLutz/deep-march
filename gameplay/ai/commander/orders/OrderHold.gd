extends CommanderOrder
class_name OrderHold

## Stop where the ship is now.


func issue(cmd: Commander, key: StringName, ships: Array) -> void:
	cmd.send_hold(key, ships)
