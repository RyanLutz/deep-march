class_name MatchService
extends Node

## Server: one match in an arena instance (system-arena.md §8, §14): roster, spawns, kill credit, respawns,
## timer and score. A child of the instance root; a rematch is a new instance with a new MatchService.
## It moves no ship: a spawn is initial placement, the end puts the instance to sleep.

var cfg: ArenaConfig
var arena: ArenaDefinition
var mode: GameModeDefinition
var factory: ShipFactory

var state: StringName = &"waiting"   # "setup", "active", "score"
var time_left := 0.0
var winner := ""                     # "" = draw
## Per pilot: {name, team (-1 = none), faction, peer (0 = bot), ship_class, variant, pilot (record),
## ship_id (0 = dead), respawn_left, kills, deaths, hit_by (roster index, -1), killer}.
var pilots: Array[Dictionary] = []

var _by_ship: Dictionary = {}        # every net_id of the match -> roster index
var _safe: Dictionary = {}           # net_id -> faction; DamageResolver blocks same-team hits (friendly fire off)
var _inst: LocationInstance
var _bus: LocationEventBus
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_inst = get_parent() as LocationInstance
	_bus = LocationEventBus.of(self)
	if not cfg.friendly_fire:
		_inst.set_meta(&"no_friendly_fire", _safe)
	_bus.ship_damaged.connect(_on_ship_damaged)
	_bus.ship_destroyed.connect(_on_ship_destroyed)
	_bus.ship_captured.connect(_on_ship_captured)
	_bus.ship_spawned.connect(_on_ship_spawned)
	_bus.match_request.connect(_on_match_request)
	_rng.randomize()
	if not cfg.autostart:
		state = &"setup"
		_emit_state.call_deferred()
		return
	_build_roster()
	time_left = cfg.duration_s
	state = &"active"
	for i in pilots.size():
		_spawn(i)


# ─── Roster ──────────────────────────────────────────────────────────────────

func _build_roster() -> void:
	var total := mode.teams * cfg.players_per_team if mode.teams > 0 else cfg.players_total
	var rec := Session.local_record()   # null on a dedicated server: bots only
	var names := Array(Pilots.CFG.names)
	names.shuffle()
	var hulls := bot_hulls(cfg)
	for i in total:
		var human := i == 0 and rec != null
		var team := -1
		if mode.teams > 0:   # the first team takes the human
			team = cfg.human_team if i < cfg.players_per_team else 1 - cfg.human_team
		var p := {"team": team, "faction": _faction_of(team, i), "peer": 0, "ship_id": 0, "respawn_left": 0.0,
			"kills": 0, "deaths": 0, "hit_by": -1, "killer": "", "pilot": {}}
		if human:
			var ship_class := cfg.human_ship
			var variant := cfg.human_variant
			if not hulls.any(func(d: ShipDefinition) -> bool: return d.ship_class == ship_class):
				ship_class = hulls[0].ship_class
				variant = "kit" if hulls[0].variants.is_empty() else String(hulls[0].variants.keys()[0])
			p.merge({"name": rec.display_name, "peer": rec.peer_id, "ship_class": ship_class, "variant": variant}, true)
			rec.faction = p["faction"]   # groups mark their hostiles from the players' factions
		else:
			var def: ShipDefinition = hulls[_rng.randi_range(0, hulls.size() - 1)]
			var keys := def.variants.keys()
			p.merge({"name": cfg.bot_name % String(names[i % names.size()]).get_slice(" ", 0), "ship_class": def.ship_class,
				"variant": "kit" if keys.is_empty() else String(keys[_rng.randi_range(0, keys.size() - 1)])}, true)
		pilots.append(p)


## Armed hulls of the allowed sizes and factions.
static func bot_hulls(config: ArenaConfig) -> Array:
	var ids := ContentRegistry.ships.keys()
	ids.sort()
	return ids.map(func(id: String) -> ShipDefinition: return ContentRegistry.ships[id]).filter(
		func(d: ShipDefinition) -> bool:
			return d.size_class in config.allowed_sizes and not d.default_loadout.get("weapons", {}).is_empty() \
					and (config.allowed_factions.is_empty() or StringName(d.faction) in config.allowed_factions))


func _faction_of(team: int, index: int) -> String:
	if team >= 0:
		return cfg.team_factions[team].id
	var f := cfg.free_faction.duplicate() as FactionData   # one side per pilot, hostile to all
	f.id = "%s_%d" % [cfg.free_faction.id, index]
	ContentRegistry.register_faction(f)
	return f.id


# ─── Spawn ───────────────────────────────────────────────────────────────────

