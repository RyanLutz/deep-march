extends Node
class_name ArenaObjective

## The objective of a game mode (system-arena.md §9): content picks the script by `mode.objective`.
## This base is death match: one kill, one point. Server only, a child of MatchService.

var match_service: MatchService


func opt(key: String) -> float:
	for o: Dictionary in match_service.mode.options:
		if o["key"] == key:
			return float(match_service.cfg.mode_options.get(key, o["default"]))
	push_error("[Arena] mode has no option '%s'" % key)
	return 0.0


## Before the first spawn.
func begin() -> void:
	pass


func tick(_delta: float) -> void:
	pass


## `killer` is a roster index, -1 = none.
func died(_victim: int, killer: int) -> void:
	if killer >= 0:
		match_service.pilots[killer]["score"] += 1


func can_respawn(_pilot: int) -> bool:
	return true


## Where the pilot spawns; null = a team spawn point.
func spawn_at(_pilot: int) -> Variant:
	return null


## After the pilot's ship is in space. True = the objective flies it (no commander group).
func spawned(_pilot: int, _ship: Ship) -> bool:
	return false


func ship(net_id: int) -> Ship:
	return EntityRegistry.of(self).get_entity(net_id) as Ship if net_id != 0 else null
