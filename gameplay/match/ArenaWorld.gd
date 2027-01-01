class_name ArenaWorld
extends LocationManager

## The world of the arena scene (system-arena.md §8, §14): one arena instance with a MatchService. A rematch
## frees the instance and builds a new one. It keeps the client view of LocationManager; it has no warp, raid
## or start location. A join by a second player is not built (A4).

const CONFIG := "res://data/arena_config.tres"
const ARENA := "res://content/arenas/%s/arena.tres"
const MODE := "res://content/game_modes/%s/mode.tres"

## Set before the node enters the tree to override the preset (tests); null = data file and command line.
var config: ArenaConfig = null
var match_service: MatchService = null


func _ready() -> void:
	_perf = PerformanceMonitor
	_world_cfg = ResourceLoader.load("res://data/world_config.tres")
	_cfg = LocationDirectory.config()
	_warp_cfg = _world_cfg.warp
	_factory = ShipFactory.new()
	_factory.name = "ShipFactory"
	add_child(_factory)
	if config == null:
		config = (load(CONFIG) as ArenaConfig).duplicate()
		config.apply_args(OS.get_cmdline_user_args())
	config.allowed_sizes = config.allowed_sizes.duplicate()
	config.allowed_factions = config.allowed_factions.duplicate()
	# This process only: the arena locations and team factions do not exist in the main game.
	for dir: String in ResourceLoader.list_directory("res://content/arenas"):
		var a := load(ARENA % dir.trim_suffix("/")) as ArenaDefinition
		ContentRegistry.locations[String(a.location.id)] = a.location
	for f: FactionData in config.team_factions + [config.free_faction]:
		ContentRegistry.register_faction(f)
	if Session.is_client():   # the server sends client_enter and the spawns; a client needs the content only
		for i in config.max_per_team * 2:
			var free := config.free_faction.duplicate() as FactionData
			free.id = "%s_%d" % [config.free_faction.id, i]
			ContentRegistry.register_faction(free)
		return
	GameEventBus.peer_joined.connect(func(peer: int) -> void:
		if match_service != null and match_service.is_inside_tree():
			match_service.join(peer))
	GameEventBus.peer_left.connect(func(peer: int) -> void:
		if match_service != null and match_service.is_inside_tree():
			match_service.leave(peer))
	_start_match.call_deferred()


## Builds a fresh arena instance and its match (start and rematch).
func _start_match() -> void:
	for kind: Array in [[ARENA, "arena"], [MODE, "mode"]]:
		if not ResourceLoader.exists(kind[0] % config.get(kind[1])):
			push_error("[Arena] unknown %s '%s'" % [kind[1], config.get(kind[1])])
			return
	var arena := load(ARENA % config.arena) as ArenaDefinition
	var old := _shown
	var def := LocationDirectory.get_definition(arena.location.id)
	var inst := LocationInstance.create(self, def, _cfg)
	_instances = {def.id: inst}
	inst.bus.match_restart_requested.connect(func(next: ArenaConfig) -> void:
		config = next
		_start_match.call_deferred(), CONNECT_ONE_SHOT)
	inst.set_state(LocationInstance.State.ACTIVE)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	LocationSpawner.run(inst, LocationSpawner.tables_of(def), rng, _factory, _cfg.max_physics_entities,
			_cfg.max_active_ships)
	match_service = MatchService.new()
	match_service.name = "MatchService"
	match_service.cfg = config
	match_service.arena = arena
	match_service.mode = load(MODE % config.mode)
	match_service.factory = _factory
	inst.add_child.call_deferred(match_service)   # after the deferred bus and services
	var rec := Session.local_record()
	if old != null or (rec != null and not config.auto_spawn):   # no ship yet to show the world
		_show(inst)
	for peer: int in Session.records:   # after the instance has its children
		if Session.is_peer_connected(peer) and (old != null or peer != Session.local_peer or not config.auto_spawn):
			Session.place.call_deferred(peer, inst.bus)
	if old != null:
		old.viewport.queue_free()   # after _show: the root must not point at a freed world
	print("[Arena] %s, %s" % [arena.display_name, match_service.mode.display_name])


## The match alone sleeps and wakes its instance (game end, system-arena.md §14.3).
func _update_occupancy() -> void:
	pass
