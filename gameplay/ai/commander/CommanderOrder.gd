extends Resource
class_name CommanderOrder

## One order of a tactic phase. `key` identifies the order slot (role), so the commander sends
## the order signals only when the order changes.

## Tools (system-ai_commander.md §12): used only by ships that have them fitted.
## Fire groups (1-based) the ships fire under an attack order or fire_on_the_move.
@export var fire_groups: Array[int] = [1]
## A ship with a tractor mount locks the group's target.
@export var tractor: bool = false
## A ship with a jammer runs it.
@export var jammer: bool = false


func issue(_cmd: Commander, _key: StringName, _ships: Array) -> void:
	pass
