extends CommanderOrder
class_name OrderAttack

## Attack the group's target. A target that no ship sees: move to its last known position.


func issue(cmd: Commander, key: StringName, ships: Array) -> void:
	if not cmd.has_focus():
		return
	if cmd.focus_seen():
		cmd.send_attack(key, ships, cmd.focus_id)
	else:
		cmd.send_move(key, ships, cmd.focus_pos())
