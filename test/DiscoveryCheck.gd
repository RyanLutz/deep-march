extends Node

## Discovery (system-sites.md §6, S4). Headless, prints [DiscoveryCheck] lines and quits.
## A test location with three sites: a hub owned by the player's faction (allied), a hub owned
## by another faction, a natural site with no owner. Checks: allied visible, others hidden; the
## client gets only the visible keys; a replica builds only visible stations (hidden station keeps
## its index); approach within discover_radius_m discovers once (bus signal, client set); the
## discovered set is per player (two records).
## Godot --headless --path . res://test/DiscoveryCheck.tscn

var _fail: int = 0


func _ready() -> void:
	Session.discovery.set_process(false)   # the test runs the checks itself
	var rec1 := Session.local_record()
	var cfg := LocationDirectory.config()
	var def := (LocationDirectory.get_definition(&"sol_start/planet_2") as LocationDefinition).duplicate()
	def.id = &"zz_discovery/test"
	def.spawn_tables.clear()
	var other := "axum" if rec1.faction != "axum" else "sol"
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

	_log("RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	_log("%s: %s" % ["ok  " if ok else "FAIL", what])


func _log(msg: String) -> void:
	print("[DiscoveryCheck] %s" % msg)
