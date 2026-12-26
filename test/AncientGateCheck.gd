extends Node

## Ancient gates, Build Step 8 (system-sites_ancient_gate.md). Headless, prints [AncientGateCheck] lines.
## Glyph codes (round trip over every gate, unique, garbage decodes to nothing), mystery per gate
## (seeded, in the generated site), kind allows only natural sites and props, codes come only from
## gate and ruin sites, sharing rules, then Main at an ancient gate: blind jump needs a known and
## chosen code, unknown code refused, any gate to any other, jump costs nothing, charge 3 s.
## Godot --headless --path . res://test/AncientGateCheck.tscn

@export var max_jump_sec: float = 180.0
@export var scan_systems: int = 150

const _MAIN := preload("res://Main.tscn")

var _fail: int = 0
var _rejects: Array = []
var _charges: Array = []


func _ready() -> void:
	var gs := StarField.get_galaxy_seed()
	var c := GateNetwork.config()
	var anc: Array[StringName] = GateNetwork.ancient_systems(gs).duplicate()
	_expect(anc.size() >= 90, "ancient gates exist (%d)" % anc.size())

	# 1. Glyph code.
	var codes := {}
	var bad := 0
	for s in anc:
		var p := StarField.record_for(s).galaxy_position
		var code := GateNetwork.code_of(s, gs)
		var cell := GateNetwork.decode_code(code)
		codes[code] = true
		if code == "" or cell.is_empty() or GateNetwork.encode_position(cell[0]) != code or GateNetwork.system_of_code(code, gs) != s \
				or absf((cell[0] as Vector3).x - p.x) > c.glyph_step or absf((cell[0] as Vector3).y - p.y) > c.glyph_step \
				or absf((cell[0] as Vector3).z - p.z) > c.glyph_step or GateNetwork.encode_position(p) != code:
			bad += 1
	_expect(bad == 0 and codes.size() == anc.size(), "encode/decode round trip, codes unique, no salt (%d bad, %d codes) e.g. %s" % [bad, codes.size(), GateNetwork.code_of(anc[0], gs)])
	_expect(c.glyph_step * sqrt(3.0) < c.ancient_min_separation, "glyph step keeps codes unique by construction")
	var garbage := ["", "-", "AB", "AB-CD", "AB-CD-EF-GH", "ab-cd-ef", "A1-CD-EF", "ABC-DE-FG", "A-BC-DE", "AB CD EF", "0000-0000"]
	var gbad := 0
	for g: String in garbage:
		if not GateNetwork.decode_code(g).is_empty() or GateNetwork.system_of_code(g, gs) != &"":
			gbad += 1
	_expect(gbad == 0, "garbage decodes to nothing (%d wrong)" % gbad)
	_expect(GateNetwork.system_of_code("ZZ-ZZ-ZZ", gs) == &"" and not GateNetwork.decode_code("ZZ-ZZ-ZZ").is_empty(), "a valid code that owns no gate is no gate")
	_expect(GateNetwork.encode_position(Vector3(1e7, 0, 0)) == "", "off-grid position has no code")
	_expect(GateNetwork.code_of(&"sol_start", gs) == "", "non-gate system has no code")

	# 2. Generated gate locations: mystery, kind rule, codes only from gate and ruin sites.
	var kind: LocationKind = ContentRegistry.get_location_kind(&"ancient_gate")
	_expect(kind != null and kind.allowed_site_categories.has("natural") and kind.allowed_site_categories.has("prop")
		and not kind.allowed_site_categories.has("station") and not kind.allowed_site_categories.has("traffic")
		and kind.flotsam_table.is_empty(), "kind table allows only natural sites and props (and its gate)")
	var kinds := {}
	var mbad := 0
	var cat_bad := 0
	var mys_bad := 0
	var one_bad := 0
	var det_bad := 0
	for s in anc:
		var def := LocationDirectory.get_definition(GateNetwork.gate_location(s))
		if def == null or def.faction != &"":
			mbad += 1
			continue
		var n := 0
		for site: Dictionary in def.sites:
			var sd: SiteDefinition = ContentRegistry.sites[String(site.site_id)]
			if not kind.allowed_site_categories.has(sd.category):
				cat_bad += 1
			if sd.id == &"ancient_mystery":
				n += 1
				var m: Dictionary = (site.get("params", {}) as Dictionary).get("mystery", {})
				kinds[m.get("kind", "")] = int(kinds.get(m.get("kind", ""), 0)) + 1
				if m != GateNetwork.mystery_of(s, gs) or m.is_empty() or not _mystery_ok(m, s, anc):
					mys_bad += 1
		if n != 1:
			one_bad += 1
		if GateNetwork.mystery_of(s, gs) != GateNetwork.mystery_of(s, gs):
			det_bad += 1
	_log("mysteries: %s" % [kinds])
	_expect(mbad == 0 and cat_bad == 0, "gate locations: no owner, only allowed site categories (%d, %d bad)" % [mbad, cat_bad])
	_expect(one_bad == 0 and mys_bad == 0 and det_bad == 0, "one valid seeded mystery per gate (%d, %d, %d bad)" % [one_bad, mys_bad, det_bad])
	_expect(kinds.size() == c.mysteries.size(), "every mystery kind occurs")
	GateNetwork._built = false
	var before := GateNetwork.mystery_of(anc[3], gs)
	GateNetwork._built = false
	_expect(GateNetwork.mystery_of(anc[3], gs) == before, "mystery is the same after a rebuild")
	var cat := StarField.get_destinations()
	var code_bad := 0
	for i in scan_systems:
		for d in LocationDirectory.get_system(cat[i].system_id):
			for site: Dictionary in d.sites:
				var sd: SiteDefinition = ContentRegistry.sites[String(site.site_id)]
				var p: Dictionary = site.get("params", {})
				if (p.has("gate_code") and String(sd.params.get("gives_gate_code", "")) == "") \
						or (p.has("mystery") and not sd.params.get("gives_mystery", false)):
					code_bad += 1
	for s in anc:   # codes also only from the gate itself in the gate location
		for site: Dictionary in LocationDirectory.get_definition(GateNetwork.gate_location(s)).sites:
			if (site.get("params", {}) as Dictionary).has("gate_code") and site.site_id != &"ancient_gate_structure":
				code_bad += 1
	_expect(code_bad == 0, "only gate and ruin sites carry a code (%d bad)" % code_bad)

	# 3. Learning a mystery, once, never a code.
	var rec := PlayerRecord.new()
	var vault := {"params": {"mystery": {"kind": "vault", "tech": "sol_fusion_core", "xp": 1}}}
	var lead := {"params": {"mystery": {"kind": "lead", "lead": String(anc[1]), "xp": 1}}}
	_expect(DiscoveryService.learn_mystery(rec, vault) and not DiscoveryService.learn_mystery(rec, vault)
		and DiscoveryService.learn_mystery(rec, lead) and rec.known_technologies.has("sol_fusion_core")
		and rec.known_leads.has(String(anc[1])) and rec.known_gate_codes.is_empty(), "vault and lead learned once; a lead gives no code")

	# 4. Sharing.
	_sharing(anc, gs)

	# 5. Live: blind jump.
	await _live(anc, gs)
	_log("RESULT %s" % ("PASS" if _fail == 0 else "FAIL (%d)" % _fail))
	get_tree().quit(1 if _fail > 0 else 0)


