extends Node
class_name RequestRouter

## Requests that name ships (system-netcode.md §4, N-16). Child of Session.
## Client half: forwards the G→I requests of GameEventBus to the server.
## Server half: checks that the sender owns every named ship, then routes orders
## to the instance buses that hold the ships, fleet requests to the sender's
## PlayerRecord, and warp requests to LocationManager (warp_requested).

const ORDERS: Array[StringName] = [&"request_tactical_move", &"request_tactical_attack",
	&"request_tactical_mine", &"request_tactical_dock", &"request_tactical_stop",
	&"request_tactical_transport", &"request_tactical_unload"]
const FLEET: Array[StringName] = [&"request_tactical_set_stance", &"request_tactical_set_escort_stance",
	&"request_tactical_add_to_escort", &"request_tactical_remove_from_escort"]
## Tether requests name one ship (system-tethers_and_disruption.md §9).
const TETHER: Array[StringName] = [&"request_tractor_toggle", &"request_tether_release"]
const SELECT := &"request_select_target"   # [ship id, target id]
## Answer to a ship interaction (system-ship_interactions.md §3): [ship_id: int, choice_id: StringName].
const ANSWER := &"request_answer_interaction"
## Boarding (system-crew_and_boarding.md §4): request_board [ship_id, sailors, marines: int], request_board_recall [ship_id: int].
const BOARD: Array[StringName] = [&"request_board", &"request_board_recall"]
## Arena match requests (system-arena.md §8): the match of the peer's instance decides.
const MATCH: Array[StringName] = [&"request_match_spawn", &"request_match_team", &"request_match_rematch", &"request_match_start",
	&"request_match_setup", &"request_match_preset_save", &"request_match_preset_delete",
	&"request_match_loadout_save", &"request_match_loadout_delete"]
## Economy requests (system-economy.md §9.1): the sender must be docked at the named station.
const ECONOMY: Array[StringName] = [&"request_market", &"request_trade", &"request_repair", &"request_repair_quote",
	&"request_outfit_buy", &"request_outfit_sell", &"request_item_move", &"request_fit", &"request_contract",
	&"request_refine", &"request_buy_ship", &"request_crew", &"request_pilot"]


func _ready() -> void:
	var sigs: Array = []
	sigs.append_array(ORDERS)
	sigs.append_array(FLEET)
	sigs.append(&"request_dock")
	sigs.append(&"request_undock")
	sigs.append_array(ECONOMY)
	sigs.append(&"request_warp")
	sigs.append(&"request_ship_setting")
	sigs.append(&"request_warp_retarget")
	sigs.append(&"request_cruise")
	sigs.append(&"request_cruise_toggle")
	sigs.append(&"request_gate_jump")
	sigs.append(&"request_gate_choose")
	sigs.append(&"request_gate_wake")
	sigs.append(&"request_share_gate_code")
	sigs.append(&"request_scan")
	sigs.append(&"request_share_discovery")
	sigs.append_array(TETHER)
	sigs.append(SELECT)
	sigs.append(ANSWER)
	sigs.append_array(BOARD)
	sigs.append_array(MATCH)
	for sig: StringName in sigs:
		GameEventBus.connect(sig, func(...args: Array) -> void: _forward(sig, args))


# ─── Client half ──────────────────────────────────────────────────────────────

func _forward(sig: StringName, args: Array) -> void:
	Session.to_server(server_route, [sig, args], true, 16 + 8 * args.size())


# ─── Server half ──────────────────────────────────────────────────────────────

