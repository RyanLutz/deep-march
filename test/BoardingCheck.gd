extends Node3D

## Crew and boarding (system-crew/system-crew_and_boarding.md §8). Headless, prints [BoardingCheck], quits 0 on PASS.
## Godot --headless --path . res://test/BoardingCheck.tscn
## Test-only: ship contact is off (collision_mask 0); the grapple link is announced on the bus (tether_attached)
## instead of flown, except in the AI part; the fight round is 0.1 s (BoardingConfig in memory) to run fast.

const KEY := "test/crew"
const KEY_NO_HAB := "test/crew_no_hab"
const RUST := "rust_warlords"
const HP := "test_grapple"

var _fail := 0
var _factory: ShipFactory
var _bus: LocationEventBus
var _board: BoardingService
var _prec: PlayerRecord
var _results: Array = []    # economy_result [kind, ok, reason, info]
var _ended: Array = []      # [ship, target, result]
var _offered: Array = []    # [ship, terms]
var _captured: Array = []   # [ship, by]
var _destroyed: Array = []   # [ship, death_cause]


func _ready() -> void:
	Session.discovery.set_process(false)
	await _frames(2)
	_bus = LocationEventBus.of(self)
	await _frames(1)
	_board = get_node("BoardingService") as BoardingService
	_prec = Session.local_record()
	_factory = ShipFactory.new()
	add_child(_factory)
	_board.round_sec = 0.1
	GameEventBus.economy_result.connect(func(kind: StringName, ok: bool, reason: String, info: Dictionary) -> void:
		_results.append([kind, ok, reason, info]))
	_bus.boarding_ended.connect(func(s: Node, t: Node, r: StringName) -> void: _ended.append([s, t, r]))
	_bus.interaction_offered.connect(func(s: Node, _g: int, _f: String, _id: StringName, terms: Dictionary, _t: float) -> void:
		_offered.append([s, terms]))
	_bus.ship_captured.connect(func(s: Node, by: Node, _f: String, _p: int) -> void: _captured.append([s, by]))
	_bus.ship_destroyed.connect(func(s: Node, _p: Vector3, _f: String, _t: String) -> void: _destroyed.append([EntityRegistry.id_of(s), String(s.get_meta(&"death_cause", ""))]))
	await _check_crew()
	await _check_hire()
	await _check_refusals()
	await _check_fights()
	await _check_choices()
	await _check_ai()
	_log("RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


# ─── Helpers ─────────────────────────────────────────────────────────────────

func _ship(cls: String, faction: String, pos: Vector3, ai := false, vel := Vector3.ZERO, player := false) -> Ship:
	var s := _factory.spawn_ship(cls, cls + "_a", pos, faction, player, {}, "boarder", self, 0, false, 0.0, vel) as Ship
	s.collision_mask = 0
	await _frames(2)
	s.hull_max *= 50.0
	s.hull_hp = s.hull_max
	s.shield_hp = 0.0
	s.shield_regen_rate = 0.0
	if not ai:
		for c in s.get_children():
			if c is AIController or c is AIPilot:
				c.process_mode = Node.PROCESS_MODE_DISABLED
		s.input_fire.fill(false)
		s.input_forward = 0.0
		s.input_strafe = 0.0
	return s


func _own(s: Ship) -> void:
	_prec.owned[s.net_id] = true
	s.owner_peer = _prec.peer_id
	s.faction = _prec.faction
	s.add_to_group("player_fleet")


func _link(a: Ship, t: Ship) -> void:
	_bus.tether_attached.emit(a, HP, t, Vector3.ZERO, t.global_position, "grapple_hook-small")


func _unlink(a: Ship) -> void:
	_bus.tether_ended.emit(a, HP, &"released")


func _last_end(s: Ship) -> StringName:
	for i in range(_ended.size() - 1, -1, -1):
		if _ended[i][0] == s:
			return _ended[i][2]
	return &""


func _ends_of(s: Ship) -> Array:
	return _ended.filter(func(e: Array) -> bool: return e[0] == s).map(func(e: Array) -> StringName: return e[2])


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
		if n is Ship or n is Commander:
			n.queue_free()
	_board.actions.clear()
	_board._links.clear()
	await _frames(3)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	_log("%s: %s" % ["PASS" if ok else "FAIL", what])


func _log(s: String) -> void:
	print("[BoardingCheck] " + s)


# ─── B1 crew ─────────────────────────────────────────────────────────────────

func _check_crew() -> void:
	_expect(Boarding.limits({}, &"fighter") == {"capacity": 2, "marines": 0, "required": 1}, "limits: fighter from the size table")
	_expect(Boarding.limits({"crew_capacity": 3, "marines": 2}, &"corvette") == {"capacity": 13, "marines": 2, "required": 7},
		"limits: part stats add quarters and marine berths")
	_expect(Boarding.limits({}, &"drone")["capacity"] == 0, "limits: a drone has no crew")
	var c := await _ship("rust_crusher", RUST, Vector3(0, 0, 0))
	_expect(c.crew_limits["marines"] == 6 and c.crew == {"sailors": 10, "marines": 6}, "Crusher: 6 marine berths from its prow, full crew %s" % c.crew)
	_expect(is_equal_approx(c.crew_factor(), 1.0), "crew factor 1 with a full crew")
	c.set_crew({"sailors": 1, "marines": 0})
	_expect(is_equal_approx(c.crew_factor(), 0.25 + 0.75 * 0.2), "crew factor with 1 of 5 required: %.2f" % c.crew_factor())
	c.set_crew({"sailors": 0, "marines": 0})
	_expect(c.is_derelict() and not c.system_on(&"engines") and not c.system_on(&"weapons") and c.system_on(&"sensors"),
		"0 crew: derelict, engines and weapons off, sensors on")
	c.set_crew({"sailors": 3, "marines": 1})
	_expect(not c.is_derelict() and c.system_on(&"engines"), "crew back aboard: engines on")
	var rec := ShipTransfer.capture(c, c)
	rec.erase("node")
	_expect(rec["crew"] == {"sailors": 3, "marines": 1}, "transfer record carries the crew")
	c.queue_free()
	await _frames(2)
	var r := ShipTransfer.rebuild(_factory, rec, self, Vector3(0, 0, 500), 0.0, Vector3.ZERO)
	await _frames(2)
	_expect(r.crew == {"sailors": 3, "marines": 1}, "rebuild restores the crew")
	rec.erase("crew")
	await _clear()
	var r2 := ShipTransfer.rebuild(_factory, rec, self, Vector3(0, 0, 500), 0.0, Vector3.ZERO)
	await _frames(2)
	_expect(r2.crew == {"sailors": 10, "marines": 6}, "a record without crew rebuilds full")
	await _clear()


# ─── B1 hire ─────────────────────────────────────────────────────────────────

func _station(key: String, third: StringName, pos: Vector3) -> void:
	var sdef := StationDefinition.new()
	sdef.id = StringName(key.replace("/", "_"))
	sdef.faction = &"independent"
	sdef.modules.assign([{"module_id": &"independent_core_hub", "cell": Vector3i.ZERO, "rotation": 0, "stage": 0},
			{"module_id": &"independent_dock_capital", "cell": Vector3i(0, 0, -5), "rotation": 0, "stage": 0},
			{"module_id": third, "cell": Vector3i(0, 0, 3), "rotation": 0, "stage": 0}])
	var st := Station.build(self, sdef, pos, key)
	st.station_key = key


func _hire(ship_id: int, kind: StringName, delta: int, why: String, key := KEY) -> void:
	_results.clear()
	GameEventBus.request_crew.emit(key, ship_id, kind, delta)
	var got: String = "(none)" if _results.is_empty() else (_results[-1][2] if not _results[-1][1] else "")
	_expect(got == why, "crew %s %+d: %s (got %s)" % [kind, delta, why if why != "" else "ok", got])


func _check_hire() -> void:
	var svc := get_node("DockingService") as DockingService
	_station(KEY, &"independent_habitat_drum", Vector3(3000, 0, 0))
	_station(KEY_NO_HAB, &"independent_market_hub", Vector3(-3000, 0, 0))
	await _frames(2)
	var s := await _ship("civic_shuttle", _prec.faction, Vector3(0, 0, 900))
	_own(s)
	var rec := ShipTransfer.capture(s, s)
	rec.erase("node")
	rec["crew"] = {"sailors": 2, "marines": 0}
	rec.merge({"owner_peer": _prec.peer_id, "station_key": KEY, "berth": 0, "leader_id": s.net_id, "seq": 1, "n": 1})
	svc._stored[KEY] = [rec]
	_prec.docked_at = KEY
	s.queue_free()
	var account := EconomyService.account_of(_prec.peer_id)
	Session.economy.open_wallet(account)
	Session.economy.wallets[account] = 300
	var id := int(rec["net_id"])
	_hire(id, &"sailors", 1, "")
	_expect(rec["crew"] == {"sailors": 3, "marines": 0} and Session.economy.balance(account) == 100, "hire: crew up, 200 CR paid")
	_hire(id, &"sailors", 1, "no_credits")
	Session.economy.wallets[account] = 5000
	_hire(id, &"sailors", 2, "full")
	_hire(id, &"marines", 1, "full")
	_hire(id, &"sailors", -4, "none")
	_hire(id, &"sailors", -1, "")
	_expect(rec["crew"]["sailors"] == 2 and Session.economy.balance(account) == 5000, "dismiss: crew down, nothing paid")
	_hire(id, &"cooks", 1, "bad_amount")
	_results.clear()
	GameEventBus.request_crew.emit(KEY, "x", &"sailors", 1)
	_expect(not _results.is_empty() and _results[-1][2] == "bad_request", "hire: bad shape refused")
	var other := rec.duplicate(true)
	other["net_id"] = id + 1000
	other["owner_peer"] = 999
	svc._stored[KEY].append(other)
	_hire(id + 1000, &"sailors", 1, "not_owner")
	rec["station_key"] = KEY_NO_HAB
	svc._stored[KEY_NO_HAB] = [rec]
	svc._stored[KEY] = []
	_prec.docked_at = KEY_NO_HAB
	_hire(id, &"sailors", 1, "no_service", KEY_NO_HAB)
	_prec.docked_at = KEY
	_hire(id, &"sailors", 1, "not_docked", KEY_NO_HAB)
	svc._stored.erase(KEY)
	svc._stored.erase(KEY_NO_HAB)
	_prec.docked_at = ""


# ─── B2 refusals ─────────────────────────────────────────────────────────────

func _check_refusals() -> void:
	var a := await _ship("rust_crusher", RUST, Vector3(0, 0, 0))
	var t := await _ship("civic_grand_tourer", _prec.faction, Vector3(0, 0, 150))
	_bus.request_board.emit(a.net_id, 1, 0)
	_expect(_last_end(a) == &"no_link", "no grapple attached: refused")
	_link(a, t)
	t.shield_hp = 50.0
	_bus.request_board.emit(a.net_id, 1, 0)
	_expect(_last_end(a) == &"shielded", "target shield up: refused")
	t.shield_hp = 0.0
	_bus.request_board.emit(a.net_id, 100, 0)
	_expect(_last_end(a) == &"bad_party", "party larger than the crew: refused")
	var fast := await _ship("civic_grand_tourer", _prec.faction, Vector3(400, 0, 150), false, Vector3(0, 0, 60))
	_unlink(a)
	_link(a, fast)
	_bus.request_board.emit(a.net_id, 1, 0)
	_expect(_last_end(a) == &"moving", "target engines work and it moves fast: refused")
	fast.systems.set_broken(&"engines", true)
	_bus.request_board.emit(a.net_id, 1, 0)
	_expect(_last_end(a) == &"won" or _board.actions.has(a.net_id), "a broken engine part allows boarding at speed")
	_board._end(a.net_id, &"recalled")
	_unlink(a)
	var mine := await _ship("rust_crusher", _prec.faction, Vector3(-400, 0, 0))
	var n := _ended.size()
	GameEventBus.request_board.emit(a.net_id, 1, 0)   # the player does not own the Crusher
	GameEventBus.request_board.emit(mine.net_id, "x", 0)
	_expect(_ended.size() == n and _board.actions.is_empty(), "router: not owner and bad shape refused before the service")
	await _clear()


# ─── B2 fights ───────────────────────────────────────────────────────────────

func _check_fights() -> void:
	_board._rng.seed = 7
	# Win, AI winner takes the cargo.
	var a := await _ship("rust_crusher", RUST, Vector3(0, 0, 0))
	var t := await _ship("civic_grand_tourer", _prec.faction, Vector3(0, 0, 150))
	t.set_cargo({"iron": 6})
	_link(a, t)
	_bus.request_board.emit(a.net_id, 5, 6)
	_expect(_board.actions.has(a.net_id) and a.crew == {"sailors": 5, "marines": 0} and t.boarders == {"sailors": 5, "marines": 6},
		"board: the party leaves the ship (%s aboard)" % t.boarders)
	var done := await _wait(func() -> bool: return _last_end(a) == &"take_cargo" or _last_end(a) == &"repelled", 10.0)
	_expect(done and _ends_of(a).has(&"won") and _last_end(a) == &"take_cargo", "fight won, AI winner takes the cargo (%s)" % [_ends_of(a)])
	_expect(int(a.cargo.get("iron", 0)) == 6 and t.cargo.is_empty(), "cargo moved into the Crusher's hold")
	_expect(Boarding.heads(a.crew) > 5 and t.boarders.is_empty(), "the boarders returned (crew %s)" % a.crew)
	_expect(t.crew_heads() > 0 and t.crew_heads() <= floori(10 * Boarding.CFG.surrender_share), "the defenders surrendered at the share: %d left" % t.crew_heads())
	_unlink(a)
	# Repelled.
	var t2 := await _ship("civic_grand_tourer", _prec.faction, Vector3(300, 0, 150))
	_link(a, t2)
	a.set_crew({"sailors": 6, "marines": 0})
	_bus.request_board.emit(a.net_id, 1, 0)
	await _wait(func() -> bool: return not _board.actions.has(a.net_id), 10.0)
	_expect(_last_end(a) == &"repelled" and a.crew["sailors"] == 5, "one sailor against ten: repelled, the sailor is lost")
	# Recall.
	_bus.request_board.emit(a.net_id, 2, 0)
	_bus.request_board_recall.emit(a.net_id)
	_expect(_last_end(a) == &"recalled" and a.crew["sailors"] == 5 and t2.boarders.is_empty(), "recall: the boarders come back")
	# Cut.
	_bus.request_board.emit(a.net_id, 2, 0)
	_unlink(a)
	_expect(_last_end(a) == &"cut" and a.crew["sailors"] == 3, "cable gone: the boarders aboard are lost")
	await _clear()


# ─── B3 winner choices and capture ───────────────────────────────────────────

func _win_as_player(target_cls: String, party: Dictionary, target_crew := {}, cargo := {}) -> Array:
	var a := await _ship("rust_crusher", RUST, Vector3(0, 0, 0))
	_own(a)
	var t := await _ship(target_cls, RUST, Vector3(0, 0, 150))
	if not target_crew.is_empty():
		t.set_crew(target_crew)
	t.set_cargo(cargo)
	_link(a, t)
	_offered.clear()
	_bus.request_board.emit(a.net_id, int(party["sailors"]), int(party["marines"]))
	await _wait(func() -> bool: return not _offered.is_empty() or not _board.actions.has(a.net_id), 10.0)
	return [a, t]


func _answer(a: Ship, choice: StringName) -> void:
	GameEventBus.request_answer_interaction.emit(a.net_id, choice)
	await _frames(2)


func _check_choices() -> void:
	_board._rng.seed = 11
	var account := EconomyService.account_of(_prec.peer_id)
	# Capture.
	var p := await _win_as_player("civic_shuttle", {"sailors": 5, "marines": 6})
	var a: Ship = p[0]
	var t: Ship = p[1]
	_expect(not _offered.is_empty() and _offered[-1][0] == a and _offered[-1][1].get("can_capture", false),
		"player winner: the choices are offered to the boarding ship")
	await _answer(a, &"capture")
	_expect(_last_end(a) == &"capture" and t.faction == _prec.faction and _prec.owns(t.net_id) and t.is_in_group("player_fleet")
		and not t.is_in_group("enemies"), "capture: the ship joins the player's fleet")
	_expect(Boarding.heads(t.crew) >= int(t.crew_limits["required"]) and t.boarders.is_empty() and t.system_on(&"engines"),
		"capture: the surviving boarders are the prize crew (%s)" % t.crew)
	_expect(not _captured.is_empty() and _captured[-1][0] == t and (t.get_node("AIController") as AIController).group_id == 0,
		"capture: ship_captured, out of its AI group")
	await _clear()
	# Capture refused (prize crew too small), then leave.
	p = await _win_as_player("rust_crusher", {"sailors": 0, "marines": 2}, {"sailors": 1, "marines": 0})
	a = p[0]
	t = p[1]
	var offers := _offered.size()
	await _answer(a, &"capture")
	await _frames(2)
	_expect(_offered.size() == offers + 1 and _board.actions.has(a.net_id) and t.faction == RUST,
		"capture with 2 of 5 prize crew: cannot, the choices come again")
	var back := int(a.crew["marines"]) + int(t.boarders.get("marines", 0))
	await _answer(a, &"leave")
	_expect(_last_end(a) == &"left" and a.crew["marines"] == back and t.boarders.is_empty(), "leave: the boarders return (%d marines)" % back)
	await _clear()
	# Take crew: join and ransom.
	p = await _win_as_player("civic_grand_tourer", {"sailors": 5, "marines": 6})
	a = p[0]
	t = p[1]
	var survivors := t.crew_heads()
	a.set_crew({"sailors": 10, "marines": 0})   # quarters full: every surrendered sailor is ransomed
	var before := Session.economy.balance(account)
	await _answer(a, &"take_crew")
	_expect(_last_end(a) == &"take_crew" and t.crew_heads() == 0 and t.is_derelict(), "take crew: the boarded ship is left with no crew")
	_expect(Session.economy.balance(account) - before == survivors * Boarding.CFG.ransom_per_head and survivors > 0,
		"take crew: %d surrendered sailors ransomed for %d CR" % [survivors, Session.economy.balance(account) - before])
	await _clear()
	# Take cargo into a player hold.
	p = await _win_as_player("civic_grand_tourer", {"sailors": 5, "marines": 6}, {}, {"iron": 4})
	a = p[0]
	t = p[1]
	await _answer(a, &"take_cargo")
	_expect(_last_end(a) == &"take_cargo" and int(a.cargo.get("iron", 0)) == 4, "take cargo: goods in the player's hold")
	await _clear()
	# A player's controlled ship taken by an AI boarder: lost through the death path.
	var ai := await _ship("rust_crusher", RUST, Vector3(0, 0, 0))
	var me := await _ship("civic_shuttle", _prec.faction, Vector3(0, 0, 150), false, Vector3.ZERO, true)
	await _frames(2)
	_link(ai, me)
	_destroyed.clear()
	_bus.request_board.emit(ai.net_id, 5, 6)
	var ai_id := ai.net_id
	var me_id := me.net_id
	await _wait(func() -> bool: return not _board.actions.has(ai_id), 10.0)
	_expect(_destroyed.any(func(d: Array) -> bool: return d[0] == me_id and d[1] == "boarded"),
		"AI captures the player's controlled ship: it is lost (death path), results %s" % [_ends_of(ai)])
	await _clear()


# ─── B4 AI boarding (Rust doctrine) ──────────────────────────────────────────

func _check_ai() -> void:
	var crusher := await _ship("rust_crusher", RUST, Vector3(0, 0, 0), true)
	var t := await _ship("civic_shuttle", _prec.faction, Vector3(0, 0, 300))
	t.set_cargo({"iron": 3})
	for cat: StringName in t.parts.parts:   # test-only: break the engine parts, so the swarm turns to boarding
		if (t.parts.parts[cat]["systems"] as Array).has(&"engines"):
			t.hit_part(cat, 1.0e9)
	var c := Commander.create(self, RUST, ContentRegistry.get_doctrine(&"rust_warlords"), [crusher])
	var boarding := await _wait(func() -> bool: return c.phase != null and c.phase.id == &"board", 20.0)
	_expect(boarding, "Rust: target engines disabled, the group turns to boarding")
	_link(crusher, t)   # test-only: the grapple holds (BehaviorCheck covers the real hook)
	var started := await _wait(func() -> bool: return _ends_of(crusher).size() > 0, 15.0)
	_expect(started and (_ends_of(crusher).has(&"won") or _ends_of(crusher).has(&"repelled")), "Rust: OrderBoard sends the boarders (%s)" % [_ends_of(crusher)])
	var stripped := await _wait(func() -> bool: return c.phase != null and c.phase.id == &"strip", 15.0)
	_expect(stripped and _ends_of(crusher).has(&"take_cargo") and int(crusher.cargo.get("iron", 0)) == 3,
		"Rust: takes the cargo, then strips (%s)" % [_ends_of(crusher)])
	await _clear()
