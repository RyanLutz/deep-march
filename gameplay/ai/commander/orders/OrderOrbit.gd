extends CommanderOrder
class_name OrderOrbit

## Circle the target at `distance_m` without an attack order: each think, the goal is `step_deg`
## ahead of the ships (the sign is the direction).

@export var distance_m: float = 1000.0
@export var step_deg: float = 45.0


func issue(cmd: Commander, key: StringName, ships: Array) -> void:
	if not cmd.has_focus():
		return
	var mid := Vector3.ZERO
	for s: Ship in ships:
		mid += s.global_position
	var from := (mid / ships.size() - cmd.focus_pos()) * Vector3(1, 0, 1)
	var dir := from.normalized() if from.length() > 1.0 else cmd.phase_dir
	cmd.send_move(key, ships, cmd.focus_pos() + dir.rotated(Vector3.UP, deg_to_rad(step_deg)) * distance_m)
