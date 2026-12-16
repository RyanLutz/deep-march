extends Node

## Gates (system-sites_gate.md, S9). Headless, prints [GateCheck] lines and quits.
## Galaxy pass: counts near the data targets, timing, pairs symmetric and in the distance window
## (beyond the base jump range), deterministic, ancient gates only in unpopulated systems and
## far apart, unique codes. Generation: gate locations and sites in gate systems only, ruin codes
## map to real ancient gates. Dead ends served by gates (report). Then boots Main at a common gate:
## an undiscovered gate is refused, a discovered one jumps to the partner gate location with the
## gate charge, and the known codes persist over the jump.
## Godot --headless --path . res://test/GateCheck.tscn

@export var ruin_scan_systems: int = 150
@export var max_jump_sec: float = 90.0

const _MAIN := preload("res://Main.tscn")

var _fail: int = 0
var _rejects: Array = []
var _charges: Array = []
var _wc: WorldConfig


func _ready() -> void:
	var gs := StarField.get_galaxy_seed()
	var c := GateNetwork.config()
	var cat := StarField.get_destinations()

	# 1. Galaxy pass.
	GateNetwork._built = false
	var pairs: Dictionary = GateNetwork.pairs(gs).duplicate()
	var ms := GateNetwork.build_ms
	var anc: Array[StringName] = GateNetwork.ancient_systems(gs).duplicate()
	_log("pass: %d jump gates (%d pairs), %d ancient gates, %d catalog systems, %.0f ms" % [
		pairs.size(), pairs.size() / 2, anc.size(), cat.size(), ms])
	_expect(pairs.size() >= 1.8 * c.jump_gate_pairs and pairs.size() <= 2 * c.jump_gate_pairs, "jump gate count near target")
	_expect(anc.size() >= 0.9 * c.ancient_gates and anc.size() <= c.ancient_gates, "ancient gate count near target")
	var bad: Array = []
	var natural := 0
	for a: StringName in pairs:
		var b: StringName = pairs[a]
		var ra := StarField.record_for(a)
		var d := ra.galaxy_position.distance_to(StarField.record_for(b).galaxy_position)
		if a == b or pairs.get(b, &"") != a or d < c.pair_distance_min or d > c.pair_distance_max or d <= StarField.jump_range_for(ra):
			bad.append(a)
		var rc := _rc(a, gs)
		natural += 1 if rc.x < rc.y else 0
	_expect(bad.is_empty(), "pairs symmetric, in the window, beyond the jump range (%d bad)" % bad.size())
	_log("gate systems naturally populated: %d of %d (the rest populated by force)" % [natural, pairs.size()])
	GateNetwork._built = false
	_expect(GateNetwork.pairs(gs) == pairs and GateNetwork.ancient_systems(gs) == anc, "deterministic")
	var other: Dictionary = GateNetwork.pairs(gs + 1).duplicate()
	_expect(other != pairs, "another seed gives other pairs")
	GateNetwork.pairs(gs)
	var codes := {}
	bad.clear()
	for i in anc.size():
		var s := anc[i]
		var rc := _rc(s, gs)
		if rc.x < rc.y or pairs.has(s) or SiteGenerator.is_populated(String(s), gs, String(StarField.record_for(s).star_type)):
			bad.append(s)
		for j in i:
			if StarField.record_for(s).galaxy_position.distance_to(StarField.record_for(anc[j]).galaxy_position) < c.ancient_min_separation:
				bad.append(s)
		var code := GateNetwork.code_of(s, gs)
		codes[code] = true
		if GateNetwork.system_of_code(code, gs) != s:
			bad.append(s)
	_expect(bad.is_empty() and codes.size() == anc.size(), "ancient gates unpopulated, far apart, unique codes (%d bad)" % bad.size())

	# 2. Generation.
	var a0: StringName = pairs.keys()[0]
	var gdef := LocationDirectory.get_definition(GateNetwork.gate_location(a0))
	var gi := GateNetwork.gate_site_index(gdef) if gdef else -1
	_expect(gdef != null and gdef.kind == &"jump_gate" and gi >= 0 and gdef.faction != &""
		and (gdef.sites[gi] as Dictionary).position == Vector3.ZERO, "jump gate location: owned, gate site at the centre")
	var adef := LocationDirectory.get_definition(GateNetwork.gate_location(anc[0]))
	var ai := GateNetwork.gate_site_index(adef) if adef else -1
	_expect(adef != null and adef.kind == &"ancient_gate" and adef.faction == &"" and ai >= 0
		and String(((adef.sites[ai] as Dictionary).get("params", {}) as Dictionary).get("gate_code", "")) == GateNetwork.code_of(anc[0], gs),
		"ancient gate location: no owner, gate site carries its code")
	_expect(GateNetwork.gate_location(&"sol_start") == &"" or pairs.has(&"sol_start"), "non-gate system has no gate location")
	var ruins := 0
	var ruin_bad := 0
	var gate_locs := 0
	for i in ruin_scan_systems:
		var sys := cat[i].system_id
		for d in LocationDirectory.get_system(sys):
			var k := ContentRegistry.get_location_kind(d.kind)
			if k.galaxy_pass != "none":
				gate_locs += 1
				if not GateNetwork.has_gate(sys, k.galaxy_pass, gs):
					ruin_bad += 1
			for s: Dictionary in d.sites:
				if s.site_id == &"ancient_ruin":
					ruins += 1
					var code := String((s.get("params", {}) as Dictionary).get("gate_code", ""))
					if GateNetwork.system_of_code(code, gs) == &"":
						ruin_bad += 1
	_log("scan %d systems: %d ruins, %d gate locations" % [ruin_scan_systems, ruins, gate_locs])
	_expect(ruins > 0 and ruin_bad == 0, "ruin codes map to real ancient gates, gate locations only in gate systems")

	# 3. Dead ends (report): systems with no other star in the jump range.
	var t := Time.get_ticks_usec()
	var dead := _dead_ends(cat)
	var served := dead.filter(func(id: StringName) -> bool: return pairs.has(id) or anc.has(id)).size()
	_log("dead ends: %d of %d (%.1f %%); served by a gate: %d (%.1f %% of dead ends) [%.0f ms]" % [
		dead.size(), cat.size(), 100.0 * dead.size() / cat.size(), served,
		100.0 * served / maxf(dead.size(), 1), (Time.get_ticks_usec() - t) / 1000.0])

	await _jump(pairs, anc, gs)
	_log("RESULT %s" % ("PASS" if _fail == 0 else "FAIL (%d)" % _fail))
	get_tree().quit(1 if _fail > 0 else 0)


