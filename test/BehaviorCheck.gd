extends Node3D

## Jamming, cargo demand and the Corsair / Maelstrom / Rust doctrines (system-jamming.md §7,
## system-cargo_demand.md §5, system-ai_commander.md §12). Headless, prints [BehaviorCheck], quits 0 on PASS.
## Godot --headless --path . res://test/BehaviorCheck.tscn [-- --only jam|demand|corsair|maelstrom|rust]
## Physics-only proof: Godot --headless --path . res://test/PhysicsMotionCheck.tscn -- --target res://test/BehaviorCheck.tscn --max-sec 600
## Test-only: ship contact is off (collision_mask 0), as in CommanderCheck; hulls are raised so nobody dies early.

const CORSAIR := "corsair_fleet"
const MAELSTROM := "maelstrom_syndicate"
const RUST := "rust_warlords"

var _fail := 0
var _factory: ShipFactory
var _bus: LocationEventBus
var _enc: TradeEncounters
var _isvc: InteractionService
var _router: RequestRouter
var _prec: PlayerRecord
var _demanded: Array = []   # [ship, goods]
var _resolved: Array = []   # [ship, result]


func _ready() -> void:
	Session.discovery.set_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if get_tree().current_scene != self:   # wrapped (PhysicsMotionCheck): this Node3D is the instance root
		var reg := EntityRegistry.new()
		reg.name = "EntityRegistry"
		set_meta(EntityRegistry.INSTANCE_META, reg)
		add_child(reg)
		LocationInstance.install_services(self, reg, 0.0)
		get_tree().current_scene.set_meta(EntityRegistry.INSTANCE_META, reg)   # the shown instance, for the mirror
		await get_tree().physics_frame
	_bus = LocationEventBus.of(self)
	await get_tree().physics_frame
	_enc = get_tree().root.find_children("*", "TradeEncounters", true, false).front() as TradeEncounters
	_isvc = get_tree().root.find_children("*", "InteractionService", true, false).front() as InteractionService
	_router = Session.find_children("*", "RequestRouter", true, false)[0]
	_prec = Session.local_record()
	_factory = ShipFactory.new()
	add_child(_factory)
	_bus.interaction_offered.connect(func(s: Node, _g: int, _f: String, _id: StringName, terms: Dictionary, _t: float) -> void: _demanded.append([s, terms]))
	_bus.interaction_resolved.connect(func(s: Node, _g: int, _id: StringName, r: StringName) -> void: _resolved.append([s, r]))
	var args := OS.get_cmdline_user_args()
	var only := String(args[args.find("--only") + 1]) if args.has("--only") else ""
	for part: String in ["jam", "demand", "corsair", "maelstrom", "rust"]:
		if only == "" or only == part:
			await call("_check_" + part)
			await _clear()
	_log("RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


# ─── Helpers ─────────────────────────────────────────────────────────────────

func _ship(cls: String, faction: String, pos: Vector3, loadout := {}, profile := "warband", ai := true) -> Ship:
	var s := _factory.spawn_ship(cls, cls + "_a", pos, faction, false, loadout, profile, self) as Ship
	s.collision_mask = 0
	await get_tree().physics_frame
	await get_tree().physics_frame
	s.hull_max *= 50.0
	s.hull_hp = s.hull_max
	if not ai:
		for c in s.get_children():
			if c is AIController or c is AIPilot:
				c.process_mode = Node.PROCESS_MODE_DISABLED
		s.input_fire.fill(false)
		s.input_forward = 0.0   # the AI may have written inputs before it was stopped
		s.input_strafe = 0.0
		s.input_aim_target = s.global_position + s.get_heading() * 1000.0
	return s


## A ship the local player owns, AI off, at `pos`.
func _player_ship(pos: Vector3, cargo := {}, cls := "civic_roadster") -> Ship:
	var s := await _ship(cls, _prec.faction, pos, {}, "default", false)
	_prec.owned[s.net_id] = true
	s.owner_peer = _prec.peer_id
	s.set_cargo(cargo)
	return s


func _ai(s: Ship) -> AIController:
	return s.get_node("AIController") as AIController


func _wait(cond: Callable, sec: float) -> bool:
	for i in int(sec * Engine.physics_ticks_per_second):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _clear() -> void:
	for n in get_children():
		if n is Ship or n is Commander or n is SiteBody:
			n.queue_free()
	_isvc.open.clear()
	_isvc._remembered.clear()
	_demanded.clear()
	_resolved.clear()
	await _frames(3)


func _result_of(s: Ship) -> StringName:
	for r: Array in _resolved:
		if r[0] == s:
			return r[1]
	return &""


func _loot_bodies() -> Array:
	return get_children().filter(func(n: Node) -> bool:
		return n is SiteBody and not n.is_queued_for_deletion() and ((n as SiteBody).look.get("loot", {}) as Dictionary).has("good"))


# ─── Jamming ─────────────────────────────────────────────────────────────────

func _check_jam() -> void:
	var jam := await _ship("maelstrom_overclock", MAELSTROM, Vector3.ZERO, {}, "warband", false)
	var small := await _ship("maelstrom_gridrunner", MAELSTROM, Vector3(0, 0, 400), {}, "warband", false)
	var friend := await _ship("maelstrom_spark", MAELSTROM, Vector3(500, 0, 0), {}, "warband", false)
	var victim := await _ship("civic_roadster", "civic_transit_union", Vector3(1000, 0, 0), {}, "patrol", false)
	var far := await _ship("civic_roadster", "civic_transit_union", Vector3(5000, 0, 0), {}, "patrol", false)
	var counter := await _ship("civic_roadster", "civic_transit_union", Vector3(-1000, 0, 0),
		{"modules": {"spine_sensor": "sensor_suite-small"}}, "patrol", false)
	_expect(jam.jammer_level == 2 and small.jammer_level == 1 and not jam.jammer_on and counter.counter_level == 1,
		"J data: medium jammer level 2, small level 1, off at spawn, sensor suite counter 1")
	_bus.request_jammer_toggle.emit(jam.net_id)
	_bus.request_jammer_toggle.emit(small.net_id)
	await _frames(30)
	_expect(jam.jammer_on and victim.jammed_level == 2, "J1/J2 a hostile ship inside the radius is jammed at the highest level (%d)" % victim.jammed_level)
	_expect(friend.jammed_level == 0 and far.jammed_level == 0, "J friendly ships and ships outside the radius are not jammed")
	_expect(counter.jammed_level == 1, "J3 a counter module lowers the level (%d)" % counter.jammed_level)
	_expect(not victim.has_lock() and counter.has_lock(), "J2 level 2 takes the target lock, level 1 does not")
	jam.disrupt(&"sensors", 1.0)
	await _frames(30)
	_expect(victim.jammed_level == 1, "J disrupted sensors stop a jammer (level %d from the small one)" % victim.jammed_level)
	small.power_current = 0.0
	small.power_regen = 0.0
	await _frames(30)
	_expect(not small.jammer_on and victim.jammed_level == 0, "J no power switches a jammer off")

	# Level 3 and 4: a capital jammer (large slot rule not checked at spawn; test fit).
	var big := await _ship("maelstrom_overclock", MAELSTROM, Vector3(0, 0, -3000), {"modules": {"head_sensor": "jammer-capital"}}, "warband", false)
	var mine := await _player_ship(Vector3(1500, 0, -3000))
	_bus.request_jammer_toggle.emit(big.net_id)
	await _frames(30)
	_expect(mine.jammed_level == 4, "J level 4 from a capital jammer (%d)" % mine.jammed_level)
	var moves: Array = []
	var cb := func(ids: Array, _d: Vector3, _q: String) -> void: moves.append_array(ids)
	_bus.request_tactical_move.connect(cb)
	_router.server_route(_prec.peer_id, &"request_tactical_move", [[mine.net_id], Vector3(0, 0, 9000), "replace"])
	_bus.request_tactical_move.disconnect(cb)
	_expect(not moves.has(mine.net_id), "J3 a fleet order does not reach a ship jammed at level 3")
	var interrupted := {"why": ""}
	_bus.warp_interrupted.connect(func(s: Node, why: String) -> void:
		if s == mine:
			interrupted.why = why, CONNECT_ONE_SHOT)
	var drive := mine.get_node_or_null("WarpDrive") as WarpDrive
	if drive != null:
		drive.begin_charge(5.0)
		await _frames(3)
	_expect(drive != null and not drive.is_warp_active() and interrupted.why == "jammed", "J4 a warp charge is interrupted (%s)" % interrupted.why)
	_bus.request_jammer_toggle.emit(big.net_id)
	await _frames(30)
	_expect(mine.jammed_level == 0, "J jammer off: the level returns to 0")


# ─── Ship interactions with the cargo_demand data (the service, without a commander) ──

func _demand(group_ships: Array, target: Ship) -> void:
	_bus.request_interaction.emit(4242, group_ships.map(func(s: Ship) -> int: return s.net_id), target.net_id, CORSAIR, &"cargo_demand")


func _answer(ship: Ship, choice: Variant, peer := -1) -> void:
	_router.server_route(_prec.peer_id if peer < 0 else peer, &"request_answer_interaction", [ship.net_id, choice])


func _check_demand() -> void:
	var def := ContentRegistry.get_interaction(&"cargo_demand")
	var a := await _ship("corsair_cutter", CORSAIR, Vector3.ZERO, {}, "boarder", false)
	var b := await _ship("corsair_skiff", CORSAIR, Vector3(60, 0, 0), {}, "boarder", false)
	var me := await _player_ship(Vector3(0, 0, -700))
	_demand([a, b], me)
	_expect(_result_of(me) == &"no_terms" and _demanded.is_empty(), "D no demand without cargo (no_terms)")
	_resolved.clear()
	me.set_cargo({"iron": 20, "circuit_boards": 10})
	var goods := TermsCargoShare.goods_for(me.cargo, 0.5)
	_expect(goods.keys()[0] == "circuit_boards", "D the most valuable goods are asked first (%s)" % [goods])
	_demand([a, b], me)
	_expect(_demanded.size() == 1 and _demanded[0][1].get("goods", {}) == goods and _isvc.open.has(me.net_id),
		"D a player ship with cargo gets the offer with the terms (%s)" % [goods])
	_expect(def.terms.lines(_demanded[0][1]).size() == goods.size(), "D the terms give one panel line per good")
	_answer(me, &"pay", 99)
	_answer(me, true)
	_answer(me, &"no_such_choice")
	_expect(_isvc.open.has(me.net_id) and _resolved.is_empty(), "D another player, a bad shape and an unknown choice cannot answer")
	var before := me.cargo.duplicate()
	_answer(me, "pay")
	await _frames(2)
	var dropped := _loot_bodies()
	var ok_units := goods.keys().all(func(k: String) -> bool: return int(before[k]) - int(me.cargo.get(k, 0)) == int(goods[k]))
	_expect(_result_of(me) == &"paid" and ok_units and dropped.size() == goods.size(), "D jettison: the asked units leave the hold as %d flotsam" % dropped.size())
	var behind := func(d: SiteBody) -> bool:
		return int(d.look.get("dropped_by", 0)) == me.net_id and d.global_position.distance_to(me.global_position) > 30.0
	_expect(dropped.all(behind), "D the drops lie behind the ship and are marked as its own")
	await _frames(20)
	_expect(_loot_bodies().size() == dropped.size(), "D the dropping ship does not take its drops back")
	_resolved.clear()
	_demanded.clear()
	_demand([a, b], me)
	_expect(_result_of(me) == &"paid" and _demanded.is_empty(), "D remembered result: no second demand from a player who paid here")

	_isvc._remembered.clear()
	def.timeout_sec = 0.5
	for c: Array in [["refuse", &"refused"], ["timeout", &"timeout"], ["shot", &"shot"], ["warp", &"warp"]]:
		_resolved.clear()
		_demand([a, b], me)
		match c[0]:
			"refuse":
				_answer(me, &"refuse")
			"shot":
				_bus.ship_damaged.emit(a, me, 5.0)
			"warp":
				_bus.warp_charge_started.emit(me, 5.0, false)
		await _wait(func() -> bool: return _result_of(me) != &"", 2.0)
		_expect(_result_of(me) == c[1], "D %s ends the interaction as %s (%s)" % [c[0], c[1], _result_of(me)])
	def.timeout_sec = 20.0
	_resolved.clear()
	_demand([a, b], me)
	me.set_cargo({})
	_answer(me, &"pay")
	_expect(_result_of(me) == &"refused", "D fail result: dropping less than asked does not count")

	# AI traders: the strength rule picks pay against a stronger group, refuse against a weaker one.
	var trader := await _ship("civic_shuttle", "civic_transit_union", Vector3(3000, 0, 0), {}, "trader", false)
	trader.set_meta(&"cargo_drop", "cargo_drop")
	trader.hull_hp = 1.0
	trader.shield_hp = 0.0
	_resolved.clear()
	_demand([a, b], trader)
	await _frames(3)
	_expect(_result_of(trader) == &"paid" and not trader.has_meta(&"cargo_drop"), "D a weak AI trader gives in and drops its cargo")
	var strong := await _ship("civic_shuttle", "civic_transit_union", Vector3(-3000, 0, 0), {}, "trader", false)
	strong.set_meta(&"cargo_drop", "cargo_drop")
	_resolved.clear()
	_demand([a], strong)
	_expect(_result_of(strong) == &"refused" and strong.has_meta(&"cargo_drop"), "D a strong AI trader refuses")


# ─── Corsair Fleet: demand, disable with EMP, second demand, collect, leave ──

func _phase_is(c: Commander, id: StringName) -> bool:
	return is_instance_valid(c) and c.phase != null and c.phase.id == id


func _check_corsair() -> void:
	var ships: Array = [
		await _ship("corsair_cutter", CORSAIR, Vector3(0, 0, 0), {}, "boarder"),
		await _ship("corsair_sloop", CORSAIR, Vector3(80, 0, 0), {}, "boarder"),
		await _ship("corsair_skiff", CORSAIR, Vector3(-80, 0, 0), {}, "boarder")]
	var me := await _player_ship(Vector3(0, 0, -900), {"circuit_boards": 6, "iron": 10})
	me.hull_max = 100000.0
	me.hull_hp = me.hull_max
	var withdrew: Array = []
	_bus.group_withdrew.connect(func(_g: int, ids: Array) -> void: withdrew.append_array(ids))
	var c := Commander.create(self, CORSAIR, ContentRegistry.get_doctrine(&"corsair_fleet"), ships)
	var demanded := await _wait(func() -> bool: return not _demanded.is_empty(), 10.0)
	_expect(demanded and c.tactic != null and c.tactic.id == &"shakedown" and _phase_is(c, &"demand"), "C a target with cargo gets a demand first")
	var fired := [false]
	for i in 3 * Engine.physics_ticks_per_second:
		fired[0] = fired[0] or ships.any(func(s: Ship) -> bool: return s.input_fire.has(true))
		await get_tree().physics_frame
	_expect(not fired[0], "C the group holds fire while the demand runs")
	_answer(me, &"refuse")
	var disabling := await _wait(func() -> bool: return _phase_is(c, &"disable"), 3.0)
	_expect(disabling and ships.all(func(s: Ship) -> bool: return _ai(s)._fire_groups == [1]), "C refused: the group attacks with fire group 2 (EMP) only")
	var hull := me.hull_hp
	var disabled := await _wait(func() -> bool: return me.systems.state(&"engines") == SystemDisruption.DISABLED, 60.0)
	_expect(disabled, "C the EMP guns disable the target's engines")
	_expect(me.hull_hp >= hull - 1.0, "C EMP only: the hull is not hurt while disabling (%.0f to %.0f)" % [hull, me.hull_hp])
	_demanded.clear()
	var again := await _wait(func() -> bool: return _phase_is(c, &"ultimatum") and not _demanded.is_empty(), 5.0)
	_expect(again, "C a disabled target gets a second demand")
	_answer(me, &"pay")
	var collecting := await _wait(func() -> bool: return _phase_is(c, &"collect"), 4.0)
	_expect(collecting, "C paid: the group collects")
	var took := await _wait(func() -> bool: return ships.any(func(s: Ship) -> bool: return is_instance_valid(s) and not s.cargo.is_empty()), 40.0)
	_expect(took, "C a Corsair ship picks the jettisoned cargo up")
	var ids := ships.map(func(s: Ship) -> int: return s.net_id)
	var left := await _wait(func() -> bool: return ids.all(func(id: int) -> bool: return withdrew.has(id)), 120.0)
	_expect(left, "C then the group withdraws and leaves by thrust")


# ─── Maelstrom Syndicate: lurk unseen with jammers, spring the trap ─────────

func _check_maelstrom() -> void:
	var ships: Array = [
		await _ship("maelstrom_gridrunner", MAELSTROM, Vector3(0, 0, 0)),
		await _ship("maelstrom_overclock", MAELSTROM, Vector3(100, 0, 0)),
		await _ship("maelstrom_spark", MAELSTROM, Vector3(-100, 0, 0))]
	var c := Commander.create(self, MAELSTROM, ContentRegistry.get_doctrine(&"maelstrom_syndicate"), ships)
	var lurking := await _wait(func() -> bool: return c.phase != null and c.phase.id == &"lurk" and ships[0].jammer_on and ships[1].jammer_on, 5.0)
	_expect(lurking, "M lurk: the group waits with its jammers on")
	var start := ships.map(func(s: Ship) -> Vector3: return s.global_position)
	var me := await _player_ship(Vector3(0, 0, -2600))
	await _frames(120)
	_expect(c.phase.id == &"lurk" and me.jammed_level == 2 and not me.has_lock(), "M a target in the jam radius is jammed at level 2 before the trap closes (%d)" % me.jammed_level)
	var still := range(ships.size()).all(func(i: int) -> bool: return (ships[i] as Ship).global_position.distance_to(start[i]) < 80.0)
	_expect(still and ships.all(func(s: Ship) -> bool: return _ai(s)._current_state == AIController.State.IDLE), "M the lurking ships hold where they are and do not attack")
	var bait := await _player_ship(Vector3(0, 0, -900))
	var sprung := await _wait(func() -> bool:
		return c.phase != null and c.phase.id == &"spring" and ships.all(func(s: Ship) -> bool:
			return _ai(s)._current_state == AIController.State.TACTICAL_ATTACK), 10.0)
	_expect(sprung, "M a target within 1200 m springs the trap: all attack")
	_expect(bait.jammed_level == 2 and ships[1].jammer_on, "M the jammers stay on in the attack")


# ─── Rust Warlords: swarm with guns, grapples and tractor; strip the wreck ──

func _check_rust() -> void:
	var ships: Array = [
		await _ship("rust_scrapper", RUST, Vector3(0, 0, 0), {}, "boarder"),
		await _ship("rust_war_rig", RUST, Vector3(120, 0, 0), {}, "boarder"),
		await _ship("rust_crusher", RUST, Vector3(-120, 0, 0), {}, "boarder")]
	var me := await _player_ship(Vector3(0, 0, -700), {"iron": 20}, "civic_grand_tourer")   # a bigger hull to hook
	me.hull_max = 100000.0
	me.hull_hp = me.hull_max
	me.shield_regen_rate = 0.0   # test-only: the guns take the shield down in time
	var tools := {}
	_bus.tether_attached.connect(func(s: Node, _hp: String, body: Node, _a: Vector3, _p: Vector3, source_id: String) -> void:
		if body == me:
			tools["tractor" if TetherService.is_tractor(source_id) else "grapple"] = s)
	var c := Commander.create(self, RUST, ContentRegistry.get_doctrine(&"rust_warlords"), ships)
	var swarming := await _wait(func() -> bool:
		return c.phase != null and c.phase.id == &"swarm" and ships.all(func(s: Ship) -> bool:
			return _ai(s)._current_state == AIController.State.TACTICAL_ATTACK and _ai(s)._fire_groups == [0, 1]), 10.0)
	_expect(swarming, "R swarm: all attack with guns and grapples (fire groups 1 and 2)")
	_expect(await _wait(func() -> bool: return tools.has("tractor"), 40.0), "R the Crusher locks its tractor beam on the target")
	_expect(await _wait(func() -> bool: return tools.has("grapple"), 60.0), "R a grapple hooks the target once its shield is down")
	_bus.ship_destroyed.emit(me, me.global_position, me.faction, "")   # as DamageResolver does on a kill
	me.queue_free()
	var stripping := await _wait(func() -> bool: return c.phase != null and c.phase.id == &"strip", 5.0)
	_expect(stripping and c.has_kill, "R the target is destroyed: the group stays to strip the wreck")
	var took := await _wait(func() -> bool: return ships.any(func(s: Ship) -> bool: return not s.cargo.is_empty()), 30.0)
	_expect(took, "R a Rust ship takes the cargo the wreck dropped")
	var at := c.kill_pos
	await _wait(func() -> bool: return false, 5.0)
	_expect(c.phase != null and c.phase.id == &"strip" and ships.all(func(s: Ship) -> bool: return s.global_position.distance_to(at) < 600.0),
		"R the ships stay at the wreck")


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	_log("%s: %s" % ["PASS" if ok else "FAIL", what])


func _log(s: String) -> void:
	print("[BehaviorCheck] " + s)
