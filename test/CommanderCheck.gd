extends Node

## AI commander and raid director (system-ai_commander.md §10). Headless, prints [CommanderCheck]
## lines and quits. One check per "done when" line: C1 relations, C2 a CTU patrol attacks one target
## together, C3 flank / escort / withdraw, C4 a raid travels from a source system and arrives.
## The raid doctrine is test only, set on the Civic Transit Union at run time. The Steppe Horde checks
## and Draugr Raiders checks use Civic Transit Union ships as stand-ins for the role tags screen and striker.
## Run wrapped for the physics-only rule:
## Godot --headless --path . res://test/PhysicsMotionCheck.tscn -- --target res://test/CommanderCheck.tscn --max-sec 400

@export var timeout_sec: float = 40.0
@export var hull_boost: float = 100.0    # test-only: nobody dies before its check

const CTU := "civic_transit_union"

var _fail := 0
var _factory: ShipFactory


func _ready() -> void:
	Session.discovery.set_process(false)
	_factory = ShipFactory.new()
	add_child(_factory)
	_check_data()
	await _check_relations()
	await _check_patrol()
	await _check_convoy()
	await _check_horde()
	await _check_draugr()
	await _check_raid()
	_log("RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _check_data() -> void:
	var roles := ContentRegistry.known_roles()
	var bad: Array = []
	for id: String in ContentRegistry.doctrines:
		bad.append_array((ContentRegistry.doctrines[id] as Doctrine).errors(roles))
	_expect(ContentRegistry.doctrines.size() >= 2 and bad.is_empty(), "every doctrine loads (%d, faults %s)" % [ContentRegistry.doctrines.size(), bad])

	var broken: Doctrine = (ContentRegistry.get_doctrine(&"ctu_patrol") as Doctrine).duplicate()
	var phase := TacticPhase.new()
	phase.id = &"a"
	phase.orders = {&"no_such_role": OrderAttack.new(), &"*": Resource.new()}
	var end := PhaseEnd.new()
	end.next = &"nowhere"
	end.condition = ConditionTargetDestroyed.new()
	phase.ends = [end, PhaseEnd.new()]
	var t := Tactic.new()
	t.phases = [phase]
	broken.tactics = [t]
	var found := " | ".join(broken.errors(roles))
	_expect(["unknown role", "unknown order", "unknown condition", "unknown next phase"].all(func(w: String) -> bool: return w in found),
		"unknown roles, orders, conditions and phases fail (%s)" % found)

	# No faction, ship class or tactic id in the system code.
	var ids: Array = ContentRegistry.get_all_ids("factions") + ContentRegistry.ships.keys()
	for d: Doctrine in ContentRegistry.doctrines.values():
		ids.append_array(d.tactics.map(func(x: Tactic) -> String: return String(x.id)))
	var files: Array = ["res://gameplay/ai/AIController.gd", "res://gameplay/fleet_command/GroupMove.gd"]
	for dir: String in ["res://gameplay/ai/commander", "res://gameplay/ai/commander/orders", "res://gameplay/ai/commander/conditions"]:
		for f in ResourceLoader.list_directory(dir):
			if f.ends_with(".gd"):
				files.append(dir.path_join(f))
	var hits: Array = []
	for f: String in files:
		var code := (load(f) as GDScript).source_code
		for id: String in ids:
			if code.contains("\"%s\"" % id) or code.contains("&\"%s\"" % id):
				hits.append("%s: %s" % [f.get_file(), id])
	_expect(files.size() > 10 and hits.is_empty(), "system code holds no faction, class or tactic id (%d files, %s)" % [files.size(), hits])


func _instance(id: StringName) -> LocationInstance:
	var def := (LocationDirectory.get_definition(&"test_hub/planet_1") as LocationDefinition).duplicate()
	def.id = id
	def.sites = [] as Array[Dictionary]
	def.spawn_tables = [] as Array[Dictionary]
	var inst := LocationInstance.create(self, def, LocationDirectory.config())
	inst.set_state(LocationInstance.State.ACTIVE)
	return inst


func _ship(inst: LocationInstance, cls: String, variant: String, faction: String, pos: Vector3, ai_profile := "patrol") -> Ship:
	var s := _factory.spawn_ship(cls, variant, pos, faction, false, {}, ai_profile, inst) as Ship
	s.hull_max *= hull_boost
	s.hull_hp = s.hull_max
	return s


func _raider(inst: LocationInstance, pos: Vector3) -> Ship:
	return _ship(inst, "axum-fighter-1", "axum_fighter_patrol", "rust_warlords", pos)


func _ai(s: Ship) -> AIController:
	return s.get_node("AIController") as AIController


func _wait(cond: Callable, sec := timeout_sec) -> bool:
	for i in int(sec * Engine.physics_ticks_per_second):
		if cond.call():
			return true
		await get_tree().physics_frame
	return false


func _end(inst: LocationInstance) -> void:
	inst.viewport.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame


# C1: hostile factions engage, neutral ones do not.
func _check_relations() -> void:
	var inst := _instance(&"zz_cmd/relations")
	var police := _ship(inst, "civic_roadster", "civic_roadster_a", CTU, Vector3(0, 0, 0))
	var raider := _raider(inst, Vector3(300, 0, 0))
	var a := _ship(inst, "civic_roadster", "civic_roadster_a", CTU, Vector3(0, 0, 4000))
	var b := _ship(inst, "civic_shuttle", "civic_shuttle_a", "independent", Vector3(300, 0, 4000))
	await get_tree().physics_frame
	await get_tree().physics_frame
	for s: Ship in [police, raider, a, b]:
		_ai(s).join_group(1000 + s.net_id)
	var engaged := await _wait(func() -> bool:
		return _ai(police)._target == raider and _ai(raider)._target == police, 10.0)
	await get_tree().create_timer(2.0).timeout
	_expect(engaged, "C1 hostile factions engage each other")
	_expect(_ai(a)._target == null and _ai(b)._target == null and _ai(a)._contacts.is_empty(), "C1 neutral factions do not")
	await _end(inst)


# C2 / C3: a CTU patrol flanks, then attacks one target together.
func _check_patrol() -> void:
	var inst := _instance(&"zz_cmd/patrol")
	var ships: Array = [
		_ship(inst, "civic_grand_tourer", "civic_grand_tourer_a", CTU, Vector3(0, 0, 0)),
		_ship(inst, "civic_roadster", "civic_roadster_a", CTU, Vector3(60, 0, 0)),
		_ship(inst, "civic_roadster", "civic_roadster_a", CTU, Vector3(-60, 0, 0))]
	var near := _raider(inst, Vector3(0, 0, -750))
	var far := _raider(inst, Vector3(0, 0, -3500))   # out of detection range
	var goals := {}
	inst.bus.request_tactical_move.connect(func(ids: Array, d: Vector3, _q: String) -> void:
		for id in ids:
			goals[id] = d)
	var c := Commander.create(inst, CTU, ContentRegistry.get_doctrine(&"ctu_patrol"), ships)
	var flanking := await _wait(func() -> bool: return c.phase != null and goals.size() == 3, 10.0)
	var flank_ok := flanking and c.phase.id == &"approach" and (goals[ships[0].net_id] as Vector3).distance_to(goals[ships[1].net_id]) > 250.0
	_expect(flank_ok, "C3 flank: the screen goes to another side than the striker (%s)" % [goals.values()])
	_expect(not c.contacts.has(far.net_id), "C2 a ship that no member detects is unknown to the commander")
	var together := await _wait(func() -> bool:
		return ships.all(func(s: Ship) -> bool: return _ai(s)._current_state == AIController.State.TACTICAL_ATTACK and _ai(s)._tactical_target == near))
	_expect(together and c.phase != null and c.phase.id == &"strike", "C2 the patrol group attacks one target together")
	var lost: Array = []
	inst.bus.group_withdrew.connect(func(_g: int, ids: Array) -> void: lost.append_array(ids))
	var lead_id: int = ships[0].net_id
	ships[1].queue_free()
	ships[2].queue_free()
	var gone := await _wait(func() -> bool: return lost.has(lead_id), 90.0)
	_expect(gone, "C3 retreat: past the losses limit the group withdraws by thrust and leaves")
	var cid := c.get_instance_id()
	_expect(await _wait(func() -> bool: return not is_instance_id_valid(cid), 5.0), "C2 the commander is removed with its group")
	await _end(inst)


# C3: a CTU convoy: the escort forms up, the escorted ships leave, the escort attacks.
func _check_convoy() -> void:
	var inst := _instance(&"zz_cmd/convoy")
	var hauler := _ship(inst, "civic_shuttle", "civic_shuttle_a", CTU, Vector3(0, 0, 0))
	var escort := _ship(inst, "civic_grand_tourer", "civic_grand_tourer_a", CTU, Vector3(150, 0, 100))
	var raider := _raider(inst, Vector3(0, 0, -780))
	var formed: Array = []
	var withdrew: Array = []
	inst.bus.request_formation_destination.connect(func(id: int, _d: Vector3, _f: Vector3) -> void: formed.append(id))
	inst.bus.group_withdrew.connect(func(_g: int, ids: Array) -> void: withdrew.append_array(ids))
	var c := Commander.create(inst, CTU, ContentRegistry.get_doctrine(&"ctu_convoy"), [hauler, escort])
	var escort_id := escort.net_id
	var escorting := await _wait(func() -> bool: return formed.has(escort.net_id), 10.0)
	_expect(escorting and c.tactic != null and c.tactic.id == &"escort" and not formed.has(hauler.net_id), "C3 escort: the escort forms up on the escorted ship")
	var hauler_id := hauler.net_id
	var start := hauler.global_position
	var away := await _wait(func() -> bool:
		return is_instance_valid(hauler) and hauler.global_position.distance_to(start) > 500.0 \
			and hauler.global_position.distance_to(raider.global_position) > start.distance_to(raider.global_position), 40.0)
	_expect(away, "C3 withdraw: the escorted ship flies away from the raider")
	_expect(await _wait(func() -> bool: return withdrew.has(hauler_id), 90.0) and not withdrew.has(escort_id),
		"C3 the escorted ship leaves the location, the escort stays")
	await _end(inst)


# The Steppe Horde doctrine against a player-faction ship: bait, run, flank strike, leave.
func _check_horde() -> void:
	var def := LocationDirectory.get_definition(&"test_hub/horde_1")
	var entries: Array = LocationSpawner.traffic_of(def) if def != null else []
	var f := ContentRegistry.get_faction("steppe_horde")
	_expect(entries.size() == 1 and entries[0].faction == &"steppe_horde" and int(entries[0].count) == 6
		and entries[0].ships.size() == 6 and f.doctrines.get(String(entries[0].traffic_type), "") == "steppe_horde",
		"H the test location has one Horde group of 6 with a doctrine")

	var inst := _instance(&"zz_cmd/horde")
	var ships: Array = []
	for i in 5:
		var cls := "civic_roadster" if i < 3 else "civic_grand_tourer"
		ships.append(_ship(inst, cls, cls + "_a", "steppe_horde", Vector3(i * 80 - 160, 0, 0), entries[0].ai_profile))
	var screen: Array = ships.slice(0, 3)
	var striker: Ship = ships[3]
	var target := _ship(inst, "civic_roadster", "civic_roadster_a", Session.local_record().faction, Vector3(0, 0, -900))
	var goals := {}   # ship_id → every move goal
	inst.bus.request_tactical_move.connect(func(ids: Array, d: Vector3, _q: String) -> void:
		for id in ids:
			goals.get_or_add(id, []).append(d))
	var c := Commander.create(inst, "steppe_horde", ContentRegistry.get_doctrine(&"steppe_horde"), ships)
	var attacks := func(list: Array) -> bool:
		return list.all(func(s: Ship) -> bool: return _ai(s)._current_state == AIController.State.TACTICAL_ATTACK and _ai(s)._tactical_target == target)
	var baiting := await _wait(func() -> bool: return attacks.call(screen) and (goals.get(striker.net_id, []) as Array).size() >= 3, 15.0)
	var got: Array = goals.get(striker.net_id, [])
	_expect(baiting and c.tactic.id == &"feint" and c.phase.id == &"bait", "H bait: the screen attacks the player-faction ship")
	_expect(baiting and absf((got[-1] as Vector3).distance_to(c.focus_pos()) - 1100.0) < 250.0 and (got[0] as Vector3).distance_to(got[-1]) > 200.0,
		"H bait: the striker circles at distance and does not stop")
	goals.clear()
	var running := await _wait(func() -> bool: return c.phase != null and c.phase.id == &"run" and goals.has(striker.net_id) and goals.has(screen[0].net_id), 20.0)
	var flee_ok := false
	var flank_ok := false
	if running:
		var t := c.focus_pos()
		var flee: Vector3 = goals[screen[0].net_id][-1] - t
		var flank: Vector3 = goals[striker.net_id][-1] - t
		flee_ok = flee.length() > 1700.0
		flank_ok = absf(rad_to_deg(flee.angle_to(flank)) - 90.0) < 20.0
	_expect(flee_ok, "H feigned retreat: the screen flies far from the target")
	_expect(flank_ok, "H feigned retreat: the striker goes to the flank of the retreat line")
	var struck := await _wait(func() -> bool: return c.phase != null and c.phase.id == &"strike" and attacks.call(screen + [striker]), 20.0)
	_expect(struck, "H strike: all ships attack")
	var lost: Array = []
	inst.bus.group_withdrew.connect(func(_g: int, ids: Array) -> void: lost.append_array(ids))
	var last: int = ships[0].net_id
	for i in [1, 2, 4]:   # ships[3] is the flagship: without it the group scatters (system-pilots.md §7)
		ships[i].queue_free()
	_expect(await _wait(func() -> bool: return lost.has(last), 90.0), "H the fight turns: the group leaves by thrust")
	await _end(inst)


# The Draugr Raiders doctrine: screen attacks, strikers run up, charge through, charge back, no retreat.
func _check_draugr() -> void:
	var def := LocationDirectory.get_definition(&"test_hub/draugr_1")
	var entries: Array = LocationSpawner.traffic_of(def) if def != null else []
	var f := ContentRegistry.get_faction("draugr_raiders")
	var doctrine: Doctrine = ContentRegistry.get_doctrine(&"draugr_raiders")
	_expect(entries.size() == 1 and entries[0].faction == &"draugr_raiders" and int(entries[0].count) == 7
		and entries[0].ships.size() == 7 and f.doctrines.get(String(entries[0].traffic_type), "") == "draugr_raiders",
		"D the test location has one Draugr group of 7 with a doctrine")
	_expect(doctrine.retreat == null, "D the doctrine has no retreat condition")

	var inst := _instance(&"zz_cmd/draugr")
	var ships: Array = []
	for i in 5:
		var cls := "civic_roadster" if i < 3 else "civic_grand_tourer"
		ships.append(_ship(inst, cls, cls + "_a", "draugr_raiders", Vector3(i * 80 - 160, 0, 0), entries[0].ai_profile))
	var screen: Array = ships.slice(0, 3)
	var striker: Ship = ships[3]
	var target := _ship(inst, "civic_roadster", "civic_roadster_a", Session.local_record().faction, Vector3(0, 0, -900))
	# Test-only: no ship contact. A charge hits its target; the contact correction of the solver is
	# more than the step bound of PhysicsMotionCheck.
	for s: Ship in ships + [target]:
		s.collision_mask = 0
	var c := Commander.create(inst, "draugr_raiders", doctrine, ships)
	var attacking := await _wait(func() -> bool:
		return screen.all(func(s: Ship) -> bool: return _ai(s)._current_state == AIController.State.TACTICAL_ATTACK), 10.0)
	_expect(attacking and c.phase.id == &"run_up" and striker.get_node("AIPilot").has_tactical_order(),
		"D run up: the screen attacks, the striker takes distance")
	var charging := await _wait(func() -> bool: return c.phase != null and c.phase.id == &"charge" and not c.charges.is_empty(), 15.0)
	_expect(charging, "D charge starts")
	if not charging:
		await _end(inst)
		return
	var first: Vector3 = c.charges[&"striker"]
	var side := (first - c.focus_pos()).normalized()
	_expect((striker.global_position - target.global_position).dot(side) < 0.0, "D the charge point is past the target")
	var seen := {"fired": false, "near": INF, "moved": false}
	var passed := await _wait(func() -> bool:
		seen.fired = seen.fired or striker.input_fire[0]
		seen.near = minf(seen.near, striker.global_position.distance_to(target.global_position))
		if c.charges.has(&"striker") and c.charges[&"striker"] != first:
			return true
		return false, 40.0)
	_expect(seen.near < 250.0, "D the striker flies through the target (nearest %.0f m)" % seen.near)
	_expect(seen.fired, "D the striker fires while it charges")
	_expect(passed and c.phase.id == &"charge" and (c.charges[&"striker"] - c.focus_pos()).dot(side) < 0.0,
		"D it turns and charges back")
	for i in [1, 2, 4]:
		ships[i].queue_free()
	await get_tree().create_timer(3.0).timeout
	_expect(not c.retreating and c.members().size() == 2, "D no retreat after 60 % losses")
	await _end(inst)


# C4: a raid travels from a source system, arrives, fights, loses, and returns.
func _check_raid() -> void:
	var raid := Doctrine.new()
	raid.raid_ships = [{ "ship_class": "civic_roadster", "variant": "civic_roadster_a", "count": 3 }]
	raid.raid_chance = 1.0
	raid.raid_duration_s = 4.0
	ContentRegistry.doctrines["test_raid"] = raid
	ContentRegistry.get_faction(CTU).doctrines["raid"] = "test_raid"
	var director := RaidDirector.new()
	director.config = director.config.duplicate()
	director.config.think_s = 1.0e9   # planned by hand below
	director.config.raid_travel_s = 3.0
	add_child(director)

	var target := &""
	var from := &""
	var seed := StarField.get_galaxy_seed()
	var n := 0
	for star: SFStarRecord in StarField.get_destinations():
		n += 1
		if n > 400:
			break
		if SiteGenerator.is_populated(String(star.system_id), seed, String(star.star_type)):
			continue
		if not director.is_unsecured(star.system_id, CTU) or LocationDirectory.arrival_of(star.system_id) == &"":
			continue
		from = director.source_for(CTU, star.system_id)
		if from != &"":
			target = star.system_id
			break
	_expect(target != &"" and from != &"" and director.controls(CTU, from) and not director.controls(CTU, target),
		"C4 an unsecured system %s has a source %s that the faction controls" % [target, from])
	if target == &"":
		return
	var location := LocationDirectory.arrival_of(target)
	director.plan([location])
	director.plan([location])
	_expect(director.records.size() == 1 and director.records[0].from == from and director.records[0].task == &"travel",
		"C4 one raid record, capped at %d per system" % director.config.raid_cap_per_system)
	var r: Dictionary = director.records[0]

	var inst := LocationInstance.create(self, LocationDirectory.get_definition(location), LocationDirectory.config())
	inst.set_state(LocationInstance.State.ACTIVE)
	var rec := Session.local_record()
	await get_tree().create_timer(1.0).timeout
	rec.bus = null   # with no player ship, Session puts the local record on the first bus
	_expect(inst.registry.query(&"ship").is_empty(), "C4 no ships during travel")
	await _wait(func() -> bool: return r.task == &"raid", 10.0)
	await get_tree().create_timer(0.5).timeout
	_expect(r.task == &"raid" and inst.registry.query(&"ship").is_empty(),
		"C4 no ships while no player is there (task %s, ships %d)" % [r.task, inst.registry.query(&"ship").size()])
	rec.bus = inst.bus
	var arrived := await _wait(func() -> bool: return r.commander != null and inst.registry.query(&"ship").size() == 3, 5.0)
	_expect(arrived, "C4 the raid group arrives in the player's location")
	if arrived:
		await get_tree().physics_frame
		var victim: Ship = inst.registry.query(&"ship")[0]
		inst.bus.ship_destroyed.emit(victim, victim.global_position, victim.faction, "")
		victim.queue_free()
		_expect(r.ships.size() == 2, "C4 a loss is written back to the record")
		_expect(await _wait(func() -> bool: return r.task == &"return", 10.0), "C4 the raid ends and returns")
		_expect(await _wait(func() -> bool: return director.records.is_empty(), 120.0), "C4 the group leaves and its record is removed")
	rec.bus = null
	await _end(inst)
	director.queue_free()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	_log("%s: %s" % ["PASS" if ok else "FAIL", what])


func _log(s: String) -> void:
	print("[CommanderCheck] " + s)
