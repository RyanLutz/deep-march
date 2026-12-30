extends Node

## Mining beam, body units, scan marks (system-mining.md §4, §5). Headless, prints [MiningBeamCheck] lines
## and RESULT PASS/FAIL. The Civic shuttle fires the fitted beam at a rock of a real field; the later parts
## send beam ticks straight to the DamageResolver.
## Godot --headless --path . res://test/MiningBeamCheck.tscn

const BEAM := "mining_beam-small"
const HP := "spine_full"

var _fail: int = 0
var _mined: Array = []
var _full: int = 0
var _drops: int = 0
var _cargo_sent: Array = []
var _inst: LocationInstance
var _ship: Ship


func _ready() -> void:
	Session.discovery.set_process(false)
	var rec := Session.local_record()
	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = &"test_hub/zz_mining"
	def.spawn_tables.assign([{"type": "asteroids", "center": [0.0, 30000.0], "area_radius": 1000.0, "count": 12,
			"size_weights": {"medium": 1.0}}])
	var fld := {"field": {"radius": 400.0, "density": 1.0}}
	def.sites.assign([
		{"site_id": &"asteroid_field", "position": Vector3(5000, 0, 0), "heading_deg": 0.0, "owner": &"", "params": fld},
		{"site_id": &"ice_pocket", "position": Vector3(15000, 0, 0), "heading_deg": 0.0, "owner": &"", "params": fld},
		{"site_id": &"ice_shard_field", "position": Vector3(25000, 0, 0), "heading_deg": 0.0, "owner": &"", "params": fld},
		{"site_id": &"very_large_asteroid", "position": Vector3(35000, 0, 0), "heading_deg": 0.0, "owner": &"", "params": {}}])
	_inst = LocationInstance.create(self, def, LocationDirectory.config())
	_inst.set_state(LocationInstance.State.ACTIVE)
	var tables: Array = def.spawn_tables + LocationSpawner.site_objects_of(def) + LocationSpawner.fields_of(def)
	LocationSpawner.run(_inst, tables, RandomNumberGenerator.new(), null, 1000, 0)
	_inst.bus.ore_mined.connect(func(s: Node, b: Node, g: StringName, left: int) -> void: _mined.append([s, b, g, left]))
	_inst.bus.mining_hold_full.connect(func(_s: Node) -> void: _full += 1)
	_inst.bus.resource_dropped.connect(func(_p: Vector3, _g: StringName, _u: int, _k: String) -> void: _drops += 1)
	GameEventBus.cargo_changed.connect(func(_id: int, c: Dictionary, _u: float, _cap: float) -> void: _cargo_sent.append(c))

	# Spawn-table rocks have ore (sol_start/planet_2 uses this table type).
	var loose := _bodies("")
	_expect(loose.size() == 12 and loose.all(func(b: SiteBody) -> bool: return b.is_mineable() and ContentRegistry.goods.has(String(b.ore_good()))), "12 spawn-table rocks have ore")

	# Beam of the fitted weapon on the Civic shuttle.
	var factory := ShipFactory.new()
	add_child(factory)
	var guns := {}   # only the beam: the other roadster mounts stay empty
	for mount: String in ContentRegistry.get_ship("civic_roadster").hardpoint_types:
		guns[mount] = ""
	guns[HP] = BEAM
	_ship = factory.spawn_ship("civic_roadster", "civic_roadster_a", Vector3(5000, 0, 0), rec.faction, false,
			{"weapons": guns, "fire_groups": {HP: [1]}}, "default", _inst) as Ship
	_ship.cargo_volume = 40.0   # the roadster has a turret for the beam, but a small hold
	for c in _ship.get_children():
		if c is AIController:
			c.process_mode = Node.PROCESS_MODE_DISABLED
	await _ticks(3)
	for i in 4:
		var field := AsteroidField.of(_inst, SiteGenerator.site_key(def.id, 0))
		field._check()
	var rock: SiteBody = _nearest(_bodies(SiteGenerator.site_key(def.id, 0)).filter(func(b: SiteBody) -> bool: return b.units_left() > 5))
	_expect(rock != null and _ship.cargo_volume > 0.0, "a rock is near; hold %.0f" % _ship.cargo_volume)
	_ship.freeze = true
	_ship.global_position = rock.global_position + Vector3(0, 0, rock.nav_radius + 120.0)   # test setup, faces -Z
	await _ticks(3)
	var before := rock.units_left()
	var hull := rock.hull_hp
	_ship.input_aim_target = rock.global_position
	_ship.input_fire.fill(true)
	await _ticks(8 * Engine.physics_ticks_per_second)
	_ship.input_fire.fill(false)
	var got := int(_ship.cargo.get(String(rock.ore_good()), 0))
	_expect(got >= 3 and got <= 4 and rock.units_left() == before - got, "8 s of beam: %d units in the hold, body %d -> %d" % [got, before, rock.units_left()])
	_expect(is_equal_approx(rock.hull_hp, hull), "the beam does not damage the rock")
	var heat := (_ship.get_hardpoints()[0] as HardpointComponent).heat_current
	_expect(heat < 60.0 and _ship.power_current > _ship.power_capacity * 0.5, "the beam can run on: heat %.0f, power %.0f / %.0f" % [heat, _ship.power_current, _ship.power_capacity])
	_expect(got > 0 and _mined.size() == got and _mined[-1][3] == rock.units_left(), "ore_mined per unit with the units left")

	# Units stay with the rock when its body is freed and made again.
	var field := AsteroidField.of(_inst, SiteGenerator.site_key(def.id, 0))
	var cell := int(rock.look["field_cell"])
	var left := rock.units_left()
	rock.free()
	field._make_body(field._rocks[field._by_cell[cell]])
	rock = field._bodies[cell]
	_expect(rock.units_left() == left and left < before, "a remade body keeps %d units" % left)

	# Other weapons still give no ore.
	_mined.clear()
	_inst.bus.projectile_impact.emit(rock.global_position, "laser_pulse-small", _ship.net_id, rock, Vector3.UP, Vector3.ZERO, 1.0, 0)
	_expect(_mined.is_empty() and rock.units_left() == left, "a pulse laser takes no ore")

	# Mined out: removed, no drop, the cell is gone.
	_ship.cargo_volume = 1000.0
	_drops = 0
	rec.owned[_ship.net_id] = true
	rec.set_controlled(_ship)
	_beam(rock, left)
	_expect(not _cargo_sent.is_empty() and _cargo_sent[-1] == _ship.cargo, "the owner gets cargo_changed")
	_expect(rock.is_queued_for_deletion() and _drops == 0 and field._gone.has(cell), "a mined out rock is removed without a drop")
	for i in [1, 2, 3]:
		_ship.global_position = def.sites[i]["position"]
		var f := AsteroidField.of(_inst, SiteGenerator.site_key(def.id, i))
		if f != null:
			f._check()
		var b := _nearest(_bodies(SiteGenerator.site_key(def.id, i)))
		var n := b.units_left()
		var good := String(b.ore_good())
		b.apply_damage(1.0e9)
		_ship.set_cargo({})
		_beam(b, n)
		_expect(n > 0 and int(_ship.cargo.get(good, 0)) == n and b.is_queued_for_deletion(),
				"%s: %d units of %s, removed at 0, safe from weapons" % [def.sites[i]["site_id"], n, good])

	# Hold full: no units, one signal per second.
	var target: SiteBody = loose[0]
	_ship.set_cargo({"iron": 1})
	_ship.cargo_volume = Cargo.volume(_ship.cargo, ContentRegistry.goods)
	_ship.remove_meta(&"hold_full_next")
	_full = 0
	var units := target.units_left()
	_beam(target, 5)
	_expect(_full == 1 and target.units_left() == units and _ship.cargo == {"iron": 1}, "a full hold takes nothing: %d signal" % _full)
	# A ship target takes damage, no ore path.
	_ship.shield_hp = 0.0
	var hp := _ship.hull_hp
	_inst.bus.projectile_impact.emit(_ship.global_position, BEAM, 0, _ship, Vector3.UP, Vector3.ZERO, 1.0, 0)
	_expect(_ship.hull_hp < hp, "the beam damages a ship")

	# Client replica: units follow ore_mined; a late joiner gets them in the look.
	var rep := LocationInstance.create(self, def, LocationDirectory.config(), true)
	var copy := LocationSpawner.spawn_asteroid(rep, target.position, target.size_tier,
			ResourceLoader.load("res://data/world_config.tres"), 777, target.look.duplicate(true)) as SiteBody
	_expect(copy.ore_good() == target.ore_good() and copy.units_left() == target.units_left(), "a replica has the same ore")
	GameEventBus.ore_mined.emit(_ship, copy, copy.ore_good(), 1)
	_expect(copy.units_left() == 1, "a replica follows ore_mined")

	# Scan marks: by position, cleared on location entry.
	var map := LocalMapView.new()
	add_child(map)
	_ship.global_position = Vector3(0, 0, 30000)
	rec.set_controlled(_ship)
	rec.ore_scans.clear()
	PlayerState.ore_scans = []
	_expect(not target.is_scanned(PlayerState.ore_scans) and map.name_of(target).begins_with("Asteroid"), "not marked before a scan: %s" % map.name_of(target))
	Session.discovery.scan(rec)
	_expect(target.is_scanned(rec.ore_scans) and target.is_scanned(PlayerState.ore_scans), "a scan marks the body on server and client")
	_expect(map.name_of(target) == target.ore_text() and "Ore (" in target.ore_text(), "map name: %s" % map.name_of(target))
	Session.discovery.scan(rec)
	_expect(rec.ore_scans.size() == 1, "a second scan at the same place adds no mark")
	target.position.x += SiteGenerator.config().scan_range_m + 2000.0
	_expect(not target.is_scanned(rec.ore_scans), "a body out of scan range is not marked")
	Session.discovery.on_peer_moved(rec)
	_expect(rec.ore_scans.is_empty() and PlayerState.ore_scans.is_empty(), "marks clear on location entry")

	# Looks: crystalline rocks use the crystal mesh set.
	var cr := {"asteroid_type": "rock", "ore_type": "crystalline"}
	_expect(Mining.look_type(cr) == "crystalline" and AsteroidMeshBuilder.has_crystals(Mining.look_type(cr))
			and Mining.look_type({"asteroid_type": "rock", "ore_type": "metallic"}) == "rock", "crystalline look type")
	# Sold and fitted at stations.
	_expect(Fit.price(BEAM) == 1500, "price %d" % Fit.price(BEAM))

	print("[MiningBeamCheck] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


## Beam ticks on `body` for `units` whole units (0.5 units per second).
func _beam(body: SiteBody, units: int) -> void:
	_ship.set_meta(&"mine_part", 0.0)
	for i in int(units * 2 * Engine.physics_ticks_per_second) + 2:
		if body.is_queued_for_deletion():
			return
		_inst.bus.projectile_impact.emit(body.global_position, BEAM, _ship.net_id, body, Vector3.UP, Vector3.ZERO, 1.0 / Engine.physics_ticks_per_second, 0)


func _bodies(key: String) -> Array:
	return _inst.registry.query(&"asteroid").filter(func(a: Node) -> bool:
		return a is SiteBody and not a.is_queued_for_deletion() and String((a as SiteBody).look.get("site_key", "")) == key)


func _nearest(list: Array) -> SiteBody:
	list.sort_custom(func(a: SiteBody, b: SiteBody) -> bool:
		return a.global_position.distance_to(_ship.global_position) < b.global_position.distance_to(_ship.global_position))
	return null if list.is_empty() else list[0]


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[MiningBeamCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