func _mystery_ok(m: Dictionary, s: StringName, anc: Array[StringName]) -> bool:
	match String(m.kind):
		"vault":
			var wc: WreckConfig = ResourceLoader.load("res://data/wreck_config.tres")
			for l: Array in wc.technologies.values():
				if String(m.get("tech", "")) in l:
					return true
			return false
		"artifact":
			return String(m.get("lore", "")) in GateNetwork.config().lore
		"lead":
			return StringName(m.get("lead", "")) in anc and StringName(m.lead) != s
	return false


func _sharing(anc: Array[StringName], gs: int) -> void:
	var code := GateNetwork.code_of(anc[0], gs)
	var here := Node3D.new()
	var there := Node3D.new()
	var a := PlayerRecord.new()
	var b := PlayerRecord.new()
	var d := PlayerRecord.new()
	for r in [[a, here], [b, here], [d, there]]:
		var sh := Ship.new()
		(r[1] as Node3D).add_child(sh)
		(r[0] as PlayerRecord)._controlled = sh
	_expect(DiscoveryService.share_code(a, b, code) == "code_unknown" and b.known_gate_codes.is_empty(), "share: the sender must know the code")
	a.known_gate_codes[code] = true
	_expect(DiscoveryService.share_code(a, a, code) == "no_target" and DiscoveryService.share_code(a, null, code) == "no_target", "share: needs another player")
	_expect(DiscoveryService.share_code(a, d, code) == "not_here" and d.known_gate_codes.is_empty(), "share: the target must be in the same location")
	_expect(DiscoveryService.share_code(a, b, "not-a-code") == "code_unknown", "share: only a known code")
	_expect(DiscoveryService.share_code(a, b, code) == "" and b.known_gate_codes.has(code) and a.known_gate_codes.has(code), "share: target learns it, sender keeps it")
	_expect(DiscoveryService.share_code(a, b, code) == "" and b.known_gate_codes.size() == 1, "share: a known code changes nothing")


