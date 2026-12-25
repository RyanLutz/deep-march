class_name Cargo

## Pure hold helpers (system-economy.md §4.7). cargo: good id (String) -> units (int).
## goods: good id (String) -> GoodDefinition.
## A key that is not a good is an item (system-loadout.md §5); items and goods share the hold.


## The good id inside a hold key ("contract:<id>:<good>" or a plain key).
static func good_of(key: String) -> String:
	return key.get_slice(":", 2) if key.begins_with("contract:") else key


## True for a loadout item: not a good, not contract cargo.
static func is_item(key: String) -> bool:
	return not key.begins_with("contract:") and not ContentRegistry.goods.has(key)


static func volume(cargo: Dictionary, goods: Dictionary) -> float:
	var v := 0.0
	for g in cargo:
		var good := goods.get(good_of(String(g))) as GoodDefinition
		v += float(cargo[g]) * (good.volume if good != null else Fit.volume(String(g)))
	return v


static func mass(cargo: Dictionary, goods: Dictionary) -> float:
	var m := 0.0
	for g in cargo:
		var good := goods.get(good_of(String(g))) as GoodDefinition
		m += float(cargo[g]) * (good.mass if good != null else Fit.mass(String(g)))
	return m