func _spawn(i: int) -> void:
	var p := pilots[i]
	var bot: bool = p["peer"] == 0
	var pos := _spawn_point(p)
	var ship := factory.spawn_ship(p["ship_class"], p["variant"], pos, p["faction"], not bot, {},
			cfg.bot_ai_profile, _inst, 0, false, atan2(pos.x, pos.z)) as Ship   # nose to the arena centre
	if ship == null:
		return
	p["ship_id"] = ship.net_id
	p["hit_by"] = -1
	_by_ship[ship.net_id] = i
	_safe[ship.net_id] = p["faction"]
	if not bot:
		ship.owner_peer = p["peer"]
		return
	if (p["pilot"] as Dictionary).is_empty():   # name and skill stay for the match
		p["pilot"] = ship.pilot.duplicate()
		p["pilot"].merge({"name": p["name"], "skill": String(cfg.bot_skill)}, true)
	ship.pilot = (p["pilot"] as Dictionary).duplicate()
	var human: Dictionary = pilots[0]
	if human["peer"] != 0 and p["team"] >= 0 and p["team"] == human["team"]:
		ship.add_to_group("team_ally")   # pips and radar; a remote client gets this with A4
	Commander.create(_inst, p["faction"], ContentRegistry.get_doctrine(cfg.bot_doctrine), [ship], cfg.bot_skill)


## system-arena.md §14.2: of the free candidates the one farthest from an enemy, else farthest from any ship.
func _spawn_point(p: Dictionary) -> Vector3:
	var points := arena.free_spawns if p["team"] < 0 else (arena.team_a_spawns if p["team"] == 0 else arena.team_b_spawns)
	var ships := EntityRegistry.of(self).query(&"ship")
	var best := Vector3.ZERO
	var best_score := -INF
	for point in points:
		for t in cfg.spawn_tries:
			var at := point + Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf() * cfg.spawn_jitter_m
			var near_any := 1.0e9
			var near_foe := 1.0e9
			for s: Ship in ships:
				if s.is_queued_for_deletion():
					continue
				var d := at.distance_to(s.position)
				near_any = minf(near_any, d)
				if FactionData.hostile(p["faction"], s.faction):
					near_foe = minf(near_foe, d)
			var score := near_foe if near_any >= cfg.spawn_clearance_m else near_any - 1.0e9
			if score > best_score or (score == best_score and _rng.randf() < 0.5):
				best_score = score
				best = at
	return best


# ─── Death and credit ────────────────────────────────────────────────────────

func _on_ship_damaged(victim: Node, _attacker: Node, _amount: float) -> void:
	# The attacker node is null when the shooter is dead; the id stays on the victim (DamageResolver).
	var v: int = _by_ship.get(EntityRegistry.id_of(victim), -1)
	var a: int = _by_ship.get(int(victim.get_meta(&"last_attacker_id", 0)), -1)
	if v >= 0 and a >= 0 and FactionData.hostile(pilots[a]["faction"], pilots[v]["faction"]):
		pilots[v]["hit_by"] = a


func _on_ship_destroyed(ship: Node, _pos: Vector3, _faction: String, _damage_type: String) -> void:
	var id := EntityRegistry.id_of(ship)
	var i: int = _by_ship.get(id, -1)
	if i >= 0 and pilots[i]["ship_id"] == id:
		_die(i)


## A captured ship counts as destroyed (system-arena.md §14.1): the captor gets the kill, the ship goes.
func _on_ship_captured(ship: Node, by: Node, _faction: String, _peer: int) -> void:
	var i: int = _by_ship.get(EntityRegistry.id_of(ship), -1)
	if state != &"active" or i < 0:
		return
	pilots[i]["hit_by"] = _by_ship.get(EntityRegistry.id_of(by), -1)
	ship.queue_free()
	_bus.ship_destroyed.emit(ship, (ship as Node3D).position, pilots[i]["faction"], "")


func _die(i: int) -> void:
	if state != &"active":
		return
	var p := pilots[i]
	p["ship_id"] = 0
	p["deaths"] += 1
	p["respawn_left"] = cfg.respawn_s
	p["killer"] = ""
	var k: int = p["hit_by"]
	p["hit_by"] = -1
	if k >= 0:
		pilots[k]["kills"] += 1
		p["killer"] = pilots[k]["name"]
	if p["peer"] != 0:
		_bus.match_respawn_started.emit(p["peer"], cfg.respawn_s, p["killer"])
	_emit_score()


# ─── Timer and end ───────────────────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	if state != &"active":
		return
	PerformanceMonitor.begin("Match.update")
	time_left = maxf(time_left - delta, 0.0)
	var reg := EntityRegistry.of(self)
	for i in pilots.size():
		var p := pilots[i]
		if time_left <= 0.0:
			break
		if p["ship_id"] != 0:
			if reg.get_entity(p["ship_id"]) == null:   # gone with no death event
				_die(i)
			continue
		p["respawn_left"] = maxf(p["respawn_left"] - delta, 0.0)
		if p["peer"] == 0 and p["respawn_left"] <= 0.0:
			_spawn(i)
	if time_left <= 0.0:
		_end()
	PerformanceMonitor.end("Match.update")