func server_route(peer_id: int, sig: StringName, args: Array) -> void:
	var rec: PlayerRecord = Session.records.get(peer_id)
	if rec == null:
		return
	if sig in MATCH:
		if rec.bus != null and is_instance_valid(rec.bus):
			rec.bus.match_request.emit(peer_id, sig, args)
		return
	if sig == &"request_warp_retarget":
		# The ship is in no instance during a transit: LocationManager checks that the
		# sender owns an active transit (system-warp_transition.md §4.1).
		GameEventBus.warp_retarget_requested.emit(peer_id, args[0])
		return
	if sig == &"request_dock":
		_request_dock(rec, String(args[0]))
		return
	if sig == &"request_undock":
		var undock_ids: Array = args[0] if not (args[0] as Array).is_empty() else [rec.controlled_id]
		for id in undock_ids:
			if not rec.owns(int(id)):
				_reject(peer_id, sig, "not owner of ship %d" % int(id))
				return
		# Each instance service handles only the ids it stores.
		for bus: LocationEventBus in Session.buses:
			bus.undock_requested.emit(peer_id, undock_ids)
		return
	if sig in ECONOMY:
		_economy_request(rec, sig, args)
		return
	if sig == &"request_ship_setting":
		_ship_setting(rec, args)
		return
	if sig == &"request_cruise":
		_cruise(rec, args)
		return
	if sig == &"request_cruise_toggle":
		_cruise_toggle(rec, args)
		return
	if sig == &"request_gate_jump":
		_gate_jump(rec, args)
		return
	if sig == &"request_gate_wake":
		_gate_wake(rec)
		return
	if sig == &"request_gate_choose":
		choose_code(rec, String(args[0]))
		return
	if sig == &"request_share_gate_code":
		var why := DiscoveryService.share_code(rec, Session.records.get(int(args[1])), String(args[0]))
		if why != "":
			_reject(peer_id, sig, why)
			return
		for p: int in [peer_id, int(args[1])]:
			Session.to_peer(p, Session.client_emit, [&"code_shared", [peer_id, int(args[1])]], true, 24)
		return
	if sig == &"request_scan":   # system-discovery.md Build 10
		var why_scan := Session.discovery.start_scan(rec)
		if why_scan != "":
			_reject(peer_id, sig, why_scan)
		return
	if sig == &"request_share_discovery":
		if not share_args_ok(args):   # client data: check shape before any use
			_reject(peer_id, sig, "bad_request")
			return
		var why_share := DiscoveryService.share_discovery(rec, Session.records.get(int(args[1])), String(args[0]))
		if why_share != "":
			_reject(peer_id, sig, why_share)
			return
		for p: int in [peer_id, int(args[1])]:
			Session.to_peer(p, Session.client_emit, [&"discovery_shared", [peer_id, int(args[1]), String(args[0])]], true, 32)
		return
	if sig == &"request_warp":
		if rec.docked_at != "":   # a docked ship cannot warp (system-docking.md §8.1)
			Session.to_peer(peer_id, Session.client_emit, [&"warp_request_rejected", ["docked"]], true, 16)
			return
		var ship := rec.controlled_ship()
		if ship == null:
			_reject(peer_id, sig, "no controlled ship")
			Session.to_peer(peer_id, Session.client_emit, [&"warp_request_rejected", ["not_owner"]], true, 16)
			return
		GameEventBus.warp_requested.emit(peer_id, ship, args[0])
		return
	if sig == &"request_tactical_set_escort_stance":
		rec.escort.set_stance(int(args[0]))
		return
	if (sig in TETHER and (args.size() != 1 or not args[0] is int)) \
			or (sig == SELECT and (args.size() != 2 or not args[0] is int or not args[1] is int)) \
			or (sig == ANSWER and (args.size() != 2 or not args[0] is int or not (args[1] is StringName or args[1] is String))) \
			or (sig in BOARD and not args.all(func(v: Variant) -> bool: return v is int)) \
			or (sig == &"request_board" and args.size() != 3) or (sig == &"request_board_recall" and args.size() != 1):
		_reject(peer_id, sig, "bad arguments")
		return
	var ids: Array = args[0] if sig in ORDERS else [args[0]]
	for id in ids:
		if not rec.owns(int(id)):
			_reject(peer_id, sig, "not owner of ship %d" % int(id))
			return
	if sig in ORDERS:   # jammed at level 3: the order does not reach the ship (system-jamming.md §7)
		var reach := ids.filter(func(id: Variant) -> bool:
			var s := _live_ship(int(id))
			return s == null or s.jammed_level < 3)
		if reach.size() < ids.size():
			_reject(peer_id, sig, "jammed")
			if reach.is_empty():
				return
			ids = reach
	if sig in ORDERS and sig != &"request_tactical_stop":   # no pilot: the AI cannot fly it (system-pilots.md §6)
		var piloted := ids.filter(func(id: Variant) -> bool:
			var s := _live_ship(int(id))
			return s == null or s.ai_can_fly())
		if piloted.size() < ids.size():
			_reject(peer_id, sig, "no_pilot")
			if piloted.is_empty():
				return
			ids = piloted
	match sig:
		&"request_tactical_mine":   # only ships with a mining beam (system-mining.md §6)
			var miners := ids.filter(func(id: int) -> bool: return not MiningOrders.beams(_live_ship(id)).is_empty())
			if not miners.is_empty():
				emit_server(sig, miners, args.slice(1))
		&"request_tactical_transport", &"request_tactical_unload":
			var ok := args.size() == 2 and (args[1] is int if sig == &"request_tactical_transport" else args[1] is String)
			if not ok or (args[1] is int and (not rec.owns(args[1]) or args[1] in ids)):
				_reject(peer_id, sig, "bad target")
				return
			emit_server(sig, ids, args.slice(1))
		&"request_tractor_toggle", &"request_tether_release", &"request_board_recall":
			emit_to_ship(sig, int(args[0]), [int(args[0])])
		&"request_board", SELECT:
			emit_to_ship(sig, int(args[0]), args)
		ANSWER:
			emit_to_ship(sig, int(args[0]), [int(args[0]), StringName(args[1])])
		&"request_tactical_set_stance":
			rec.stance.set_ship_stance(int(args[0]), int(args[1]))
		&"request_tactical_add_to_escort":
			rec.escort.add(int(args[0]))
		&"request_tactical_remove_from_escort":
			rec.escort.remove(int(args[0]))
		&"request_tactical_dock":
			_dock(rec, ids, String(args[1]))
		_:
			emit_server(sig, ids, args.slice(1))
			if sig == &"request_tactical_move":
				_group(rec, ids)


