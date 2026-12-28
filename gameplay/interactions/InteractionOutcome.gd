extends Resource
class_name InteractionOutcome

## What a choice does on the server (system-ship_interactions.md §2). Returns false when it cannot be done.


func apply(_bus: LocationEventBus, _target: Ship, _terms: Dictionary) -> bool:
	return true
