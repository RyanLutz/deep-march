class_name Pricing

## Pure price rules (system-economy.md §5). No node, no RNG. Good ids are Strings in every
## dictionary key (a StringName key and a String key are not the same key in all cases).
## A line is {"inputs": {good: units}, "outputs": {good: units}, "cycles": int}.

const EPS := 1e-6


## good id -> {"demand": int, "supply": int} in units per tick, from the working lines.
static func flows(lines: Array) -> Dictionary:
	var out: Dictionary = {}
	for line: Dictionary in lines:
		var cycles := int(line.get("cycles", 0))
		for g in (line.get("inputs", {}) as Dictionary):
			var f: Dictionary = out.get(String(g), {"demand": 0, "supply": 0})
			f["demand"] += int(line["inputs"][g]) * cycles
			out[String(g)] = f
		for g in (line.get("outputs", {}) as Dictionary):
			var f: Dictionary = out.get(String(g), {"demand": 0, "supply": 0})
			f["supply"] += int(line["outputs"][g]) * cycles
			out[String(g)] = f
	return out


## Goods a market lists: the role targets plus every good a line makes or uses. Sorted.
static func market_goods(targets: Dictionary, lines: Array) -> Array[String]:
	var seen: Dictionary = {}
	for g in targets:
		seen[String(g)] = true
	for g in flows(lines):
		seen[g] = true
	var out: Array[String] = []
	for g in seen:
		out.append(g)
	out.sort()
	return out


## Stock at which the price factor is 1.0: max(role target, demand x coverage_ref_ticks), at least 1.
static func reference_stock(role_target: int, demand: int, cfg: EconomyConfig) -> int:
	return maxi(1, maxi(role_target, ceili(demand * cfg.coverage_ref_ticks)))


static func capacity(reference_stock: int, cfg: EconomyConfig) -> int:
	return maxi(1, ceili(reference_stock * cfg.capacity_factor - EPS))


static func factor(stock: int, reference_stock: int, elasticity: float, cfg: EconomyConfig) -> float:
	var ratio := float(stock) / float(maxi(reference_stock, 1))
	return clampf(1.0 + cfg.price_slope * elasticity * (1.0 - ratio), cfg.price_min_factor, cfg.price_max_factor)


## Price of one unit now. `side` &"buy" = the player buys (ceil), &"sell" = the player sells (floor).
static func unit_price(good: GoodDefinition, stock: int, reference_stock: int, side: StringName, cfg: EconomyConfig) -> int:
	var mid := good.base_price * factor(stock, reference_stock, good.elasticity, cfg)
	if side == &"buy":
		return ceili(mid * (1.0 + cfg.spread / 2.0) - EPS)
	return floori(mid * (1.0 - cfg.spread / 2.0) + EPS)


## Price of n units, one at a time, the stock moving after each unit.
## Returns {"total": int, "units": int}: `units` (<= n) is how many fit (stock for a buy, room for a sell).
static func quote(good: GoodDefinition, stock: int, reference_stock: int, side: StringName, n: int, cfg: EconomyConfig) -> Dictionary:
	var units := n
	if side == &"buy":
		units = mini(n, stock)
	else:
		units = mini(n, maxi(capacity(reference_stock, cfg) - stock, 0))
	units = maxi(units, 0)
	var total := 0
	for i in units:
		total += unit_price(good, stock - i if side == &"buy" else stock + i, reference_stock, side, cfg)
	return {"total": total, "units": units}
