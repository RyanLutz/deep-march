extends InteractionOutcome
class_name OutcomeBoarding

## A boarding winner's choice (system-crew_and_boarding.md §4): asks the BoardingService to do `action`
## (take_cargo, take_crew, capture, leave). False when the terms say it cannot be done.

@export var action: StringName = &"leave"


func apply(bus: LocationEventBus, target: Ship, terms: Dictionary) -> bool:
	if not terms.get("can_%s" % action, false):
		return false
	bus.request_boarding_outcome.emit(target.net_id, action)
	return true