## Dock check and ownership check, then one signal per bus; the DockingService that stores the ship
## answers (as undock_requested).
func _economy_request(rec: PlayerRecord, sig: StringName, args: Array) -> void:
	var kind := &"market" if sig == &"request_market" else (&"trade" if sig == &"request_trade" else &"repair")   # a quote is a repair kind
	if sig == &"request_fit":
		kind = &"fit"
	elif sig == &"request_contract":
		kind = &"contract"
	elif sig == &"request_refine":
		kind = &"refine"
	elif sig == &"request_buy_ship":
		kind = &"buy_ship"
	elif sig == &"request_crew":
		kind = &"crew"
	elif sig == &"request_pilot":
		kind = &"pilot"
	elif sig in [&"request_outfit_buy", &"request_outfit_sell", &"request_item_move"]:
		kind = &"outfit"
	if not _economy_args_ok(sig, args):   # client data: check shape before any use
		Session.economy.send_result(rec.peer_id, kind, false, "bad_request")
		_reject(rec.peer_id, sig, "bad arguments")
		return
	var key := String(args[0])
	if rec.docked_at == "" or rec.docked_at != key:
		Session.economy.send_result(rec.peer_id, kind, false, "not_docked")
		return
	var ids: Array = []
	if sig == &"request_repair":
		ids = (args[1] as Array).duplicate()
		if ids.is_empty():
			Session.economy.send_result(rec.peer_id, kind, false, "bad_request")
			return
		for id in ids:
			if not rec.owns(int(id)):
				Session.economy.send_result(rec.peer_id, kind, false, "not_owner")
				_reject(rec.peer_id, sig, "not owner of ship %d" % int(id))
				return
	for bus: LocationEventBus in Session.buses:
		match sig:
			&"request_market": bus.market_requested.emit(rec.peer_id, key)
			&"request_repair_quote": bus.repair_quote_requested.emit(rec.peer_id, key)
			&"request_trade": bus.trade_requested.emit(rec.peer_id, key, StringName(args[1]), int(args[2]), StringName(args[3]))
			&"request_repair": bus.repair_requested.emit(rec.peer_id, key, ids)
			&"request_contract": bus.contract_requested.emit(rec.peer_id, key, String(args[1]))
			&"request_refine": bus.refine_requested.emit(rec.peer_id, key, int(args[1]), StringName(args[2]), int(args[3]))
			&"request_buy_ship": bus.ship_purchase_requested.emit(rec.peer_id, key, String(args[1]))
			&"request_pilot": bus.pilot_requested.emit(rec.peer_id, key, int(args[1]), int(args[2]), StringName(args[3]))
			&"request_crew": bus.crew_requested.emit(rec.peer_id, key, int(args[1]), StringName(args[2]), int(args[3]))
			_: bus.outfit_requested.emit(rec.peer_id, key, sig, args.slice(1))


