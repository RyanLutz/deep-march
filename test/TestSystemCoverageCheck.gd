extends Node

## Authored test systems (system-start_systems.md, 9b). Headless, prints [TestSystemCoverageCheck] lines and a
## RESULT line. Checks: every location kind, site type and flotsam entry has a test location (exceptions in
## data/test_systems.tres, each with a reason); the test systems are not destinations; the gate tables hold
## the authored pairing and ancient codes; every authored test location builds (instance, spawn tables, sites,
## traffic, hazard zones, flotsam) and the wreck field holds a technology wreck and a trapped wreck.
## Godot --headless --path . res://test/TestSystemCoverageCheck.tscn

var _fail: int = 0


func _ready() -> void:
	var cfg := ResourceLoader.load("res://data/test_systems.tres") as TestSystemsConfig
	var skip: Dictionary = {}
	for e: Dictionary in cfg.exceptions:
		_expect(String(e.get("reason", "")) != "", "exception %s has a reason" % e.get("id", "?"))
		skip[String(e.get("id", ""))] = true

	var test_systems: Array[StringName] = []
	for id: String in ContentRegistry.systems:
		if (ContentRegistry.systems[id] as SystemData).test_only:
			test_systems.append(StringName(id))
	_expect(test_systems.has(&"test_hub") and test_systems.has(&"test_gates"), "test systems found: %s" % [test_systems])
	var dest_ids := {}
	for s: SFStarRecord in StarField.get_destinations():
		dest_ids[s.system_id] = true
	for sys in test_systems:
		_expect(not dest_ids.has(sys), "%s is not a destination (no map, start search or gate pass)" % sys)

	# Coverage over the authored locations of the test systems.
	var defs: Array[LocationDefinition] = []
	for sys in test_systems:
		defs.append_array(ContentRegistry.get_locations_for_system(sys))
	var kinds := {}
	var sites := {}
	var flots := {}
	for d in defs:
		kinds[String(d.kind)] = true
		var kind := ContentRegistry.get_location_kind(d.kind)
		_expect(kind != null, "%s: kind %s exists" % [d.id, d.kind])
		if kind != null:
			for w: FlotsamWeight in kind.flotsam_table:
				flots[String(w.flotsam_id)] = true
		for s: Dictionary in d.sites:
			var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
			_expect(sd != null, "%s: site %s exists" % [d.id, s.get("site_id", "")])
			if sd == null:
				continue
			sites[String(sd.id)] = true
			if sd.category == "traffic":
				var prm := sd.params.duplicate()
				prm.merge(s.get("params", {}), true)
				var tt: TrafficType = ContentRegistry.traffic_types.get(String(prm.get("traffic_type", "")))
				if tt != null and tt.drop_flotsam != &"":
					flots[String(tt.drop_flotsam)] = true
	_cover("location kind", ContentRegistry.location_kinds.keys(), kinds, skip)
	_cover("site", ContentRegistry.sites.keys(), sites, skip)
	_cover("flotsam", ContentRegistry.flotsam.keys(), flots, skip)

	_check_gates()
	await _check_build(defs)
	print("[TestSystemCoverageCheck] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _cover(what: String, all: Array, have: Dictionary, skip: Dictionary) -> void:
	var missing: Array = all.filter(func(id: String) -> bool: return not have.has(id) and not skip.has(id))
	missing.sort()
	_expect(missing.is_empty(), "every %s has a test location (%d of %d; missing %s)" % [what, all.size() - missing.size(), all.size(), missing])
	for id: String in skip:
		_expect(not have.has(id) or not all.has(id), "exception %s is not covered anyway (remove it)" % id) if all.has(id) else null


func _check_gates() -> void:
	var gs: int = StarField.get_galaxy_seed()
	_expect(GateNetwork.partner_of(&"test_hub", gs) == &"test_gates" and GateNetwork.partner_of(&"test_gates", gs) == &"test_hub",
			"common gate pair test_hub <-> test_gates")
	_expect(GateNetwork.has_gate(&"test_hub", "jump_gate", gs) and GateNetwork.has_gate(&"test_gates", "jump_gate", gs), "both have a common gate")
	var c1 := GateNetwork.code_of(&"test_hub", gs)
	var c2 := GateNetwork.code_of(&"test_gates", gs)
	_expect(c1 != "" and c2 != "" and c1 != c2, "two ancient gates with their own codes (%s, %s)" % [c1, c2])
	_expect(GateNetwork.system_of_code(c1, gs) == &"test_hub" and GateNetwork.system_of_code(c2, gs) == &"test_gates", "codes lead to their systems")
	_expect(not GateNetwork.ancient_systems(gs).has(&"test_hub") and not GateNetwork.pairs(gs).has(&"test_hub"), "galaxy pass tables stay generated only")
	_expect(GateNetwork.gate_location(&"test_hub") != &"" and GateNetwork.gate_location(&"test_gates") != &"", "gate locations found")
	_expect(not GateNetwork.mystery_of(&"test_hub", gs).is_empty(), "test_hub mystery")
	var gate_def := LocationDirectory.get_definition(&"test_hub/ancient_gate_1")
	var gi := GateNetwork.gate_site_index(gate_def)
	_expect(gi >= 0 and ((gate_def.sites[gi] as Dictionary).get("params", {}) as Dictionary).get("gate_code", "") == c1, "authored ancient gate site carries its code")
	var mys := false
	for s: Dictionary in gate_def.sites:
		mys = mys or (s.get("params", {}) as Dictionary).has("mystery")
	_expect(mys, "authored mystery site carries its mystery")
	_expect(GateNetwork.ruin_code(&"test_hub/deep_space_1", 2, gs) != "", "ruin code resolves")


func _check_build(defs: Array[LocationDefinition]) -> void:
	var store := SiteStateStore.new()
	add_child(store)
	var built := 0
	var tech := 0
	var trap := 0
	var traffic := 0
	var zones := 0
	for d in defs:
		var def := LocationDirectory.get_definition(d.id)
		_expect(def != null and def.sites.size() == d.sites.size(), "%s is in the directory with its sites" % d.id)
		if def == null:
			continue
		var inst := LocationInstance.create(self, def, LocationDirectory.config())
		await get_tree().process_frame
		var tables := LocationSpawner.tables_of(def)
		tables.append_array(LocationSpawner.flotsam_of(def, store, RandomNumberGenerator.new()))
		LocationSpawner.run(inst, tables, RandomNumberGenerator.new(), null, 1000, 0)
		built += 1
		for e: Dictionary in tables:
			match String(e.get("type", "")):
				"traffic": traffic += 1
				"hazard_zone": zones += 1
				"site_objects":
					for o: Dictionary in e.get("objects", []):
						var look: Dictionary = o.get("look", {})
						if String(look.get("tech", "")) != "" and not look.has("flotsam_id") and String(def.id).ends_with("belt_2"):
							tech += 1
						if look.has("trap") and String(def.id).ends_with("belt_2"):
							trap += 1
		inst.viewport.free()
	_expect(built == defs.size() and built >= 20, "%d test locations built without error" % built)
	_expect(traffic >= 3, "traffic entries built (%d)" % traffic)
	_expect(zones >= 3, "hazard zones built (%d)" % zones)
	_expect(tech >= 1, "wreck field holds a technology wreck (%d)" % tech)
	_expect(trap >= 1, "wreck field holds a trapped wreck (%d)" % trap)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	if ok and (" exists" in what or "in the directory" in what):
		return   # per-item passes are not printed
	print("[TestSystemCoverageCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
