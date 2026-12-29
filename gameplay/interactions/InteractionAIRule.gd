extends Resource
class_name InteractionAIRule

## Picks the answer of an AI target at once (system-ship_interactions.md §2). Base: the first choice.

@export var choice_id: StringName


func pick(_bus: LocationEventBus, _senders: Array, _target: Ship, _terms: Dictionary = {}) -> StringName:
	return choice_id
