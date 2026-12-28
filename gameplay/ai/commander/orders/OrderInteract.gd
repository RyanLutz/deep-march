extends CommanderOrder
class_name OrderInteract

## Once per phase: send the interaction `interaction` to the target (system-ship_interactions.md), then close
## to `distance_m` from it on the line target → group. Ships under a move order hold fire.

@export var interaction: StringName
@export var distance_m: float = 600.0


func issue(cmd: Commander, key: StringName, ships: Array) -> void:
	if not cmd.has_focus():
		return
	if not cmd.memo.has(key):
		cmd.memo[key] = true
		cmd.request_interaction(ships, interaction)
	var mid := Vector3.ZERO
	for s: Ship in ships:
		mid += s.global_position
	var from := (mid / ships.size() - cmd.focus_pos()) * Vector3(1, 0, 1)
	var dir := from.normalized() if from.length() > 1.0 else cmd.phase_dir
	cmd.send_move(key, ships, cmd.focus_pos() + dir * distance_m)
