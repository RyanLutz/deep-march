extends Node

## Scans /content/ at startup and indexes ships, weapons, modules, and effects
## by folder name. All content is Resource-driven (`.tres`) — adding a new ship
## requires only a new folder with a `.tres` file.

const _BALANCE = preload("res://core/resources/default_balance.tres")

var ships: Dictionary = {}       # id -> ShipDefinition
var weapons: Dictionary = {}     # id -> WeaponDefinition
var weapon_types: Dictionary = {} # id -> WeaponTypeDefinition
var projectiles: Dictionary = {} # id -> ProjectileDefinition (system-projectile_data.md)
var modules: Dictionary = {}     # id -> ModuleDefinition
var cores: Dictionary = {}       # id -> CoreDefinition (system-loadout.md §5)
var effect_atoms: Dictionary = {}      # id -> AtomResource subclass
var effect_composites: Dictionary = {} # id -> EffectResource
var systems: Dictionary = {}     # system id (folder) -> SystemData (authored systems)
var locations: Dictionary = {}   # folder -> LocationDefinition (hand-authored, system-locations.md §5.2)
var flotsam: Dictionary = {}          # flotsam id (folder) -> FlotsamDefinition (system-sites_flotsam.md §3)
var traffic_types: Dictionary = {}    # traffic type id (folder) -> TrafficType (system-sites_traffic.md)
var sites: Dictionary = {}            # site id (folder) -> SiteDefinition (system-sites.md §4.1)
var location_kinds: Dictionary = {}   # kind id (folder) -> LocationKind (system-locations.md §4.6)
var station_modules: Dictionary = {}  # id -> StationModuleDefinition (system-stations.md §6.1)
var stations: Dictionary = {}         # id -> StationDefinition (system-stations.md §6.2)
var station_roles: Dictionary = {}    # id -> StationRoleDefinition (system-stations.md §13.7)
var goods: Dictionary = {}            # id -> GoodDefinition (system-economy.md §4.1)
var interactions: Dictionary = {}     # id -> Interaction (system-ship_interactions.md §2)
var pilot_skills: Dictionary = {}    # id (folder) -> PilotSkill (system-pilots.md §4)
var doctrines: Dictionary = {}        # id -> Doctrine (system-ai_commander.md §5)
var _station_config: StationConfig
var _carrier_config: CarrierConfig
var _economy_config: EconomyConfig
var _mining_config: MiningConfig
var _factions: Dictionary = {}   # id -> FactionData
var _ai_profiles: Dictionary = {} # id -> AIProfile
var _damage_types: Dictionary = {} # id -> DamageTypeData
var _mounts: Dictionary = {}       # projectile id -> size of its weapon, filled on demand
var _surfaces: Dictionary = {}     # id -> SurfaceData

var _perf: Node

