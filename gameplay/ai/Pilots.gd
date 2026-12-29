class_name Pilots
extends RefCounted

## Named pilots (system-ai/system-pilots.md §6). A pilot is a record, not a node:
## {id, name, job, skill, faction, seed, commander?}. A drone's record holds only skill and seed (no NPC).
## Server only.

const CFG: PilotConfig = preload("res://data/pilot_config.tres")

static var _next_id: int = 1


static func create(skill: StringName, faction: String, seed_value: int) -> Dictionary:
	var f := ContentRegistry.get_faction(faction)
	var names: Array = f.name_vocabulary.get("pilot", []) if f != null else []
	if names.is_empty():
		names = Array(CFG.names)
	_next_id += 1
	return {"id": _next_id, "name": names[absi(hash([seed_value, "name"])) % names.size()], "job": "pilot",
		"skill": String(skill), "faction": faction, "seed": seed_value}


## One level of `mix` (id -> weight), the same for the same seed.
static func roll(mix: Dictionary, seed_value: int) -> StringName:
	var keys: Array = mix.keys().map(func(k: Variant) -> String: return String(k))
	keys.sort()
	var total := 0.0
	for k: String in keys:
		total += float(mix.get(k, mix.get(StringName(k), 0.0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var at := rng.randf() * total
	for k: String in keys:
		at -= float(mix.get(k, mix.get(StringName(k), 0.0)))
		if at <= 0.0:
			return StringName(k)
	return StringName(keys.back()) if not keys.is_empty() else &""


static func mix_of(faction: String) -> Dictionary:
	var f := ContentRegistry.get_faction(faction)
	return f.skill_mix if f != null and not f.skill_mix.is_empty() else CFG.skill_mix


static func commander_skill_of(faction: String) -> StringName:
	var f := ContentRegistry.get_faction(faction)
	return f.commander_skill if f != null and f.commander_skill != &"" else CFG.commander_skill


static func skill_of(pilot: Dictionary) -> PilotSkill:
	var s := ContentRegistry.get_pilot_skill(String(pilot.get("skill", "")))
	return s if s != null else CFG.unpiloted


static func is_npc(pilot: Dictionary) -> bool:
	return pilot.has("name")


## The next seed of the ships spawned under `parent`: the same spawn order gives the same pilots.
static func spawn_seed(parent: Node) -> int:
	var n := int(parent.get_meta(&"pilot_n", 0))
	parent.set_meta(&"pilot_n", n + 1)
	var inst := parent as LocationInstance
	var place: String = String(inst.definition.id) if inst != null and inst.definition != null else String(parent.name)
	return hash([StarField.get_galaxy_seed(), place, n])


## The pilot of a new AI ship, by `mix` (empty = the faction's). A ship with no quarters gets no NPC.
static func assign(ship: Ship, seed_value: int, mix: Dictionary = {}) -> void:
	var level := roll(mix if not mix.is_empty() else mix_of(ship.faction), seed_value)
	ship.pilot = create(level, ship.faction, seed_value) if int(ship.crew_limits.get("capacity", 0)) > 0 \
			else {"skill": String(level), "seed": seed_value}
