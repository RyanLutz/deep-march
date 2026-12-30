extends Node
class_name RaidDirector

## Server, global: one record per off-screen or on-screen raid group of every faction whose data has a
## "raid" doctrine (system-ai_commander.md §7). A record has ships only while a player is in its
## location. It moves no ship: ships are spawned once and fly themselves under a Commander.
## Task: travel → raid → return (then the record is removed).

var config: DirectorConfig = preload("res://data/director_config.tres")
## { id, faction, doctrine, ships: [{ship_class, variant}], from, system, location, task, t,
##   commander: Commander or null, spawned: {net_id: ship entry} }
var records: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()

var _next_id := 1
var _think_t := 0.0
var _factory: ShipFactory
var _perf: Node


func _ready() -> void:
	_perf = PerformanceMonitor
	_factory = ShipFactory.new()
	add_child(_factory)
	rng.randomize()


func _process(delta: float) -> void:
	_think_t += delta
	for r in records:
		r.t += delta
	_advance()
	if _think_t >= config.think_s:
		_think_t = 0.0
		_perf.begin("AI.director")
		plan(_player_locations())
		_perf.end("AI.director")


## A new raid group of `faction` from `from` to the location `location_id`; {} if the faction has no
## raid doctrine or the target system is at its cap.
func send_raid(faction: String, from: StringName, location_id: StringName) -> Dictionary:
	var doctrine := raid_doctrine(faction)
	var system := LocationDirectory.system_of(location_id)
	if doctrine == null or active_in(system) >= config.raid_cap_per_system:
		return {}
	var ships: Array = []
	for e: Dictionary in doctrine.raid_ships:
		for i in int(e.get("count", 1)):
			# The pilot stays with the entry, so a survivor is the same person (system-pilots.md §6).
			var seed_value := hash([StarField.get_galaxy_seed(), "raid", _next_id, ships.size()])
			var mix: Dictionary = doctrine.raid_skill_mix if not doctrine.raid_skill_mix.is_empty() else Pilots.mix_of(faction)
			ships.append({ "ship_class": String(e.get("ship_class", "")), "variant": String(e.get("variant", "")),
				"pilot": Pilots.create(Pilots.roll(mix, seed_value), faction, seed_value) })
	var r := { "id": _next_id, "faction": faction, "doctrine": doctrine, "ships": ships, "from": from,
		"system": system, "location": location_id, "task": &"travel", "t": 0.0, "commander": null, "spawned": {} }
	_next_id += 1
	records.append(r)
	print("[RaidDirector] %s raid %d: %s → %s (%d ships)" % [faction, r.id, from, location_id, ships.size()])
	return r


func active_in(system: StringName) -> int:
	return records.filter(func(r: Dictionary) -> bool: return r.system == system).size()


static func raid_doctrine(faction: String) -> Doctrine:
	var f := ContentRegistry.get_faction(faction)
	var d := ContentRegistry.get_doctrine(StringName(f.doctrines.get("raid", ""))) if f != null else null
	return d if d != null and not d.raid_ships.is_empty() else null


## Raids for the systems of `locations` (where the players are).
func plan(locations: Array) -> void:
	for location_id: StringName in locations:
		var system := LocationDirectory.system_of(location_id)
		for faction: String in ContentRegistry.get_all_ids("factions"):
			var doctrine := raid_doctrine(faction)
			if doctrine == null or active_in(system) >= config.raid_cap_per_system \
					or not is_unsecured(system, faction) or rng.randf() >= doctrine.raid_chance:
				continue
			var from := source_for(faction, system)
			if from != &"":
				send_raid(faction, from, location_id)


## Owner of a system, or the owner of one of its locations.
static func controls(faction: String, system: StringName) -> bool:
	var seed := StarField.get_galaxy_seed()
	var star := StarField.record_for(system)
	var locations := LocationDirectory.get_system(system)
	if locations.any(func(d: LocationDefinition) -> bool: return String(d.faction) == faction):
		return true
	return SiteGenerator.is_populated(String(system), seed, String(star.star_type) if star != null else "") \
		and String(SiteGenerator.system_owner(LocationDirectory.bodies_of(system), String(system), seed)) == faction


func is_unsecured(system: StringName, faction: String) -> bool:
	var star := StarField.record_for(system)
	if controls(faction, system):
		return false
	return not SiteGenerator.is_populated(String(system), StarField.get_galaxy_seed(),
			String(star.star_type) if star != null else "") \
		or SiteGenerator.lawlessness(String(system)) >= config.unsecured_lawlessness


