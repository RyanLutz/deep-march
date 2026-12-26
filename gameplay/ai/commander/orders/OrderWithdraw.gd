extends CommanderOrder
class_name OrderWithdraw

## Fly away from the contacts and leave the location.


func issue(cmd: Commander, key: StringName, ships: Array) -> void:
	cmd.send_withdraw(key, ships)
