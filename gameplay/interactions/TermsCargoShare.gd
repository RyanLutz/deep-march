extends InteractionTerms
class_name TermsCargoShare

## Terms: goods worth `share` of the target's hold value, highest unit price first, whole units
## (system-cargo_demand.md §3). An AI trade ship with a cargo drop and no hold: {"cargo_drop": true}.

@export var share: float = 0.5


func make(target: Ship, _senders: Array = []) -> Dictionary:
	if target.cargo.is_empty():
		return {"cargo_drop": true} if target.has_meta(&"cargo_drop") and target.owner_peer == 0 else {}
	return {"goods": goods_for(target.cargo, share)}


static func goods_for(cargo: Dictionary, part: float) -> Dictionary:
	var left := ceilf(TradeEncounters.cargo_value(cargo) * part)
	var keys: Array = cargo.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		return _price(a) > _price(b) or (_price(a) == _price(b) and a < b))
	var out: Dictionary = {}
	for key: String in keys:
		if left <= 0.0:
			break
		var each: int = maxi(_price(key), 1)
		var units := mini(int(cargo[key]), ceili(left / each))
		if units > 0:
			out[key] = units
			left -= units * each
	return out


static func _price(key: String) -> int:
	var good := ContentRegistry.get_good(StringName(Cargo.good_of(key)))
	return good.base_price if good != null else Fit.price(key)


func lines(terms: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var goods: Dictionary = terms.get("goods", {})
	for key: String in goods:
		var good := ContentRegistry.get_good(StringName(Cargo.good_of(key)))
		out.append(UITokens.INTERACTION_GOODS_LINE % [int(goods[key]), (good.display_name if good != null else Fit.item_name(key)).to_upper()])
	return out