## The nearest system in jump range that the faction controls, &"" if none.
# ponytail: generates each checked neighbour system once (cached); precompute control when factions hold territory
func source_for(faction: String, target: StringName) -> StringName:
	var to := StarField.record_for(target)
	if to == null:
		return &""
	var near := StarField.get_destinations().filter(func(s: SFStarRecord) -> bool:
		return s.system_id != target and s.can_reach(to))
	near.sort_custom(func(a: SFStarRecord, b: SFStarRecord) -> bool:
		return a.galaxy_position.distance_squared_to(to.galaxy_position) < b.galaxy_position.distance_squared_to(to.galaxy_position))
	for s: SFStarRecord in near.slice(0, config.source_candidates):
		if controls(faction, s.system_id):
			return s.system_id
	return &""


func _advance() -> void:
	for r in records.duplicate():
		var spawned: bool = r.commander != null
		if spawned and not is_instance_valid(r.commander):   # group gone, or its instance was freed
			r.commander = null
			r.spawned = {}
			spawned = false
		match r.task:
			&"travel":
				if r.t >= config.raid_travel_s:
					_set_task(r, &"raid")
			&"raid":
				if r.t >= (r.doctrine as Doctrine).raid_duration_s:
					_set_task(r, &"return")
					if spawned:
						(r.commander as Commander).withdraw()
				elif not spawned:
					var inst := _occupied(r.location)
					if inst != null:
						_spawn(r, inst)
			&"return":
				if not spawned and r.t >= config.raid_travel_s:
					records.erase(r)
		if (r.ships as Array).is_empty():
			records.erase(r)


func _set_task(r: Dictionary, task: StringName) -> void:
	r.task = task
	r.t = 0.0


## The active instance of a location that a player is in, or null.
func _occupied(location_id: StringName) -> LocationInstance:
	for rec: PlayerRecord in Session.records.values():
		if rec.bus != null and is_instance_valid(rec.bus):
			var inst := rec.bus.get_parent() as LocationInstance
			if inst != null and inst.definition.id == location_id:
				return inst
	return null


func _player_locations() -> Array:
	var out: Array = []
	for rec: PlayerRecord in Session.records.values():
		if rec.bus != null and is_instance_valid(rec.bus):
			var inst := rec.bus.get_parent() as LocationInstance
			if inst != null and not inst.definition.id in out:
				out.append(inst.definition.id)
	return out


## Arrival at an entry point. The group's route is the location's stations (else its centre).
func _spawn(r: Dictionary, inst: LocationInstance) -> void:
	var def := inst.definition
	var doctrine: Doctrine = r.doctrine
	var entry: Vector3 = def.entry_points[rng.randi() % def.entry_points.size()].position \
		if not def.entry_points.is_empty() else Vector3.ZERO
	var goals: Array[Vector3] = []
	for s: Dictionary in def.sites:
		var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
		if sd != null and sd.category == "station":
			goals.append(s.get("position", Vector3.ZERO))
	if goals.is_empty():
		goals = [Vector3.ZERO]
	var ships: Array = []
	var spawned: Dictionary = {}
	var side := (-entry).cross(Vector3.UP).normalized() if entry.length() > 0.001 else Vector3.RIGHT
	for i in (r.ships as Array).size():
		var e: Dictionary = r.ships[i]
		var to := goals[0] - entry
		var ship := _factory.spawn_ship(e.ship_class, e.variant, entry + side * config.arrival_spacing_m * i,
			r.faction, false, e.get("loadout", ShipFactory.NPC_DRAW), doctrine.raid_ai_profile, inst, 0, false, atan2(-to.x, -to.z)) as Ship
		if ship == null:
			continue
		ship.pilot = e["pilot"]   # shared, so a change (commander) stays in the record
		e["loadout"] = ship.npc_loadout
		var ai := ship.get_node("AIController") as AIController
		ai.route.assign(goals)
		ai.route_dwell.assign(goals.map(func(_g: Vector3) -> float: return 0.0))
		ships.append(ship)
		spawned[ship.net_id] = e
	if ships.is_empty():
		r.ships = []
		return
	r.spawned = spawned
	r.commander = Commander.create(inst, r.faction, doctrine, ships, doctrine.raid_commander_skill)
	if not inst.has_meta(&"raid_losses_hooked"):
		inst.set_meta(&"raid_losses_hooked", true)
		inst.bus.ship_destroyed.connect(_on_ship_destroyed)


## Losses go back into the record.
func _on_ship_destroyed(ship: Node, _pos: Vector3, _faction: String, _damage_type: String) -> void:
	var id := EntityRegistry.id_of(ship)
	for r in records:
		if (r.spawned as Dictionary).has(id):
			(r.ships as Array).erase(r.spawned[id])   # entries are equal by value: one is removed
			r.spawned.erase(id)
