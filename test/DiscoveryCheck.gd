extends Node

## Discovery (system-sites.md §6, S4). Headless, prints [DiscoveryCheck] lines and quits.
## A test location with three sites: a hub owned by the player's faction (allied), a hub owned
## by another faction, a natural site with no owner. Checks: allied visible, others hidden; the
## client gets only the visible keys; a replica builds only visible stations (hidden station keeps
## its index); approach within discover_radius_m discovers once (bus signal, client set); the
## discovered set is per player (two records).
## Build 10 (system-discovery.md): local map tiers by range (contact, known, hidden types), approach
## skips hidden sites, scan reveals sites and hidden flotsam in range only, pips in range only, scan
## refusals, group share (same group and location only, no precious data, nothing from before joining),
## manual share rules and malformed requests.
## Godot --headless --path . res://test/DiscoveryCheck.tscn

var _fail: int = 0


func _ready() -> void:
	Session.discovery.set_process(false)   # the test runs the checks itself
	var rec1 := Session.local_record()
	var cfg := LocationDirectory.config()
	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = &"zz_discovery/test"
	def.spawn_tables.clear()
	var other := "sol" if rec1.faction != "sol" else "independent"
	def.sites.assign([
		{"site_id": &"hub_station", "position": Vector3.ZERO, "heading_deg": 0.0, "owner": StringName(rec1.faction)},
		{"site_id": &"hub_station", "position": Vector3(20000, 0, 0), "heading_deg": 0.0, "owner": StringName(other)},
		{"site_id": &"debris_field", "position": Vector3(-20000, 0, 0), "heading_deg": 0.0, "owner": &""},
	])
	var k := [SiteGenerator.site_key(def.id, 0), SiteGenerator.site_key(def.id, 1), SiteGenerator.site_key(def.id, 2)]
	var radius := SiteGenerator.config().discover_radius_m

	var inst := LocationInstance.create(self, def, cfg)   # bus ready: Session places the local record here
	await get_tree().process_frame
	_expect(rec1.bus == inst.bus, "local record placed in the test instance")
	_expect(PlayerState.visited_locations.has(String(def.id)), "client visited set holds the entered location")
	_expect(rec1.visited_locations.has(String(def.id)), "server PlayerRecord.visited_locations holds it")

	var vis: Array = DiscoveryService.visible_keys(rec1, def)
	_expect(k[0] in vis, "allied (same faction) hub is visible")
	_expect(not k[1] in vis, "non-allied hub is hidden")
	_expect(not k[2] in vis, "natural site with no owner is hidden")
	_expect(PlayerState.visible_sites.keys() == [k[0]], "client received only the visible site keys: %s" % [PlayerState.visible_sites.keys()])

	# Replica build (remote client path): only visible stations; the hidden one keeps its index.
	var tables := LocationSpawner.tables_of(def, PlayerState.knows_site).filter(func(e: Dictionary) -> bool:
		return e.get("type") == "station")   # as LocationManager.client_enter (site_objects are server-only)
	_expect(tables.size() == 2 and not tables[0].get("hidden", false) and tables[1].get("hidden", false),
		"replica tables mark the hidden station site")
	var rep := LocationInstance.create(self, def, cfg, true)
	LocationSpawner.run(rep, tables, RandomNumberGenerator.new(), null, 0, 0)
	var keys := rep.registry.query(&"station").map(func(s: Node) -> String: return (s as Station).site_key)
	_expect(keys == [k[0]], "replica builds only the visible station: %s" % [keys])
	tables[1].erase("hidden")
	LocationSpawner.run(rep, [tables[1]], RandomNumberGenerator.new(), null, 0, 0)
	var late := rep.registry.query(&"station").filter(func(s: Node) -> bool: return (s as Station).site_key == k[1])
	_expect(late.size() == 1 and (late[0] as Station).station_key == StationGenerator.site_key(def.id, 1),
		"a station built later keeps its station key")
	rep.viewport.free()

	# Approach discovery, player 1.
	var factory := ShipFactory.new()
	add_child(factory)
	var s1 := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3(-20000.0 + radius + 1000.0, 0, 0),
		rec1.faction, false, {}, "default", inst) as Ship
	var rec2 := PlayerRecord.new()
	rec2.setup(2, {"player_faction": other})
	add_child(rec2)
	var s2 := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3(0, 0, 40000), other, false, {}, "default", inst) as Ship
	await get_tree().physics_frame
	await get_tree().physics_frame
	rec1.set_controlled(s1)
	rec2.set_controlled(s2)
	rec2.bus = inst.bus
	var heard: Array = []
	inst.bus.site_discovered.connect(func(peer: int, _loc: StringName, key: String, _xp: int) -> void: heard.append([peer, key]))

	_expect(Session.discovery.check(rec1).is_empty(), "outside discover_radius_m: nothing discovered")
	s1.freeze = true
	s1.global_position = Vector3(-20000.0 + radius - 1000.0, 0, 0)   # test placement
	var got: Array = Session.discovery.check(rec1)
	_expect(got == [k[2]], "inside the radius: the natural site is discovered: %s" % [got])
	_expect(Session.discovery.check(rec1).is_empty(), "discovered once (second check finds nothing)")
	_expect(heard == [[rec1.peer_id, k[2]]], "site_discovered emitted once on the instance bus: %s" % [heard])
	_expect(PlayerState.knows_site(k[2]), "client visible set gets the discovered site")
	_expect(k[2] in DiscoveryService.visible_keys(rec1, def), "discovered site is now visible to player 1")

	# Per player: player 2 (other faction) sees the other hub, not player 1's discovery.
	var vis2: Array = DiscoveryService.visible_keys(rec2, def)
	_expect(vis2 == [k[1]], "player 2 sees only its own faction's hub: %s" % [vis2])
	s2.freeze = true
	s2.global_position = Vector3(radius - 1000.0, 0, 0)
	var got2: Array = Session.discovery.check(rec2)
	_expect(got2 == [k[0]], "player 2 discovers the hub near it: %s" % [got2])
	_expect(not rec1.discovered_sites.has(k[0]) and not rec2.discovered_sites.has(k[2]),
		"discovered sets are per player")

	await _build10(cfg, factory, rec1, rec2, s2)

	_log("RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _build10(cfg: LocationsConfig, factory: ShipFactory, rec1: PlayerRecord, rec2: PlayerRecord, s2: Ship) -> void:
	var sc := SiteGenerator.config()
	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = &"zz_discovery/scan"
	def.spawn_tables.clear()
	var code := "AB-CD-EF"
	def.sites.assign([
		{"site_id": &"debris_field", "position": Vector3(3000, 0, 0), "heading_deg": 0.0, "owner": &""},          # 0 approach
		{"site_id": &"minefield", "position": Vector3(2000, 0, 2000), "heading_deg": 0.0, "owner": &""},          # 1 hidden type, in approach range
		{"site_id": &"debris_field", "position": Vector3(sc.scan_range_m - 2000.0, 0, 0), "heading_deg": 0.0, "owner": &""},   # 2 scan only
		{"site_id": &"debris_field", "position": Vector3(sc.scan_range_m + 5000.0, 0, 0), "heading_deg": 0.0, "owner": &""},   # 3 out of scan range
		{"site_id": &"debris_field", "position": Vector3(0, 0, sc.scan_range_m - 3000.0), "heading_deg": 0.0, "owner": &"",
			"params": {"gate_code": code, "mystery": {"kind": "vault", "tech": "zz_tech"}}},                     # 4 precious data
	])
	var k := func(i: int) -> String: return SiteGenerator.site_key(def.id, i)
	var inst := LocationInstance.create(self, def, cfg)
	await get_tree().process_frame
	var me := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3.ZERO, rec1.faction, false, {}, "default", inst) as Ship
	var s3 := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3(0, 0, -3000), rec1.faction, false, {}, "default", inst) as Ship
	var s4 := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3(0, 0, 3000), rec1.faction, false, {}, "default", inst) as Ship
	await get_tree().physics_frame
	await get_tree().physics_frame
	for s: Ship in [me, s3, s4]:
		s.freeze = true
	rec1.set_controlled(me)
	rec1.bus = inst.bus   # Session places the local record only in the first instance
	Session.discovery.on_peer_moved(rec1)
	PlayerState.set_active_ship(me)

	# Bodies (test placement). Spawned directly: the test instance has no LocationManager activation.
	var wc: WorldConfig = ResourceLoader.load("res://data/world_config.tres")
	var cr := sc.contact_range_m
	var b_contact := LocationSpawner.spawn_asteroid(inst, Vector3(cr - 5000.0, 0, 0), "small", wc, 0, {"site_key": k.call(3), "name": "Debris"})
	var b_far := LocationSpawner.spawn_asteroid(inst, Vector3(cr + 5000.0, 0, 1000), "small", wc, 0, {"site_key": k.call(3), "name": "Debris"})
	var b_known_far := LocationSpawner.spawn_asteroid(inst, Vector3(cr + 5000.0, 0, -1000), "small", wc, 0, {"site_key": k.call(0), "name": "Debris"})
	var b_mine := LocationSpawner.spawn_asteroid(inst, Vector3(2000, 0, 2000), "small", wc, 0, {"site_key": k.call(1), "name": "Minefield", "hidden_until_scanned": true})
	var b_cache := LocationSpawner.spawn_asteroid(inst, Vector3(cr - 8000.0, 0, 0), "small", wc, 0, {"flotsam_id": "container", "hidden_until_scanned": true})
	var b_cache_far := LocationSpawner.spawn_asteroid(inst, Vector3(sc.scan_range_m + 3000.0, 0, 2000), "small", wc, 0, {"flotsam_id": "container", "hidden_until_scanned": true})
	var rock_near := LocationSpawner.spawn_asteroid(inst, Vector3(0, 0, cr - 5000.0), "small", wc)
	var rock_far := LocationSpawner.spawn_asteroid(inst, Vector3(0, 0, -cr - 5000.0), "small", wc)
	var map := LocalMapView.new()
	add_child(map)
	map.size = Vector2(800, 600)
	map.open(100000.0, def)
	var H := LocalMapView.TIER_HIDDEN
	var C := LocalMapView.TIER_CONTACT
	var K := LocalMapView.TIER_KNOWN
	var tiers := func() -> Array:
		return [b_contact, b_far, b_known_far, b_mine, b_cache, rock_near, rock_far].map(map.tier_of)
	_expect(tiers.call() == [C, H, H, H, H, C, H],
		"tiers before discovery: contact within contact_range_m, hidden beyond, hidden types hidden: %s" % [tiers.call()])
	_expect(map.name_of(b_contact) == "Contact   [unknown]", "a contact has no name: %s" % map.name_of(b_contact))

	# Approach: the near site, never the hidden minefield.
	var got: Array = Session.discovery.check(rec1)
	_expect(got == [k.call(0)], "approach discovers the near site, not the hidden minefield: %s" % [got])
	_expect(map.tier_of(b_known_far) == K and map.name_of(b_known_far).begins_with("Debris"),
		"a known site's body shows at any distance with its name: %s" % map.name_of(b_known_far))

	# Group: rec4 same group, same location; rec2 same group, other location; rec3 no group, same location.
	var rec3 := PlayerRecord.new()
	rec3.setup(3, {"player_faction": rec1.faction})
	add_child(rec3)
	var rec4 := PlayerRecord.new()
	rec4.setup(4, {"player_faction": rec1.faction})
	add_child(rec4)
	rec3.bus = inst.bus
	rec4.bus = inst.bus
	rec4.set_controlled(s4)
	_expect(Session.discovery.start_scan(rec3) == "no_ship", "scan refused without a controlled ship")
	rec3.set_controlled(s3)
	rec1.group_id = 7
	rec4.group_id = 7
	rec2.group_id = 7
	Session.records[2] = rec2
	Session.records[4] = rec4
	Session.records[3] = rec3
	_expect(not rec4.discovered_sites.has(k.call(0)), "joining a group gives no earlier discovery")
	_expect(Session.discovery.start_scan(rec1) == "" and Session.discovery.start_scan(rec1) == "busy", "one scan at a time (busy)")
	rec1.scanning = false   # the test runs the scan itself; the timer then finds nothing to finish

	var r: Dictionary = Session.discovery.scan(rec1)
	var sites: Array = r.sites
	sites.sort()
	_expect(sites == [k.call(1), k.call(2), k.call(4)], "scan discovers sites in scan_range_m (hidden type too): %s" % [sites])
	_expect(not rec1.discovered_sites.has(k.call(3)), "a site past scan_range_m stays hidden")
	_expect(r.objects == [EntityRegistry.id_of(b_cache)], "scan finds hidden flotsam in range only: %s" % [r.objects])
	_expect(map.tier_of(b_mine) == K and map.tier_of(b_cache) == K and map.tier_of(b_cache_far) == H,
		"after the scan the mines and the near cache show, the far cache does not")
	var expect_pips: Array = []
	for d: LocationDefinition in LocationDirectory.get_system(def.system_id):
		if d.system_position.distance_to(def.system_position) <= sc.long_scan_range and not rec1.visited_locations.has(String(d.id)):
			expect_pips.append(String(d.id))
	var far_loc := LocationDirectory.get_system(def.system_id).filter(func(d: LocationDefinition) -> bool:
		return d.system_position.distance_to(def.system_position) > sc.long_scan_range)
	var pips: Array = rec1.location_pips.keys()
	pips.sort()
	expect_pips.sort()
	_expect(not pips.is_empty() and pips == expect_pips and not far_loc.is_empty() and not rec1.location_pips.has(String(far_loc[0].id)),
		"long scan: pips only within long_scan_range (%d in, %d out)" % [pips.size(), far_loc.size()])
	var cpips: Array = PlayerState.location_pips.keys()
	cpips.sort()
	_expect(cpips == pips, "client received the pips")
	var pip_def := LocationDirectory.get_definition(StringName(pips[0]))
	_expect(PlayerState.is_pip(pip_def) or PlayerState.knows_location(pip_def), "a pip shows on the system map (is_pip)")
	_expect(rec1.known_gate_codes.has(code) and rec1.known_technologies.has("zz_tech"), "the scanner learns the code and the technology")
	_expect(rec4.discovered_sites.has(k.call(1)) and rec4.discovered_sites.has(k.call(4)) and rec4.location_pips.keys().size() == pips.size()
		and rec4.scanned_objects.has(EntityRegistry.id_of(b_cache)), "group member in the same location gets the sites, pips and objects")
	_expect(not rec4.known_gate_codes.has(code) and rec4.known_technologies.is_empty() and rec4.known_lore.is_empty() and rec4.known_leads.is_empty(),
		"group share gives no precious data (code, technology, lore, lead)")
	_expect(not rec2.discovered_sites.has(k.call(1)) and rec2.location_pips.is_empty(), "group member in another location gets nothing")
	_expect(not rec3.discovered_sites.has(k.call(1)) and rec3.location_pips.is_empty(), "a player outside the group gets nothing")

	# Manual share.
	_expect(DiscoveryService.share_discovery(rec1, rec3, k.call(3)) == "unknown", "share: the sender must know the site")
	_expect(DiscoveryService.share_discovery(rec1, rec3, "zz_nowhere") == "unknown", "share: the sender must know the location")
	_expect(DiscoveryService.share_discovery(rec1, null, k.call(0)) == "no_target" and DiscoveryService.share_discovery(rec1, rec1, k.call(0)) == "no_target",
		"share: needs another player")
	_expect(DiscoveryService.share_discovery(rec1, rec2, k.call(0)) == "not_here" and not rec2.discovered_sites.has(k.call(0)),
		"share: the target must be in the same location")
	_expect(DiscoveryService.share_discovery(rec1, rec3, k.call(4)) == "" and rec3.discovered_sites.has(k.call(4))
		and not rec3.known_gate_codes.has(code) and rec3.known_technologies.is_empty(), "share: the target gets the site but no precious data")
	_expect(DiscoveryService.share_discovery(rec1, rec3, pips[0]) == "" and rec3.location_pips.has(pips[0]), "share: a location is given as a pip")
	_expect(not RequestRouter.share_args_ok([5, 2]) and not RequestRouter.share_args_ok(["x"]) and not RequestRouter.share_args_ok(["x", "2"])
		and not RequestRouter.share_args_ok(["", 2]) and RequestRouter.share_args_ok([k.call(0), 3]), "malformed share requests are refused")
	var before := rec3.discovered_sites.size()
	Session.router.server_route(rec1.peer_id, &"request_share_discovery", [123, "bad"])
	Session.router.server_route(rec1.peer_id, &"request_share_discovery", [k.call(3), 3])
	_expect(rec3.discovered_sites.size() == before, "router: malformed and unknown share requests change nothing")
	Session.router.server_route(rec1.peer_id, &"request_share_discovery", [k.call(2), 3])
	_expect(rec3.discovered_sites.has(k.call(2)), "router: a valid share request works")
	Session.records.erase(2)
	Session.records.erase(4)
	Session.records.erase(3)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	_log("%s: %s" % ["ok  " if ok else "FAIL", what])


func _log(msg: String) -> void:
	print("[DiscoveryCheck] %s" % msg)