## Argument shape of an economy request (system-economy.md §9.1). Values are checked later by the rules.
static func _economy_args_ok(sig: StringName, args: Array) -> bool:
	var str_like := func(v: Variant) -> bool: return v is String or v is StringName
	if args.is_empty() or not str_like.call(args[0]):
		return false
	match sig:
		&"request_market", &"request_repair_quote":
			return args.size() == 1
		&"request_trade":
			return args.size() == 4 and str_like.call(args[1]) and args[2] is int and str_like.call(args[3])
		&"request_repair":
			if args.size() != 2 or not args[1] is Array or (args[1] as Array).size() > 64:
				return false
			for id in args[1]:
				if not id is int:
					return false
			return true
		&"request_pilot":
			return args.size() == 4 and args[1] is int and args[2] is int and str_like.call(args[3])
		&"request_outfit_buy":
			return args.size() == 3 and str_like.call(args[1]) and args[2] is int
		&"request_outfit_sell":
			return args.size() == 4 and args[1] is int and str_like.call(args[2]) and args[3] is int
		&"request_item_move":
			return args.size() == 5 and args[1] is int and args[2] is int and str_like.call(args[3]) and args[4] is int
		&"request_refine":
			return args.size() == 4 and args[1] is int and str_like.call(args[2]) and args[3] is int
		&"request_crew":
			return args.size() == 4 and args[1] is int and str_like.call(args[2]) and args[3] is int
		&"request_contract", &"request_buy_ship":
			return args.size() == 2 and str_like.call(args[1])
		&"request_fit":
			return args.size() == 4 and args[1] is int and str_like.call(args[2]) and str_like.call(args[3])
	return false


## Dock key (system-docking.md §8.1): the controlled ship, then the escort-queue members of the same
## instance that are not away on other orders, in queue order.
func _request_dock(rec: PlayerRecord, key: String) -> void:
	var ship := rec.controlled_ship()
	if ship == null:
		var reason := "docked" if rec.docked_at != "" else "no_ship"
		Session.to_peer(rec.peer_id, Session.client_emit, [&"dock_state_changed",
			[rec.controlled_id, &"free", {"controlled": true, "reason": reason}]], true, 64)
		return
	var reg := EntityRegistry.of(ship)
	var ids: Array = [ship.net_id]
	for id in rec.escort.get_queue():
		if reg.get_entity(id) != null and not rec.escort.is_away(id):
			ids.append(id)
	_dock(rec, ids, key)


## Dock order: ids ordered as GroupMove.order does (controlled ship, escort-queue order, the rest),
## noted on the record, then one `dock_requested` per bus with only the ids that bus holds.
func _dock(rec: PlayerRecord, ids: Array, key: String) -> void:
	var ordered: Array = []
	if rec.controlled_id in ids:
		ordered.append(rec.controlled_id)
	for q in rec.escort.get_queue():
		if q in ids and q not in ordered:
			ordered.append(q)
	for id in ids:
		if int(id) not in ordered:
			ordered.append(int(id))
	rec.note_order(&"request_tactical_dock", ordered)
	for bus: LocationEventBus in Session.buses:
		var mine: Array = []
		for id in ordered:
			if bus.registry.get_entity(int(id)) != null:
				mine.append(int(id))
		if not mine.is_empty():
			bus.dock_requested.emit(rec.peer_id, mine, key)


