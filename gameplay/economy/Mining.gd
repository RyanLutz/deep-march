class_name Mining

## Pure mining rules (system-mining.md §4, §7). No state; values in data/mining_config.tres.


## Writes `ore_type` and `grade` in the look of an asteroid body (§4.3). Own RNG from the site key and object
## index, so every peer gets the same result and no other draw moves. A look without ore is not changed.
static func stamp(look: Dictionary) -> void:
	var cfg := ContentRegistry.get_mining_config()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([String(look.get("site_key", "")), int(look.get("obj_index", 0)), "/ore"])
	var type := _pick(rng, cfg.body_ore_types.get(String(look.get("asteroid_type", "")), {}))
	if type == "" or not look.has("richness"):
		return
	look["ore_type"] = type
	look["grade"] = grade_of(float(look["richness"]), cfg)


## The look of a body (AsteroidMeshBuilder.apply_look): its asteroid type, or "crystalline" for a rock with
## crystalline ore (§4.5).
static func look_type(look: Dictionary) -> String:
	return "crystalline" if String(look.get("ore_type", "")) == "crystalline" else String(look.get("asteroid_type", "rock"))


static func grade_of(richness: float, cfg: MiningConfig) -> String:
	if richness < cfg.grade_medium_min:
		return "low"
	return "medium" if richness < cfg.grade_high_min else "high"


static func ore_good(type: String, grade: String) -> StringName:
	return StringName("%s_ore_%s" % [type, grade])


static func is_ore(good: String) -> bool:
	return good.contains("_ore_")


## {ore good id: units} of a hold.
static func ores(cargo: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for g: String in cargo:
		if is_ore(g) and int(cargo[g]) > 0:
			out[g] = int(cargo[g])
	return out


## Units of `good` that still fit in the hold of `ship`.
static func room(ship: Ship, good: String) -> int:
	var free := ship.cargo_volume - Cargo.volume(ship.cargo, ContentRegistry.goods)
	return maxi(floori((free + 0.0001) / Cargo.volume({good: 1}, ContentRegistry.goods)), 0)


## Refines `units` of `ore` (a good id): {material good id: units}. One rarity roll, then one material
## per unit (§7). {} when `ore` is not an ore.
static func refine(ore: StringName, units: int, rng: RandomNumberGenerator, cfg: MiningConfig) -> Dictionary:
	var out: Dictionary = {}
	var parts := String(ore).split("_ore_")
	if parts.size() != 2 or not cfg.materials.has(parts[0]) or not cfg.rarity_chances.has(parts[1]):
		return out
	for _i in units:
		var list: Array = cfg.materials[parts[0]][_pick(rng, cfg.rarity_chances[parts[1]])]
		var m := String(list[rng.randi_range(0, list.size() - 1)])
		out[m] = int(out.get(m, 0)) + 1
	return out


## A key of `weights` by weight; "" when no weight is above 0. A weight of 0 is never picked.
static func _pick(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var total := 0.0
	for v in weights.values():
		total += float(v)
	var r := rng.randf() * total
	var last := ""
	for k: String in weights:
		if float(weights[k]) <= 0.0:
			continue
		last = k
		r -= float(weights[k])
		if r < 0.0:
			break
	return last