func _ready() -> void:
	_perf = PerformanceMonitor

	_perf.begin("ContentRegistry.load")

	_scan_content_directory("res://content/ships", ships, "ship.tres")
	_scan_content_directory("res://content/weapons", weapons, "weapon.tres")
	_scan_content_directory("res://content/weapon_types", weapon_types, "type.tres")
	_scan_content_directory("res://content/projectiles", projectiles, "projectile.tres")
	_scan_content_directory("res://content/modules", modules, "module.tres")
	_scan_content_directory("res://content/cores", cores, "core.tres")
	_scan_content_directory("res://content/effects/atoms", effect_atoms, "atom.tres")
	_scan_content_directory("res://content/effects/composites", effect_composites, "effect.tres")
	_scan_content_directory("res://content/systems", systems, "system.tres")
	_scan_content_directory("res://content/locations", locations, "location.tres")
	_scan_content_directory("res://content/location_kinds", location_kinds, "kind.tres")
	_scan_content_directory("res://content/sites", sites, "site.tres")
	_scan_content_directory("res://content/flotsam", flotsam, "flotsam.tres")
	_scan_content_directory("res://content/traffic_types", traffic_types, "traffic_type.tres")
	# station_modules/<faction>/<part>-<x>x<z>/: keyed by the definition's id, not the folder.
	for faction in ResourceLoader.list_directory("res://content/station_modules"):
		if faction.ends_with("/") and not faction.begins_with("."):
			var found: Dictionary = {}
			_scan_content_directory("res://content/station_modules/" + faction.trim_suffix("/"), found, "station_module.tres")
			for def: StationModuleDefinition in found.values():
				station_modules[String(def.id)] = def
	_scan_content_directory("res://content/stations", stations, "station.tres")
	_scan_content_directory("res://content/station_roles", station_roles, "role.tres")
	_scan_content_directory("res://content/goods", goods, "good.tres")
	_scan_content_directory("res://content/pilot_skills", pilot_skills, "pilot_skill.tres")
	_scan_content_directory("res://content/doctrines", doctrines, "doctrine.tres")
	_scan_content_directory("res://content/interactions", interactions, "interaction.tres")
	_scan_data_directory("res://data/factions", _factions)
	_scan_data_directory("res://data/ai_profiles", _ai_profiles)
	_scan_data_directory("res://data/damage_types", _damage_types)
	_scan_data_directory("res://data/surfaces", _surfaces)

	_perf.end("ContentRegistry.load")
	_warn_size_classes()
	_warn_economy()
	_check_doctrines()
	_check_weapons()

	print("[ContentRegistry] Loaded: %d ships, %d weapons, %d modules, %d effect atoms, %d effect composites, %d factions, %d AI profiles, %d damage types, %d station modules, %d stations, %d station roles, %d goods" % [
		ships.size(), weapons.size(), modules.size(),
		effect_atoms.size(), effect_composites.size(),
		_factions.size(), _ai_profiles.size(), _damage_types.size(),
		station_modules.size(), stations.size(), station_roles.size(), goods.size()
	])


## A ship with no valid size class cannot dock (refused `unknown_size_class`, system-docking.md §3.1).
func _warn_size_classes() -> void:
	var order: Array[StringName] = get_station_config().ship_size_order
	for id: String in ships:
		var sc: StringName = (ships[id] as ShipDefinition).size_class
		if sc == &"" or not order.has(sc):
			push_warning("ContentRegistry: ship '%s' has size_class '%s' (not in ship_size_order); it cannot dock" % [id, sc])


## A faction made at run time (arena teams, system-arena.md §6); not a file in data/factions.
func register_faction(f: FactionData) -> void:
	_factions[f.id] = f


func get_pilot_skill(id: String) -> PilotSkill:
	return pilot_skills.get(id, null)


func get_doctrine(id: StringName) -> Doctrine:
	return doctrines.get(String(id), null)


func get_interaction(id: StringName) -> Interaction:
	return interactions.get(String(id), null)


## Every role tag of every ship class.
func known_roles() -> Array:
	var out: Array = []
	for s: ShipDefinition in ships.values():
		for r in s.roles:
			if not r in out:
				out.append(r)
	return out


func _check_doctrines() -> void:
	var roles := known_roles()
	for id: String in doctrines:
		for e: String in (doctrines[id] as Doctrine).errors(roles):
			push_error("ContentRegistry: doctrine '%s': %s" % [id, e])
	for f: FactionData in _factions.values():
		for d: Variant in f.doctrines.values():
			if not doctrines.has(String(d)):
				push_error("ContentRegistry: faction '%s' names unknown doctrine '%s'" % [f.id, d])


## Ids equal the folder names, and every name in the data exists.
func _check_weapons() -> void:
	for id: String in projectiles:
		var p: ProjectileDefinition = projectiles[id]
		for e: String in p.errors() + ([] if p.id == id else ["id is '%s'" % p.id]):
			push_error("ContentRegistry: projectile '%s': %s" % [id, e])
	for id: String in weapons:
		var w: WeaponDefinition = weapons[id]
		if w.id != id:
			push_error("ContentRegistry: weapon '%s': id is '%s'" % [id, w.id])
		for e in weapon_errors(w):
			push_error("ContentRegistry: weapon '%s': %s" % [id, e])


## Data errors of a weapon (system-weapon_data.md §2).
func weapon_errors(w: WeaponDefinition) -> Array[String]:
	var out: Array[String] = []
	var t := get_weapon_type(w.type)
	if t == null:
		out.append("unknown type '%s'" % w.type)
	elif not w.test_data and w.ammo_type != "" and (t.ammo_class == "" or not w.ammo_type.begins_with(t.ammo_class + "_")):
		out.append("ammo_type '%s' is not of class '%s'" % [w.ammo_type, t.ammo_class])
	if not projectiles.has(w.default_projectile):
		out.append("unknown default projectile '%s'" % w.default_projectile)
	return out