## In-flight ship menu (system-loadout.md §9): module on / off, weapon fire groups and loaded projectile of the sender's
## controlled ship. Always answers with the current setup.
func _ship_setting(rec: PlayerRecord, args: Array) -> void:
	var ship := rec.controlled_ship() as Ship
	if args.size() != 2 or not (args[0] is String or args[0] is StringName):
		_reject(rec.peer_id, &"request_ship_setting", "bad arguments")
		return
	if ship == null or rec.docked_at != "":
		_reject(rec.peer_id, &"request_ship_setting", "no controlled ship in space")
		return
	var def := ContentRegistry.get_ship(ship.class_id)
	var loadout := ShipFactory.resolve_loadout(def, rec.loadout, ship.variant_id)
	var kind := String(args[0]).get_slice(":", 0)
	var at := String(args[0]).get_slice(":", 1)
	var weapons := {}   # hardpoint id -> HardpointComponent with a weapon
	for hp: HardpointComponent in ship.get_hardpoints():
		if loadout.get("weapons", {}).has(hp.hardpoint_id):
			weapons[hp.hardpoint_id] = hp
	if kind in ["module", "wmod"] and args[1] is bool:
		var fitted: Dictionary = loadout.get("modules" if kind == "module" else "weapon_modules", {})
		var module := ContentRegistry.get_module(fitted.get(at, ""))
		if module == null or (module.power_draw <= 0.0 and module.changes.is_empty()):
			_reject(rec.peer_id, &"request_ship_setting", "no switchable module in %s" % at)
			return
		var off: Array = loadout.get("off", []).duplicate()
		off.erase(at)
		if not args[1]:
			off.append(at)
		rec.loadout["off"] = off
		var factory := ShipFactory.new()
		add_child(factory)
		ship.apply_stats(factory.stats_of(ship.class_id, ship.variant_id, rec.loadout))
		factory.queue_free()
		var hp_id := at.get_slice("/", 0)
		if kind == "wmod" and weapons.has(hp_id):
			(weapons[hp_id] as HardpointComponent).get_weapon().apply_def(Fit.modded(
					ContentRegistry.get_weapon(loadout["weapons"][hp_id]), hp_id, {"weapon_modules": fitted, "off": off}))
	elif kind == "weapon" and args[1] is Array:
		var groups: Array = []
		for g in args[1]:
			if g is int and g >= 1 and g <= 3 and not groups.has(g):
				groups.append(g)
		if not weapons.has(at) or groups.size() != (args[1] as Array).size():
			_reject(rec.peer_id, &"request_ship_setting", "bad fire groups")
			return
		if not rec.loadout.has("fire_groups"):
			rec.loadout["fire_groups"] = {}
		rec.loadout["fire_groups"][at] = groups
		var component: HardpointComponent = weapons[at]
		component.fire_groups.assign(groups.map(func(g: int) -> int: return g - 1))
	elif kind == "projectile":   # change of projectile in flight (system-weapon_data.md §2.7)
		var gun: WeaponComponent = (weapons[at] as HardpointComponent).get_weapon() if weapons.has(at) else null
		if gun == null or not (args[1] is String or args[1] is StringName) or gun.projectile == null or not gun.def.accepts(String(args[1])):
			_reject(rec.peer_id, &"request_ship_setting", "projectile does not fit %s" % at)
			return
		rec.loadout.get_or_add("projectiles", {})[at] = String(args[1])
		gun.load_projectile(String(args[1]))
	loadout = ShipFactory.resolve_loadout(def, rec.loadout, ship.variant_id)
	var groups_of := {}
	for hp_id: String in weapons:
		groups_of[hp_id] = (weapons[hp_id] as HardpointComponent).fire_groups.map(func(g: int) -> int: return g + 1)
	Session.to_peer(rec.peer_id, Session.client_emit, [&"ship_setup_received", [{
		"class_id": ship.class_id, "variant_id": ship.variant_id, "faction": ship.faction,
		"loadout": loadout, "fire_groups": groups_of, "shield_max": ship.shield_max}]], true, 256)


## Manual cruise (system-cruise.md): the sender's controlled ship, in space, no warp charge or warp.
func _cruise_toggle(rec: PlayerRecord, args: Array) -> void:
	var ship := rec.controlled_ship()
	var why := ""
	if args.size() != 1 or not args[0] is bool:
		why = "bad arguments"
	elif ship == null or rec.docked_at != "":
		why = "no controlled ship in space"
	elif ship.is_warp_active() or rec.warp_heading != Vector3.ZERO:
		why = "warp active"
	if why != "":
		_reject(rec.peer_id, &"request_cruise_toggle", why)
		return
	var bus := LocationEventBus.of(ship)
	if bus != null:
		bus.request_manual_cruise.emit(ship.net_id, bool(args[0]))


