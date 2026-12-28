extends CommanderOrder
class_name OrderCharge

## One straight pass through the target: a move to a point `through_m` past it, on the line
## ships → target. The point is fixed when first given in a phase, so the heading does not follow
## the target.

@export var through_m: float = 900.0
## Ships with a ram (Ship.has_ram, phase-damage_resolution.md §Ramming) charge into the target: their goal is
## `through_m` past the target's current position on the line from the first ram ship, given again as the
## target moves, until that ship has passed the target (then it flies on to the last goal).
@export var ram: bool = false
## A ram goal that moved more than this is sent again (the doctrine's repath_m is too coarse to hit a ship).
@export var ram_repath_m: float = 10.0


func issue(cmd: Commander, key: StringName, ships: Array) -> void:
	if not cmd.memo.has(key):
		if not cmd.has_focus():
			return
		var mid := Vector3.ZERO
		for s: Ship in ships:
			mid += s.global_position
		var to := (cmd.focus_pos() - mid / ships.size()) * Vector3(1, 0, 1)
		var dir := to.normalized() if to.length() > 1.0 else -cmd.phase_dir
		cmd.memo[key] = [dir, cmd.focus_pos() + dir * through_m]   # [charge direction, fixed pass point]
	var rams: Array = ships.filter(func(s: Ship) -> bool: return s.has_ram()) if ram else []
	var rest: Array = ships.filter(func(s: Ship) -> bool: return not rams.has(s))
	if rest.is_empty():
		cmd.charges.erase(key)   # no ship flies the fixed pass point (charge done counts the rams)
	else:
		cmd.charges[key] = cmd.memo[key][1]
		cmd.send_move(key, rest, cmd.charges[key])
	if not rams.is_empty() and cmd.has_focus():
		var ram_key := StringName(String(key) + "_ram")
		var to := (cmd.focus_pos() - (rams[0] as Ship).global_position) * Vector3(1, 0, 1)
		if not cmd.charges.has(ram_key) or to.dot(cmd.memo[key][0]) > 0.0:   # not past the target yet
			cmd.charges[ram_key] = cmd.focus_pos() + to.normalized() * through_m
		cmd.send_move(ram_key, rams, cmd.charges[ram_key], ram_repath_m)
