extends Node

## Natural site resources, drops and repopulation wiring (system-sites_natural.md §2-4). Headless,
## prints [NaturalResourceCheck] lines and RESULT PASS/FAIL.
## Godot --headless --path . res://test/NaturalResourceCheck.tscn

var _fail: int = 0
var _drops: Array = []


func _ready() -> void:
	# Data: every natural site with an entity names a good that exists; repopulating sites are complete.
	for id: StringName in [&"asteroid_field", &"debris_field", &"ice_pocket", &"very_large_asteroid"]:
		var p: Dictionary = (ContentRegistry.sites[id] as SiteDefinition).params
		_expect(ContentRegistry.goods.has(String(p.get("good", ""))), "%s good '%s' is a registered good" % [id, p.get("good")])
		if bool(p.get("repopulates", false)):
			_expect((p.has("repop_per_tick") and p.has("population_max")) or p.has("repop_frac"), "%s repopulates with data" % id)
	_expect(bool((ContentRegistry.sites[&"ice_pocket"] as SiteDefinition).params.get("repopulates", false)), "ice pocket repopulates")

	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = &"test_hub/zz_natres"
	def.spawn_tables.clear()
	var sites: Array = []
	for id: StringName in [&"asteroid_field", &"debris_field", &"ice_pocket", &"very_large_asteroid"]:
		sites.append({"site_id": id, "position": Vector3(20000 + 6000 * sites.size(), 0, 0), "heading_deg": 0.0, "owner": &"",
				"params": {"field": {"radius": 400.0, "density": 1.0}} if id in [&"asteroid_field", &"ice_pocket"] else {}})
	def.sites.assign(sites)
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	LocationSpawner.run(inst, LocationSpawner.site_objects_of(def) + LocationSpawner.fields_of(def), RandomNumberGenerator.new(), null, 1000, 0)
	var ship := Node3D.new()   # a ship near each field makes its rock bodies (system-asteroid_fields.md §5)
	inst.add_child(ship)
	inst.registry.register(ship, &"ship")
	for f_idx in [0, 2]:
		ship.position = (def.sites[f_idx]["position"] as Vector3)
		var field := AsteroidField.of(inst, SiteGenerator.site_key(def.id, f_idx))
		for _i in 4:
			field._check()
	inst.bus.resource_dropped.connect(func(_p: Vector3, g: StringName, u: int, k: String) -> void: _drops.append([g, u, k]))
	var bodies: Array = inst.registry.query(&"asteroid").filter(func(a: Node) -> bool: return a is SiteBody)

	var rock := _first(bodies, def, 0, "")
	var debris := _first(bodies, def, 1, "")
	var ice := _first(bodies, def, 2, "")
	var big := _first(bodies, def, 3, "")
	_expect(rock != null and debris != null and ice != null and big != null, "all four site types spawned")
	var expect_units := int((rock.look.drops as Dictionary)[rock.size_tier])
	_expect(rock.look.good == &"iron_ore" and expect_units > 0, "rock %s carries iron_ore, drops %d" % [rock.size_tier, expect_units])
	_expect(rock.harvest_units() > rock.drop_units(), "harvest %d > destroy %d" % [rock.harvest_units(), rock.drop_units()])
	rock.apply_damage(1.0e9)
	_expect(_drops.size() == 1 and _drops[0][0] == &"iron_ore" and _drops[0][1] == expect_units, "destroyed rock drops %d iron_ore: %s" % [expect_units, _drops])
	debris.apply_damage(1.0e9)
	_expect(_drops.size() == 2 and _drops[1][0] == &"scrap_metal" and _drops[1][1] >= 1, "destroyed debris drops scrap_metal: %s" % [_drops])
	ice.apply_damage(1.0e9)
	big.apply_damage(1.0e9)
	await get_tree().process_frame
	_expect(is_instance_valid(ice) and not ice.is_queued_for_deletion() and ice.hull_hp > 0.0, "ice pocket cannot be destroyed")
	_expect(is_instance_valid(big) and not big.is_queued_for_deletion() and big.hull_hp > 0.0, "very large asteroid cannot be destroyed")
	_expect(_drops.size() == 2, "indestructible bodies drop nothing")

	# Ice pocket repopulation uses the same catch-up entry as the clusters.
	var entry: Dictionary = LocationSpawner.fields_of(def).filter(func(e: Dictionary) -> bool: return String(e.site_key).ends_with("@2"))[0]
	_expect(entry.has("repop") and entry.repop.max == entry.rocks and entry.rocks > 0, "ice pocket field entry has repop data: %s" % [entry.get("repop")])
	print("[NaturalResourceCheck] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _first(bodies: Array, def: LocationDefinition, idx: int, _x: String) -> SiteBody:
	var key := SiteGenerator.site_key(def.id, idx)
	for b: SiteBody in bodies:
		if String(b.look.get("site_key", "")) == key:
			return b
	return null


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[NaturalResourceCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
