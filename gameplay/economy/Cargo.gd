class_name Cargo

## Pure hold helpers (system-economy.md §4.7). cargo: good id (String) -> units (int).
## goods: good id (String) -> GoodDefinition.


static func volume(cargo: Dictionary, goods: Dictionary) -> float:
	var v := 0.0
	for g in cargo:
		v += float(cargo[g]) * (goods[String(g)] as GoodDefinition).volume
	return v


static func mass(cargo: Dictionary, goods: Dictionary) -> float:
	var m := 0.0
	for g in cargo:
		m += float(cargo[g]) * (goods[String(g)] as GoodDefinition).mass
	return m
