extends CommanderOrder
class_name OrderCollect

## Move to the nearest loot flotsam within `radius_m` of the last kill (else the group centre);
## hold when there is none. A doctrine with collects_loot lets the ships take it.

@export var radius_m: float = 1500.0


func issue(cmd: Commander, key: StringName, ships: Array) -> void:
	var loot := cmd.loot_near(radius_m)
	if loot.is_empty():
		cmd.send_hold(key, ships)
	else:
		cmd.send_move(key, ships, (loot[0] as Node3D).global_position * Vector3(1, 0, 1))
