class_name TradeLife

## Trade depth rules (system-trade.md): resting stock, shortages, delivery contracts.
## Static, no nodes. Every roll is seeded by its inputs.


## {good: resting factor} of a market: the role value times a seeded per-system factor.
static func rests(role: StringName, key: String, cfg: EconomyConfig) -> Dictionary:
	var out: Dictionary = {}
	for e: Dictionary in EconomyService.role_economy(role):
		var good := String(e.get("good", ""))
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key.get_slice("/", 0) + good)
		out[good] = float(e.get("rest", 1.0)) * (1.0 + rng.randf_range(-cfg.system_rest_spread, cfg.system_rest_spread))
	return out


## Starts or ends the shortage of a market at tick `now`.
static func shortage(market: Dictionary, key: String, now: int, cfg: EconomyConfig) -> void:
	var cur: Dictionary = market.get("short", {})
	if not cur.is_empty():
		if now < int(cur["until"]) and int(cur["units"]) > 0:
			return
		market.erase("short")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/short/%d" % [key, now])
	if rng.randf() >= cfg.shortage_chance:
		return
	# A good the station uses: a demand of its lines, or a target that rests low.
	var wanted: Array = []
	var flows := Pricing.flows(market["lines"])
	for g: String in Pricing.market_goods(market["targets"], market["lines"]):
		if int(flows.get(g, {}).get("demand", 0)) > 0 or float(market.get("rest", {}).get(g, 1.0)) < 0.9:
			wanted.append(g)
	if wanted.is_empty():
		return
	wanted.sort()
	var good: String = wanted[rng.randi_range(0, wanted.size() - 1)]
	market["short"] = {"good": good, "units": cfg.shortage_units, "until": now + cfg.shortage_ticks}
	var ref := int(EconomyService.limits(market, good, cfg)["ref"])
	market["stock"][good] = mini(int(market["stock"].get(good, 0)), ref / 4)


## Contracts a station offers. `dests`: [{key, name, far}]. Same key and period, same offers.
static func offers(market: Dictionary, key: String, period: int, dests: Array, cfg: EconomyConfig) -> Array:
	var out: Array = []
	var goods: Array = Pricing.market_goods(market["targets"], market["lines"])
	if goods.is_empty() or dests.is_empty():
		return out
	goods = goods.filter(func(g: String) -> bool: return not ContentRegistry.get_good(StringName(g)).illegal)
	if goods.is_empty():
		return out
	goods.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/contract/%d" % [key, period])
	for i in cfg.contract_count:
		var good := ContentRegistry.get_good(StringName(goods[rng.randi_range(0, goods.size() - 1)]))
		var dest: Dictionary = dests[rng.randi_range(0, dests.size() - 1)]
		var units := maxi(1, roundi(cfg.contract_units * rng.randf_range(0.5, 1.0)))
		var deposit := good.base_price * units
		var rate := cfg.contract_reward_rate * (cfg.contract_far_factor if dest["far"] else 1.0)
		out.append({"id": "%d-%d-%d" % [hash(key) & 0xffff, period, i], "good": String(good.id), "units": units,
			"dest": dest["key"], "dest_name": dest["name"], "far": dest["far"], "deposit": deposit,
			"reward": roundi(deposit * rate)})
	return out


## Hold key of the cargo of a contract: it takes space and mass but cannot be sold.
static func cargo_key(c: Dictionary) -> String:
	return "contract:%s:%s" % [c["id"], c["good"]]


## Stations a contract from `key` can go to: other stations of this system, then of up to
## `far_systems` systems in jump range.
static func destinations(key: String, far_systems: int = 2) -> Array:
	var here := key.get_slice("#", 0)
	var system := LocationDirectory.system_of(StringName(here))
	var out := _stations_of(system, here, false)
	var star: SFStarRecord = null
	for o: SFStarRecord in StarField.get_destinations():
		if o.system_id == system:
			star = o
	if star == null:
		return out
	var reach := StarField.jump_range_for(star)
	var near: Array = StarField.get_destinations().filter(func(o: SFStarRecord) -> bool:
		return o != star and star.galaxy_position.distance_to(o.galaxy_position) <= reach)
	near.sort_custom(func(a: SFStarRecord, b: SFStarRecord) -> bool:
		return star.galaxy_position.distance_squared_to(a.galaxy_position) < star.galaxy_position.distance_squared_to(b.galaxy_position))
	var found := 0
	for o: SFStarRecord in near.slice(0, 8):   # ponytail: looks at the 8 nearest systems only
		var there := _stations_of(o.system_id, here, true)
		if there.is_empty():
			continue
		out.append(there[0])
		found += 1
		if found >= far_systems:
			break
	return out


static func _stations_of(system: StringName, skip_location: String, far: bool) -> Array:
	var out: Array = []
	for d: LocationDefinition in LocationDirectory.get_system(system):
		if String(d.id) == skip_location:
			continue
		for s: Dictionary in d.sites:
			var sid := String(s.get("site_id", ""))
			# Lawful stations only: black market outposts take no contracts.
			if sid == "hub_station" or (sid == "outpost" and not FactionData.has_black_market(String(s.get("owner", "")))):
				out.append({"key": StationGenerator.site_key(d.id, 0), "far": far,
					"name": "%s (%s)" % [d.display_name, String(system)] if far else d.display_name})
				break
	return out
