extends CommanderOrder
class_name OrderMove

## Move to a point `distance_m` from the target, `bearing_deg` off the line target → group
## (0 = straight in, +-90 = a flank). The line is taken when the phase starts.

@export var bearing_deg: float = 0.0
@export var distance_m: float = 500.0


func issue(cmd: Commander, key: StringName, ships: Array) -> void:
	if not cmd.has_focus():
		return
	var dir := cmd.phase_dir.rotated(Vector3.UP, deg_to_rad(bearing_deg))
	cmd.send_move(key, ships, cmd.focus_pos() + dir * distance_m)