## Role targets and module lines that name an unknown good are ignored by the economy (system-economy.md §11).
func _warn_economy() -> void:
	for r: StationRoleDefinition in station_roles.values():
		for e: Dictionary in r.economy:
			if not goods.has(String(e.get("good", ""))):
				push_warning("ContentRegistry: role '%s' names unknown good '%s'" % [r.id, e.get("good", "")])
	for m: StationModuleDefinition in station_modules.values():
		for line: Dictionary in m.production:
			for side in ["inputs", "outputs"]:
				for g in (line.get(side, {}) as Dictionary):
					if not goods.has(String(g)):
						push_warning("ContentRegistry: module '%s' line names unknown good '%s'" % [m.id, g])


func _scan_content_directory(base_path: String, target: Dictionary, filename: String) -> void:
	# N-09: ResourceLoader lists and checks by the editor file names, so the scan also
	# works in exported builds (binary-converted .tres become .remap entries there).
	for entry in ResourceLoader.list_directory(base_path):
		var folder := entry.trim_suffix("/")
		if entry.ends_with("/") and not folder.begins_with("."):
			var tres_path := "%s/%s/%s" % [base_path, folder, filename]
			if ResourceLoader.exists(tres_path):
				var res: Resource = ResourceLoader.load(tres_path)
				if res != null:
					# Set internal metadata for asset path resolution
					if res.has_method("set"):
						res.set("_id", folder)
						res.set("_base_path", "%s/%s" % [base_path, folder])
					target[folder] = res
				else:
					push_error("ContentRegistry: failed to load %s" % tres_path)


func _scan_data_directory(base_path: String, target: Dictionary) -> void:
	for file in ResourceLoader.list_directory(base_path):   # N-09, see above
		if file.ends_with(".tres"):
			var tres_path := "%s/%s" % [base_path, file]
			var res: Resource = ResourceLoader.load(tres_path)
			if res != null:
				var id := file.get_basename()
				if res is FactionData:
					id = res.id if not res.id.is_empty() else id
				elif res is AIProfile:
					id = res.id if not res.id.is_empty() else id
				target[id] = res
			else:
				push_error("ContentRegistry: failed to load %s or wrong type" % tres_path)


# ─── Public API ─────────────────────────────────────────────────────────────

func get_ship(id: String) -> ShipDefinition:
	return ships.get(id, null)


func get_weapon(id: String) -> WeaponDefinition:
	return weapons.get(id, null)


func get_weapon_type(id: StringName) -> WeaponTypeDefinition:
	return weapon_types.get(String(id), null)


func get_projectile(id: String) -> ProjectileDefinition:
	return projectiles.get(id, null)


func get_surface(id: String) -> SurfaceData:
	return _surfaces.get(id, null)


## Composite of an `effect` result without an id: of a blast in the same trigger, else of the surface that was hit
## (system-effects.md §6 Weapon explosion).
func default_effect(projectile: ProjectileDefinition, trigger: ProjectileTrigger, surface: String) -> String:
	for r in trigger.results if trigger != null else []:
		if r.kind == "explode":
			var id := default_explosion(projectile.id, r.damage_type)
			if id != "":
				return id
	var s := get_surface(surface if surface != "" else "hull")
	return s.default_effect if s != null else ""


## explosion_<family>_<size>, else another size of the family, else explosion_<size>, else "".
func default_explosion(projectile_id: String, damage_type: String) -> String:
	var dt := get_damage_type(damage_type)
	var family := dt.explosion_family if dt != null else ""
	var by_mount: Dictionary = _BALANCE.explosion_size_by_mount
	var size: String = by_mount.get(_mount_of(projectile_id), "")
	var ids: Array = ["explosion_%s_%s" % [family, size]]
	for other: String in by_mount.values():
		ids.append("explosion_%s_%s" % [family, other])
	ids.append("explosion_" + size)
	for id: String in ids:
		if effect_composites.has(id):
			return id
	return ""


