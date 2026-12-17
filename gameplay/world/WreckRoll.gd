class_name WreckRoll

## Wreck rolls of system-sites_derelict.md: war rate, technology id, trap. Every roll has its own seed,
## so no other generation draw moves, and the result is the same on every visit.

static func config() -> WreckConfig:
	return ResourceLoader.load("res://data/wreck_config.tres")


## Wrecks per tick of a system: lawlessness, a pirate hideout in the system, seeded noise.
static func war_rate(system_id: StringName, galaxy_seed: int) -> float:
	var c := config()
	var rate := c.war_base + c.war_lawlessness_gain * SiteGenerator.lawlessness(String(system_id))
	for d: LocationDefinition in LocationDirectory.get_system(system_id):
		if d.kind == c.hideout_kind:
			rate += c.war_hideout_bonus
			break
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([galaxy_seed, String(system_id), "war_rate"])
	return rate + rng.randf() * c.war_noise


## {"tech": id or "", "trap": blast Dictionary or {}} of one wreck. `size`: hull part count.
## The id comes from the list of `faction`; an unknown faction holds none.
static func roll(roll_seed: Array, faction: String, size: int) -> Dictionary:
	var c := config()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(roll_seed)
	var list: Array = c.technologies.get(faction, [])
	var has_tech := rng.randf() < c.tech_chance + c.size_bonus * size   # always drawn: same stream layout
	var id: String = String(list[rng.randi() % list.size()]) if has_tech and not list.is_empty() else ""
	var trapped := rng.randf() < c.trap_chance
	return {"tech": id, "trap": c.trap.duplicate() if trapped else {}}