## Cruise (system-cruise.md): the sender's controlled ship to a site it knows, stopping
## nav_radius + cruise_brake_margin_m before the site centre. Emits request_cruise on its bus.
func _cruise(rec: PlayerRecord, args: Array) -> void:
	var ship := rec.controlled_ship()
	var why := ""
	if args.size() != 1 or not (args[0] is String or args[0] is StringName):
		why = "bad arguments"
	elif ship == null or rec.docked_at != "":
		why = "no controlled ship in space"
	elif ship.is_warp_active():
		why = "warp active"
	if why != "":
		_reject(rec.peer_id, &"request_cruise", why)
		return
	var key := String(args[0])
	var bus := LocationEventBus.of(ship)
	var inst := bus.get_parent() as LocationInstance
	var def := inst.definition if inst != null else null
	var index := -1
	if def != null:
		for i in def.sites.size():
			if SiteGenerator.site_key(def.id, i) == key:
				index = i
	if index < 0 or not DiscoveryService.is_visible(rec, def, index):
		_reject(rec.peer_id, &"request_cruise", "site %s not known here" % key)
		return
	var centre := inst.to_global((def.sites[index] as Dictionary).get("position", Vector3.ZERO))
	var radius := 0.0
	for st in bus.registry.query(&"station"):
		if (st as Station).site_key == key:
			centre = (st as Station).nav_center()
			radius = (st as Station).nav_radius
	var p := Vector3(ship.global_position.x, 0.0, ship.global_position.z)
	centre.y = 0.0
	var stop := radius + SiteGenerator.config().cruise_brake_margin_m
	if p.distance_to(centre) <= stop:
		_reject(rec.peer_id, &"request_cruise", "already within the stop distance")
		return
	bus.request_cruise.emit(ship.net_id, centre + (p - centre).normalized() * stop)


## Gate jump (system-sites_gate.md §6): the sender's controlled ship, within use_radius_m of the
## visible gate site of its location. Ancient gate: the gate of the chosen known code (Step 8).
## Both gates: a request starts the auto fly-through (AIPilot path through the
## ring, thrust only); `crossed` (the ship flew through the ring, _physics_process) starts the jump.
## A common gate with a toll the player cannot pay refuses with `no_credits`; LocationManager takes
## the toll when it accepts the jump. Then LocationManager runs the jump flow.
func _gate_jump(rec: PlayerRecord, args: Array, crossed := false) -> void:
	if not crossed and args.size() == 1 and String(args[0]) != "" and not choose_code(rec, String(args[0])):
		Session.to_peer(rec.peer_id, Session.client_emit, [&"warp_request_rejected", ["code_unknown"]], true, 32)
		return
	var why := gate_jump_check(rec, args)
	var ship := rec.controlled_ship()
	var inst := ship.get_parent() as LocationInstance if ship != null else null
	var common := not why.begins_with("!") and inst != null \
		and ContentRegistry.get_location_kind(inst.definition.kind).galaxy_pass == "jump_gate"
	if common and not can_pay(rec, inst.definition.system_id):
		why = "!no_credits"
	if why.begins_with("!"):
		_reject(rec.peer_id, &"request_gate_jump", why.substr(1))
		Session.to_peer(rec.peer_id, Session.client_emit, [&"warp_request_rejected", [why.substr(1)]], true, 32)
		return
	if not crossed and not common and not AncientGateOrb.hole_open(inst):   # the toroid has not formed yet
		_reject(rec.peer_id, &"request_gate_jump", "gate_opening")
		Session.to_peer(rec.peer_id, Session.client_emit, [&"warp_request_rejected", ["gate_opening"]], true, 32)
		return
	if not crossed:   # common and ancient gate: the auto fly-through (the ancient one with the chosen code)
		var ring := GateNetwork.ring_of(inst.definition)
		var c := GateNetwork.config()
		var at := inst.to_local(ship.global_position)
		var pos: Vector3 = ring.pos
		var axis: Vector3 = ring.axis
		var side := 1.0 if (at - pos).dot(axis) >= 0.0 else -1.0
		# The approach point stays inside the use radius, or an ancient gate would reset the choice on the way in.
		var approach := minf(c.pass_approach_m, GateNetwork.use_radius(ContentRegistry.get_location_kind(inst.definition.kind)) * 0.8)
		var pts := [inst.to_global(pos + axis * side * approach),
			inst.to_global(pos - axis * side * c.pass_exit_m)]
		LocationEventBus.of(ship).request_gate_pass.emit(ship.net_id, pts)
		return
	if not common:
		rec.gate_choice = ""   # the choice is used up by the jump
		Session.to_peer(rec.peer_id, PlayerState.client_set_gate_choice, [""], true, 8)
	GameEventBus.gate_jump_requested.emit(rec.peer_id, ship, StringName(why))


