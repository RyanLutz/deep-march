extends InteractionAIRule
class_name AIRuleBoarding

## AI boarding winner (system-crew_and_boarding.md §4): the first choice of `order` whose "can_<choice>" term is
## true, else `choice_id`.

@export var order: Array[StringName] = [&"take_cargo", &"capture", &"take_crew"]


func pick(_bus: LocationEventBus, _senders: Array, _target: Ship, terms: Dictionary = {}) -> StringName:
	for c in order:
		if terms.get("can_%s" % c, false):
			return c
	return choice_id
