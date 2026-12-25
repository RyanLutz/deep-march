class_name Cargo

## Pure hold helpers (system-economy.md §4.7). cargo: good id (String) -> units (int).
## goods: good id (String) -> GoodDefinition.
## A key that is not a good is an item (system-loadout.md §5); items and goods share the hold.


static func volume(cargo: Dictionary, goods: Dictionary) -> float:
	var v := 0.0
	for g in cargo:
		var good := goods.get(String(g)) as GoodDefinition
		v += float(cargo[g]) * (good.volume if good != null else Fit.volume(String(g)))
	return v


static func mass(cargo: Dictionary, goods: Dictionary) -> float:
	var m := 0.0
	for g in cargo:
		var good := goods.get(String(g)) as GoodDefinition
		m += float(cargo[g]) * (good.mass if good != null else Fit.mass(String(g)))
	return m