## Wake the ancient gate of the sender's location for the sender (system-sites_ancient_gate.md §6.3).
func _gate_wake(rec: PlayerRecord) -> void:
	var ship := rec.controlled_ship()
	var inst := ship.get_parent() as LocationInstance if ship != null else null
	var why := ""
	if ship == null or rec.docked_at != "":
		why = "no_ship"
	elif ship.is_warp_active():
		why = "busy"
	elif inst == null or ContentRegistry.get_location_kind(inst.definition.kind).galaxy_pass != "ancient_gate":
		why = "no_gate"
	else:
		var def := inst.definition
		var index := GateNetwork.gate_site_index(def)
		var at := inst.to_local(ship.global_position)
		at.y = 0.0
		if index < 0 or not DiscoveryService.is_visible(rec, def, index):
			why = "gate_unknown"
		elif at.distance_to((def.sites[index] as Dictionary).get("position", Vector3.ZERO)) > GateNetwork.config().ancient_radius_m:
			why = "gate_too_far"
	if why != "":
		_reject(rec.peer_id, &"request_gate_wake", why)
		return
	rec.woken_gates[inst.definition.system_id] = true
	DiscoveryService.send_gate_codes(rec)


## Choose an ancient gate code for the next jump (system-sites_ancient_gate.md §5). False when unknown.
func choose_code(rec: PlayerRecord, code: String) -> bool:
	var ship := rec.controlled_ship()
	var inst := ship.get_parent() as LocationInstance if ship != null else null
	var def := inst.definition if inst != null else null
	var gi := GateNetwork.gate_site_index(def) if def != null else -1
	if gi >= 0:   # inside an ancient gate's radius only (§6.2); elsewhere the old rules stay
		var at := inst.to_local(ship.global_position)
		at.y = 0.0
		var kind := ContentRegistry.get_location_kind(def.kind)
		if kind.galaxy_pass == "ancient_gate" and at.distance_to((def.sites[gi] as Dictionary).get("position", Vector3.ZERO)) > GateNetwork.use_radius(kind):
			_reject(rec.peer_id, &"request_gate_choose", "gate_too_far")
			return false
	if not rec.known_gate_codes.has(code):
		_reject(rec.peer_id, &"request_gate_choose", "code_unknown")
		return false
	rec.gate_choice = code
	Session.to_peer(rec.peer_id, PlayerState.client_set_gate_choice, [code], true, 24)
	return true


## True when the player can pay the toll of the common gate in `system_id` (0 = no toll).
static func can_pay(rec: PlayerRecord, system_id: StringName) -> bool:
	var toll := GateNetwork.toll_of(system_id, StarField.get_galaxy_seed())
	return toll <= 0 or Session.economy.balance(EconomyService.account_of(rec.peer_id)) >= toll


## Fly-through (system-sites_gate.md §3, §6), server: a controlled ship that crosses the ring plane of
## a common gate inside the hole starts the gate jump (the near prompt is up whenever the ship is
## that close, so the crossing counts as yes). Previous signed distance to the ring plane per peer.
var _gate_side: Dictionary = {}


func _physics_process(_delta: float) -> void:
	if Session.is_client():
		return
	for rec: PlayerRecord in Session.records.values():
		var s := gate_side(rec)
		var prev: float = _gate_side.get(rec.peer_id, NAN)
		_gate_side[rec.peer_id] = s.x
		if not is_nan(s.x) and not is_nan(prev) and (s.x >= 0.0) != (prev >= 0.0) and s.y <= s.z:
			if rec.gate_choice != "" or gate_kind(rec) == "jump_gate":   # an ancient crossing with no choice does nothing
				_gate_jump(rec, [""], true)


## galaxy_pass of the controlled ship's location kind ("none" when not in one).
static func gate_kind(rec: PlayerRecord) -> String:
	var ship := rec.controlled_ship()
	var inst := ship.get_parent() as LocationInstance if ship != null else null
	return ContentRegistry.get_location_kind(inst.definition.kind).galaxy_pass if inst != null else "none"


