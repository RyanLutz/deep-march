extends CommanderOrder
class_name OrderCharge

## One straight pass through the target: a move to a point `through_m` past it, on the line
## ships → target. The point is fixed when first given in a phase, so the heading does not follow
## the target.

@export var through_m: float = 900.0


func issue(cmd: Commander, key: StringName, ships: Array) -> void:
	if not cmd.charges.has(key):
		if not cmd.has_focus():
			return
		var mid := Vector3.ZERO
		for s: Ship in ships:
			mid += s.global_position
		var to := (cmd.focus_pos() - mid / ships.size()) * Vector3(1, 0, 1)
		var dir := to.normalized() if to.length() > 1.0 else -cmd.phase_dir
		cmd.charges[key] = cmd.focus_pos() + dir * through_m
	cmd.send_move(key, ships, cmd.charges[key])