func _end() -> void:
	state = &"score"
	var scores: Dictionary = {}   # team name or pilot name -> kills
	for p in pilots:
		var side: String = p["name"] if p["team"] < 0 else cfg.team_factions[p["team"]].name
		scores[side] = int(scores.get(side, 0)) + int(p["kills"])
	var top: int = scores.values().max()
	var first := scores.keys().filter(func(k: String) -> bool: return scores[k] == top)
	winner = first[0] if first.size() == 1 else ""
	_emit_state()
	_emit_score()
	_inst.set_state.call_deferred(LocationInstance.State.SLEEPING)   # ships and shots stand still
	print("[Match] End: %s" % ("draw" if winner == "" else "%s wins" % winner))


# ─── Requests and events ─────────────────────────────────────────────────────

func _on_match_request(peer_id: int, what: StringName, args: Array) -> void:
	if what == &"request_match_spawn":
		for i in pilots.size():
			var p := pilots[i]
			if p["peer"] == peer_id and state == &"active" and p["ship_id"] == 0 and p["respawn_left"] <= 0.0:
				_spawn(i)
		return
	if peer_id != admin():
		return
	match what:
		&"request_match_rematch" when state == &"score":
			_restart(cfg.to_setup(), true)
		&"request_match_setup" when state == &"score":
			_restart(cfg.to_setup(), false)
		&"request_match_start" when state == &"setup":
			_restart(args[0], true)
		&"request_match_preset_save" when state == &"setup":
			_edit_preset(String(args[0]), args[1])
		&"request_match_preset_delete" when state == &"setup":
			_edit_preset(String(args[0]), null)


func _restart(setup: Dictionary, start: bool) -> void:
	var next := cfg.duplicate() as ArenaConfig
	next.allowed_sizes = cfg.allowed_sizes.duplicate()
	next.allowed_factions = cfg.allowed_factions.duplicate()
	next.apply_setup(setup)
	next.autostart = start
	var why := refusal(next) if start else ""
	if why == "":
		_bus.match_restart_requested.emit(next)
	else:
		_emit_state(why)


## Why a match cannot start with this setup; "" = it can.
static func refusal(config: ArenaConfig) -> String:
	if not ResourceLoader.exists(ArenaWorld.ARENA % config.arena):
		return "unknown arena"
	if not ResourceLoader.exists(ArenaWorld.MODE % config.mode):
		return "unknown game mode"
	if ContentRegistry.get_pilot_skill(String(config.bot_skill)) == null:
		return "unknown bot skill"
	if bot_hulls(config).is_empty():
		return "no armed ship of the allowed sizes and factions"
	return ""


# ─── Presets ─────────────────────────────────────────────────────────────────

func presets() -> Dictionary:
	var file := ConfigFile.new()
	file.load(cfg.preset_file)   # no file yet: no presets
	var out := {}
	for preset in file.get_sections():
		out[preset] = file.get_value(preset, "setup", {})
	return out


## `setup` null = delete.
func _edit_preset(preset: String, setup: Variant) -> void:
	preset = preset.strip_edges()
	if preset == "":
		return
	var file := ConfigFile.new()
	file.load(cfg.preset_file)
	if setup is Dictionary:
		var clean := cfg.duplicate() as ArenaConfig
		clean.allowed_sizes = cfg.allowed_sizes.duplicate()
		clean.allowed_factions = cfg.allowed_factions.duplicate()
		clean.apply_setup(setup)
		file.set_value(preset, "setup", clean.to_setup())
	elif file.has_section(preset):
		file.erase_section(preset)
	file.save(cfg.preset_file)
	_emit_state()


## The host, or on a dedicated server the first player that joined.
func admin() -> int:
	return Session.local_peer if Session.local_record() != null else int(Session.records.keys().front())


## A player's ship is in: its client now mirrors this instance, so send it the match.
func _on_ship_spawned(ship: Node) -> void:
	if ship is Ship and (ship as Ship).is_player:
		_emit_state()
		_emit_score()


func _emit_state(error: String = "") -> void:
	var info := {"state": String(state), "time_left": time_left, "duration": cfg.duration_s,
		"mode": mode.display_name, "arena": arena.display_name, "teams": mode.teams,
		"team_names": cfg.team_factions.map(func(f: FactionData) -> String: return f.name),
		"winner": winner, "admin": admin()}
	if state == &"setup":
		info.merge({"setup": cfg.to_setup(), "presets": presets(), "error": error})
	_bus.match_state_changed.emit(info)


func _emit_score() -> void:
	_bus.match_score_changed.emit(pilots.map(func(p: Dictionary) -> Dictionary:
		return {"name": p["name"], "team": p["team"], "peer": p["peer"], "kills": p["kills"], "deaths": p["deaths"],
			"score": p["kills"]}))