func _live(anc: Array[StringName], gs: int) -> void:
	var c := GateNetwork.config()
	var saved := [c.heat_sec, c.burst_sec, c.cool_sec]
	c.heat_sec = 1.0   # short orb timeline for the test (the swap is at 1.2 s)
	c.burst_sec = 0.4
	c.cool_sec = 0.5
	var s0: StringName = anc[0]
	var s1: StringName = anc[1]
	var s2: StringName = anc[2]
	var loc0 := GateNetwork.gate_location(s0)
	var wc: WorldConfig = ResourceLoader.load("res://data/world_config.tres")
	wc.orchestrator["starting_system_id"] = String(s0)
	wc.orchestrator["start_location_id"] = String(loc0)
	wc.orchestrator["start_mode"] = "authored"
	TestFleet.add_escorts()
	SiteGenerator._orch = wc.orchestrator
	GameEventBus.warp_request_rejected.connect(func(r: String) -> void: _rejects.append(r))
	add_child(_MAIN.instantiate())
	Session.discovery.set_process(false)
	var t0 := Time.get_ticks_msec()
	while PlayerState.get_active_ship() == null and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().process_frame
	await _frames(10)
	var rec := Session.local_record()
	var acct := EconomyService.account_of(rec.peer_id)
	var ship := rec.controlled_ship()
	GameEventBus.warp_charge_started.connect(func(_s: Node, sec: float, jump: bool) -> void:
		_charges.append([sec, jump]))
	_log("start %s (code %s)" % [loc0, GateNetwork.code_of(s0, gs)])
	GameEventBus.request_gate_jump.emit("")
	await _frames(10)
	_expect(_rejects.has("gate_unknown") and _charges.is_empty(), "undiscovered gate refused %s" % [_rejects])
	Session.discovery.check(rec)
	await _frames(5)
	var own := GateNetwork.code_of(s0, gs)
	_expect(rec.known_gate_codes.has(own) and PlayerState.known_gate_codes.has(own), "scanning the gate gives its own code")
	# Ancient gate radius (§6.2): a code cannot be chosen from outside ancient_radius_m.
	var ring := GateNetwork.ring_of(LocationDirectory.get_definition(loc0))
	var inst := ship.get_parent() as LocationInstance
	ship.global_position = inst.to_global(ring.pos + Vector3(GateNetwork.config().ancient_radius_m * 2.0, 0, 0))
	GameEventBus.request_gate_choose.emit(own)
	await _frames(5)
	_expect(rec.gate_choice == "", "choose refused outside the ancient radius")
	_place(ship, inst.to_global(ring.pos + ring.axis * GateNetwork.config().ancient_radius_m * 0.8))   # outside the closed sphere (300 m)
	await _frames(5)
	var near := DockPanel.near_gate(LocationDirectory.get_definition(loc0), ship.position)
	_expect(near.get("ancient", false) and not near.has("dest") and not near.has("toll"), "near prompt data: ancient, no destination %s" % [near])
	var text := DockPanel.ancient_prompt_text("G", 2, false)
	_expect(text.contains("WAKE") and not text.contains(String(s1)) and DockPanel.ancient_prompt_text("G", 2, true).contains("2 GATES"),
		"prompt text: wake, then the number of gates [%s]" % text)
	# Blind jump needs a known, chosen code.
	_rejects.clear()
	GameEventBus.request_gate_jump.emit("")
	await _frames(10)
	_expect(_rejects.has("code_unknown") and _charges.is_empty() and not (ship.get_node("AIPilot") as AIPilot).has_gate_pass(), "no chosen code: refused, no fly-through %s" % [_rejects])
	var c1 := GateNetwork.code_of(s1, gs)
	GameEventBus.request_gate_choose.emit(c1)
	await _frames(5)
	_expect(rec.gate_choice == "" and PlayerState.gate_choice == "", "unknown code cannot be chosen")
	GameEventBus.request_gate_jump.emit(c1)
	await _frames(10)
	_expect(_charges.is_empty() and rec.gate_choice == "", "unknown code rejected on a jump request")
	GameEventBus.request_gate_choose.emit(own)
	await _frames(5)
	_rejects.clear()
	GameEventBus.request_gate_jump.emit("")
	await _frames(10)
	_expect(_rejects.has("same_location") and _charges.is_empty(), "own code names the same gate %s" % [_rejects])
	# Waking (§6.3): refused from afar, kept for the player once done.
	_place(ship, inst.to_global(ring.pos + ring.axis * GateNetwork.config().ancient_radius_m * 2.0))
	_rejects.clear()
	GameEventBus.request_gate_wake.emit()
	await _frames(5)
	_expect(not rec.woken_gates.has(s0), "wake refused outside the radius")
	_place(ship, inst.to_global(ring.pos + ring.axis * GateNetwork.config().ancient_radius_m * 0.8))
	await _frames(5)
	GameEventBus.request_gate_wake.emit()
	await _frames(5)
	_expect(rec.woken_gates.has(s0) and PlayerState.woken_gates.has(s0), "wake inside the radius: kept on the server and the client")
	# Jump 1: s0 -> s1, free.
	DiscoveryService.learn_code(rec, {"params": {"gate_code": c1}})
	Session.economy.wallets[acct] = 777
	GameEventBus.request_gate_choose.emit(c1)
	await _frames(5)
	_expect(rec.gate_choice == c1 and PlayerState.gate_choice == c1, "a known code is chosen (server and client)")
	_rejects.clear()
	GameEventBus.request_gate_jump.emit("")
	await _frames(3)
	_expect(_rejects.has("gate_opening") and not (ship.get_node("AIPilot") as AIPilot).has_gate_pass(), "fly-through refused while the toroid forms %s" % [_rejects])
	await get_tree().create_timer(2.5).timeout   # the gate checks every 0.25 s; the swap is at 1.2 s
	var open_shape := inst.find_child("OpenShape", true, false) as CollisionShape3D
	var closed_shape := inst.find_child("ClosedShape", true, false) as CollisionShape3D
	_expect(open_shape != null and not open_shape.disabled and closed_shape.disabled, "woken gate: open (ring shape, no sphere)")
	_rejects.clear()
	GameEventBus.request_gate_jump.emit("")
	await _frames(5)
	_expect((ship.get_node("AIPilot") as AIPilot).has_gate_pass() and _charges.is_empty(), "dock key request starts the thrust-only fly-through, not the jump")
	var at := await _await_location(GateNetwork.gate_location(s1))
	_log("jump 1: charges %s rejects %s arrived %s" % [_charges, _rejects, at])
	_expect(at == GateNetwork.gate_location(s1), "arrives at the gate of the chosen code")
	_expect(not _charges.is_empty() and is_equal_approx(float(_charges[0][0]), c.ancient_gate_charge_sec) and _charges[0][1], "charge is the ancient gate charge (3 s), a jump")
	_expect(Session.economy.balance(acct) == 777 and rec.gate_choice == "", "the jump cost nothing; the choice is used up")
	# Jump 2: any gate to any other: s1 -> s2 (code learned from a ruin, say).
	ship = rec.controlled_ship()
	Session.discovery.check(rec)
	var c2 := GateNetwork.code_of(s2, gs)
	DiscoveryService.learn_code(rec, {"params": {"gate_code": c2}})
	await _frames(5)
	# An ancient gate is arrived at from afar: fly in to its radius first (test placement).
	inst = ship.get_parent() as LocationInstance
	ring = GateNetwork.ring_of(inst.definition)
	_place(ship, inst.to_global(ring.pos + ring.axis * GateNetwork.config().ancient_radius_m * 0.8))
	await _frames(5)
	GameEventBus.request_gate_wake.emit()
	GameEventBus.request_gate_choose.emit(c2)
	await get_tree().create_timer(2.5).timeout   # the toroid forms
	_charges.clear()
	GameEventBus.request_gate_jump.emit("")
	at = await _await_location(GateNetwork.gate_location(s2))
	_log("jump 2: charges %s rejects %s arrived %s" % [_charges, _rejects, at])
	_expect(at == GateNetwork.gate_location(s2) and Session.economy.balance(acct) == 777, "any gate leads to any other whose code is known, free")
	c.heat_sec = saved[0]
	c.burst_sec = saved[1]
	c.cool_sec = saved[2]


## Test placement of a ship at rest: set the physics state too, or the body snaps back.
func _place(ship: RigidBody3D, at: Vector3) -> void:
	var t := ship.global_transform
	t.origin = at
	ship.global_transform = t
	PhysicsServer3D.body_set_state(ship.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, t)
	PhysicsServer3D.body_set_state(ship.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)


func _await_location(target: StringName) -> StringName:
	var t0 := Time.get_ticks_msec()
	var here := &""
	while Time.get_ticks_msec() - t0 < max_jump_sec * 1000.0:
		await get_tree().process_frame
		var s := PlayerState.get_active_ship()
		if s != null and s.get_parent() is LocationInstance:
			here = (s.get_parent() as LocationInstance).definition.id
			if here == target:
				await _frames(10)
				return here
	return here


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	_log("%s %s" % ["PASS" if ok else "FAIL", what])


func _log(msg: String) -> void:
	print("[AncientGateCheck] ", msg)