## (signed distance to the ring plane, distance from the axis, hole radius) of the controlled ship in
## a common gate location, x = NAN when none (docked, warping, other kind, gate not visible).
static func gate_side(rec: PlayerRecord) -> Vector3:
	var none := Vector3(NAN, 0.0, 0.0)
	var ship := rec.controlled_ship()
	if ship == null or rec.docked_at != "" or ship.is_warp_active() or not ship.is_inside_tree():
		return none
	var inst := ship.get_parent() as LocationInstance
	if inst == null or ContentRegistry.get_location_kind(inst.definition.kind).galaxy_pass == "none":
		return none
	var ring := GateNetwork.ring_of(inst.definition)
	if ring.is_empty() or not DiscoveryService.is_visible(rec, inst.definition, GateNetwork.gate_site_index(inst.definition)):
		return none
	var axis: Vector3 = ring.axis
	var d: Vector3 = inst.to_local(ship.global_position) - ring.pos
	d.y = 0.0
	var along := d.dot(axis)
	return Vector3(along, (d - axis * along).length(), ring.hole)


## The target location id, or "!" + the refusal reason.
static func gate_jump_check(rec: PlayerRecord, args: Array) -> String:
	if args.size() != 1 or not (args[0] is String or args[0] is StringName):
		return "!bad_request"
	var ship := rec.controlled_ship()
	if ship == null or rec.docked_at != "":
		return "!no_ship"
	if ship.is_warp_active():
		return "!busy"
	var inst := ship.get_parent() as LocationInstance
	var def := inst.definition if inst != null else null
	var kind: LocationKind = ContentRegistry.get_location_kind(def.kind) if def != null else null
	var index := GateNetwork.gate_site_index(def) if kind != null and kind.galaxy_pass != "none" else -1
	if index < 0:
		return "!no_gate"
	if not DiscoveryService.is_visible(rec, def, index):
		return "!gate_unknown"
	var at := inst.to_local(ship.global_position)
	at.y = 0.0
	if at.distance_to((def.sites[index] as Dictionary).get("position", Vector3.ZERO)) > GateNetwork.use_radius(kind):
		return "!gate_too_far"
	var gs := StarField.get_galaxy_seed()
	var to := &""
	var code := String(args[0])
	if kind.galaxy_pass == "jump_gate":
		to = GateNetwork.partner_of(def.system_id, gs)
	elif not rec.known_gate_codes.has(code if code != "" else rec.gate_choice):
		return "!code_unknown"
	else:
		to = GateNetwork.system_of_code(code if code != "" else rec.gate_choice, gs)
		if to == def.system_id:
			return "!same_location"
	var loc := GateNetwork.gate_location(to) if to != &"" else &""
	return String(loc) if loc != &"" else "!no_destination"


## F4: a move order moves its ships as a unit, one group per instance (GroupMove).
func _group(rec: PlayerRecord, ids: Array) -> void:
	for bus: LocationEventBus in Session.buses:
		var mine: Array = []
		for id in ids:
			if bus.registry.get_entity(int(id)) != null:
				mine.append(int(id))
		if not mine.is_empty():
			GroupMove.order(rec, bus, mine)


## request_share_discovery(item: String, to_peer: int): shape check of client data.
static func share_args_ok(args: Array) -> bool:
	return args.size() == 2 and args[0] is String and args[1] is int and String(args[0]) != ""


func _reject(peer_id: int, sig: StringName, why: String) -> void:
	print("[RequestRouter] Rejected %s from peer %d: %s" % [sig, peer_id, why])


## The ship in space with this id in any instance, or null.
func _live_ship(id: int) -> Ship:
	for bus: LocationEventBus in Session.buses:
		var s := bus.registry.get_entity(id) as Ship
		if s != null:
			return s
	return null


## Server-side order emit (no ownership check): notes the order on every record,
## then emits it on each instance bus with only the ids that bus holds.
func emit_server(sig: StringName, ids: Array, rest: Array) -> void:
	for rec: PlayerRecord in Session.records.values():
		rec.note_order(sig, ids)
	for bus: LocationEventBus in Session.buses:
		var mine: Array = []
		for id in ids:
			if bus.registry.get_entity(int(id)) != null:
				mine.append(id)
		if not mine.is_empty():
			bus.emit_signal.callv([sig, mine] + rest)


## Emit a single-ship signal on the bus of the instance that holds the ship.
func emit_to_ship(sig: StringName, ship_id: int, args: Array) -> void:
	for bus: LocationEventBus in Session.buses:
		if bus.registry.get_entity(ship_id) != null:
			bus.emit_signal.callv([sig] + args)
			return