## 4. Main at a common gate: refused while hidden, then the jump to the partner gate location.
func _jump(pairs: Dictionary, anc: Array[StringName], gs: int) -> void:
	var keys := pairs.keys()
	keys.sort()
	var from_sys: StringName = keys[0]
	var to_sys: StringName = pairs[from_sys]
	var from_loc := GateNetwork.gate_location(from_sys)
	var to_loc := GateNetwork.gate_location(to_sys)
	var def := LocationDirectory.get_definition(from_loc)
	var gi := GateNetwork.gate_site_index(def)
	(def.sites[gi] as Dictionary)["owner"] = &""   # test only: the gate starts hidden
	_wc = ResourceLoader.load("res://data/world_config.tres")
	_wc.orchestrator["starting_system_id"] = String(from_sys)
	_wc.orchestrator["start_location_id"] = String(from_loc)
	_wc.orchestrator["start_mode"] = "authored"
	SiteGenerator._orch = _wc.orchestrator
	GameEventBus.warp_request_rejected.connect(func(r: String) -> void: _rejects.append(r))
	GameEventBus.warp_charge_started.connect(func(_s: Node, sec: float, jump: bool) -> void: _charges.append([sec, jump]))
	add_child(_MAIN.instantiate())
	Session.discovery.set_process(false)
	var t0 := Time.get_ticks_msec()
	while PlayerState.get_active_ship() == null and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().process_frame
	var rec := Session.local_record()
	_log("start %s → partner %s (galaxy %.0f, jump range %.0f)" % [from_loc, to_loc,
		StarField.record_for(from_sys).galaxy_position.distance_to(StarField.record_for(to_sys).galaxy_position),
		StarField.jump_range_for(StarField.record_for(from_sys))])
	GameEventBus.request_gate_jump.emit("")
	await _frames(10)
	_expect(_rejects.has("gate_unknown") and _charges.is_empty(), "undiscovered gate refused %s" % [_rejects])
	var code := GateNetwork.code_of(anc[0], gs)
	_expect(DiscoveryService.learn_code(rec, {"params": {"gate_code": code}}) and not DiscoveryService.learn_code(rec, {"params": {"gate_code": code}}),
		"a ruin code is learned once")
	var found := Session.discovery.check(rec)
	_expect(SiteGenerator.site_key(from_loc, gi) in found, "gate discovered by approach")
	GameEventBus.request_gate_jump.emit("")
	t0 = Time.get_ticks_msec()
	var here := &""
	while Time.get_ticks_msec() - t0 < max_jump_sec * 1000.0:
		await get_tree().process_frame
		var s := PlayerState.get_active_ship()
		if s != null and s.get_parent() is LocationInstance:
			here = (s.get_parent() as LocationInstance).definition.id
			if here == to_loc:
				break
	_log("jump: charge %s, arrived at %s after %.1f s" % [_charges, here, (Time.get_ticks_msec() - t0) / 1000.0])
	_expect(here == to_loc, "jump arrives at the partner gate location")
	_expect(not _charges.is_empty() and is_equal_approx(float(_charges[0][0]), GateNetwork.config().jump_gate_charge_sec)
		and _charges[0][1], "gate charge (fold) used")
	await _frames(10)
	_expect(rec.known_gate_codes.has(code) and PlayerState.known_gate_codes.has(code), "code list persists over the jump (server and client)")


func _dead_ends(cat: Array[SFStarRecord]) -> Array:
	var cell := StarField.get_config().base_jump_range   # grid cell >= the jump range
	var grid := {}
	for s in cat:
		var k := Vector2i(floori(s.galaxy_position.x / cell), floori(s.galaxy_position.z / cell))
		if not grid.has(k):
			grid[k] = []
		grid[k].append(s)
	var out: Array = []
	for s in cat:
		var k := Vector2i(floori(s.galaxy_position.x / cell), floori(s.galaxy_position.z / cell))
		var r2 := StarField.jump_range_for(s) * StarField.jump_range_for(s)
		var any := false
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for o: SFStarRecord in grid.get(k + Vector2i(dx, dz), []):
					if o != s and s.galaxy_position.distance_squared_to(o.galaxy_position) <= r2:
						any = true
						break
		if not any:
			out.append(s.system_id)
	return out


func _rc(id: StringName, gs: int) -> Vector2:
	var r := StarField.record_for(id)
	return SiteGenerator._roll_chance(String(id), gs, String(r.star_type), SiteGenerator.density_at(r.galaxy_position, gs))


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	_log("%s %s" % ["PASS" if ok else "FAIL", what])


func _log(msg: String) -> void:
	print("[GateCheck] ", msg)
