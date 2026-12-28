extends InteractionOutcome
class_name OutcomeJettison

## Drop the goods of the terms as flotsam (request_jettison, TradeEncounters). Every unit must be in the hold
## (system-cargo_demand.md §3).


func apply(bus: LocationEventBus, target: Ship, terms: Dictionary) -> bool:
	var goods: Dictionary = terms.get("goods", {})
	if not goods.keys().all(func(k: String) -> bool: return int(target.cargo.get(k, 0)) >= int(goods[k])):
		return false
	bus.request_jettison.emit(target.net_id, goods)
	return true
