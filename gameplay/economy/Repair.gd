class_name Repair

## Pure repair cost (system-economy.md §8). Shield is free (it regenerates).


## Credits to repair one ship to full hull. 0 when nothing is missing.
static func cost(hull: float, hull_max: float, base_value: int, cfg: EconomyConfig) -> int:
	if hull_max <= 0.0 or hull >= hull_max:
		return 0
	var missing := (hull_max - maxf(hull, 0.0)) / hull_max
	return ceili(missing * cfg.repair_value_fraction * base_value - Pricing.EPS)


## Sum of the costs of ships [{"hull", "hull_max", "base_value"}].
static func total(ships: Array, cfg: EconomyConfig) -> int:
	var t := 0
	for s: Dictionary in ships:
		t += cost(float(s["hull"]), float(s["hull_max"]), int(s["base_value"]), cfg)
	return t