## Size of the weapon that has this projectile as its default, else of the smallest one that takes it, else "".
func _mount_of(projectile_id: String) -> String:
	if not _mounts.has(projectile_id):
		var order: Array = (load("res://data/hardpoint_sizes.tres") as HardpointSizeConfig).mount_diameters.keys()
		var best := order.size()
		for w: WeaponDefinition in weapons.values():
			var at := order.find(String(w.size))
			if w.default_projectile == projectile_id:
				best = at
				break
			if at >= 0 and w.accepts(projectile_id):
				best = mini(best, at)
		_mounts[projectile_id] = order[best] if best >= 0 and best < order.size() else ""
	return _mounts[projectile_id]


func get_module(id: String) -> ModuleDefinition:
	return modules.get(id, null)


func get_core(id: String) -> CoreDefinition:
	return cores.get(id, null)


func get_composite(id: String) -> EffectResource:
	return effect_composites.get(id, null)


func get_atom(id: String) -> AtomResource:
	return effect_atoms.get(id, null)


func get_all_ids(category: String) -> Array:
	match category:
		"ships": return ships.keys()
		"weapons": return weapons.keys()
		"projectiles": return projectiles.keys()
		"modules": return modules.keys()
		"effect_atoms": return effect_atoms.keys()
		"effect_composites": return effect_composites.keys()
		"station_modules": return station_modules.keys()
		"stations": return stations.keys()
		"station_roles": return station_roles.keys()
		"goods": return goods.keys()
		"factions": return _factions.keys()
		"damage_types": return _damage_types.keys()
		"surfaces": return _surfaces.keys()
		_:
			return []


## Hand-authored locations of one system.
func get_locations_for_system(system_id: StringName) -> Array[LocationDefinition]:
	var out: Array[LocationDefinition] = []
	for d: LocationDefinition in locations.values():
		if d.system_id == system_id:
			out.append(d)
	return out


func get_location_kind(id: StringName) -> LocationKind:
	return location_kinds.get(String(id), null)


func get_station_module(id: StringName) -> StationModuleDefinition:
	return station_modules.get(String(id), null)


func get_station(id: StringName) -> StationDefinition:
	return stations.get(String(id), null)


func get_station_role(id: StringName) -> StationRoleDefinition:
	return station_roles.get(String(id), null)


func get_good(id: StringName) -> GoodDefinition:
	return goods.get(String(id), null)


func get_economy_config() -> EconomyConfig:
	if _economy_config == null:
		_economy_config = load("res://data/economy_config.tres")
	return _economy_config


func get_mining_config() -> MiningConfig:
	if _mining_config == null:
		_mining_config = load("res://data/mining_config.tres")
	return _mining_config


func get_station_config() -> StationConfig:
	if _station_config == null:
		_station_config = load("res://data/station_config.tres")
	return _station_config


func get_carrier_config() -> CarrierConfig:
	if _carrier_config == null:
		_carrier_config = load("res://data/carrier_config.tres")
	return _carrier_config


func get_faction(id: String) -> FactionData:
	return _factions.get(id, null)


func get_ai_profile(id: String) -> AIProfile:
	return _ai_profiles.get(id, null)


func get_damage_type(id: String) -> DamageTypeData:
	return _damage_types.get(id, null)


func get_asset_path(content_data: Resource, asset_key: String) -> String:
	var base_path: String = ""
	if content_data.has_method("get_base_path"):
		base_path = content_data.get("_base_path")
	elif content_data is ShipDefinition:
		base_path = content_data._base_path
	elif content_data is ModuleDefinition:
		base_path = content_data._base_path

	var assets: Dictionary = {}
	if content_data is ShipDefinition:
		assets = content_data.assets
	elif content_data is ModuleDefinition:
		assets = content_data.assets

	var filename: String = assets.get(asset_key, "")
	if filename.is_empty() or base_path.is_empty():
		return ""
	return "%s/%s" % [base_path, filename]


func get_variant(class_id: String, variant_id: String) -> Dictionary:
	var class_data := get_ship(class_id)
	if class_data == null:
		return {}
	return class_data.get_variant(variant_id)


func get_class_for_variant(variant_id: String) -> String:
	for class_id in ships:
		var ship_def: ShipDefinition = ships[class_id]
		if ship_def.variants.has(variant_id):
			return class_id
	return ""
