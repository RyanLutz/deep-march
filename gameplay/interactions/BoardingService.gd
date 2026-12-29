extends Node
class_name BoardingService

## Server, one per location instance (system-crew/system-crew_and_boarding.md §4): boarding links (attached
## grapples), fights in rounds, the winner's outcomes and capture. Knows no faction, class or interaction
## content: the choices are the Interaction in BoardingConfig.interaction_id. Never writes motion.

const CFG: BoardingConfig = Boarding.CFG
## Results after which the boarders go back to their ship.
const RETURN: Array[StringName] = [&"recalled", &"left", &"take_cargo", &"take_crew"]

## boarding ship net_id -> {target: int, start: int (defender heads at the start), left: float, won: bool}
var actions: Dictionary = {}
var _links: Dictionary = {}   # "ship net_id:hardpoint id" -> target net_id (attached grapples)
var _bus: LocationEventBus
var _rng := RandomNumberGenerator.new()
## Seconds per fight round (BoardingConfig.round_sec; a test may shorten it).
var round_sec: float = CFG.round_sec


func _ready() -> void:
	name = "BoardingService"
	_bus = LocationEventBus.of(self)
	_bus.request_board.connect(_on_request_board)
	_bus.request_board_recall.connect(_on_recall)
	_bus.request_boarding_outcome.connect(_on_outcome)
	_bus.tether_attached.connect(_on_attached)
	_bus.tether_ended.connect(_on_tether_ended)
	_bus.interaction_resolved.connect(_on_resolved)


## Net id of the ship the grapple of `ship_id` holds, 0 = none.
func link_of(ship_id: int) -> int:
	for key: String in _links:
		if key.begins_with("%d:" % ship_id):
			return _links[key]
	return 0


func boarded(target_id: int) -> bool:
	return actions.values().any(func(a: Dictionary) -> bool: return a["target"] == target_id)


# ─── Links ───────────────────────────────────────────────────────────────────

func _on_attached(ship: Node, hp_id: String, body: Node, _anchor: Vector3, _point: Vector3, weapon_id: String) -> void:
	var def := ContentRegistry.get_weapon(weapon_id)
	if def != null and def.archetype == "grapple" and body is Ship:
		_links["%d:%s" % [EntityRegistry.id_of(ship), hp_id]] = EntityRegistry.id_of(body)


func _on_tether_ended(ship: Node, hp_id: String, _why: StringName) -> void:
	var id := EntityRegistry.id_of(ship)
	var key := "%d:%s" % [id, hp_id]
	if not _links.has(key):
		return
	var target: int = _links[key]
	_links.erase(key)
	if actions.has(id) and actions[id]["target"] == target and link_of(id) != target:
		_end(id, &"cut")   # boarders still aboard are lost


# ─── Requests ────────────────────────────────────────────────────────────────

func _on_request_board(ship_id: int, sailors: int, marines: int) -> void:
	var ship := _bus.registry.get_entity(ship_id) as Ship
	if ship == null or ship.is_queued_for_deletion():
		return
	var target := _bus.registry.get_entity(link_of(ship_id)) as Ship
	var why := ""
	if actions.has(ship_id):
		why = "busy"
	elif target == null:
		why = "no_link"
	elif boarded(target.net_id):
		why = "busy"
	else:
		why = Boarding.boardable(ship, target)
	if why == "" and (sailors < 0 or marines < 0 or sailors + marines < 1
			or sailors > int(ship.crew.get("sailors", 0)) or marines > int(ship.crew.get("marines", 0))):
		why = "no_crew" if ship.crew_heads() == 0 else "bad_party"
	if why != "":
		_bus.boarding_ended.emit(ship, target, StringName(why))
		return
	ship.set_crew({"sailors": int(ship.crew["sailors"]) - sailors, "marines": int(ship.crew["marines"]) - marines})
	target.boarders = {"sailors": sailors, "marines": marines}
	actions[ship_id] = {"target": target.net_id, "start": target.crew_heads(), "left": round_sec, "won": false}
	_bus.boarding_started.emit(ship, target, sailors, marines)
	_bus.ship_damaged.emit(target, ship, 0.0)   # boarding counts as an attack
	if target.crew_heads() == 0:
		_win(ship_id)   # nobody aboard to fight


func _on_recall(ship_id: int) -> void:
	if actions.has(ship_id):
		_end(ship_id, &"recalled")


# ─── Fight ───────────────────────────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	if actions.is_empty():
		return
	for id: int in actions.keys():
		if not actions.has(id):
			continue
		var a: Dictionary = actions[id]
		var ship := _bus.registry.get_entity(id) as Ship
		var target := _bus.registry.get_entity(a["target"]) as Ship
		if ship == null or target == null or ship.is_queued_for_deletion() or target.is_queued_for_deletion():
			_end(id, &"lost")
			continue
		if a["won"]:
			continue
		a["left"] -= delta
		if a["left"] > 0.0:
			continue
		a["left"] += round_sec
		var def := target.crew.duplicate()
		var party := target.boarders.duplicate()
		Boarding.fight_round(party, def, _rng)
		target.boarders = party
		target.set_crew(def)
		if Boarding.heads(def) == 0:   # the pilot is the last to be lost (system-pilots.md §6)
			target.pilot = {}
		_bus.boarding_round.emit(ship, target, Boarding.heads(party), Boarding.heads(def))
		if Boarding.heads(party) == 0:
			_end(id, &"repelled")
		elif Boarding.heads(def) <= floori(int(a["start"]) * CFG.surrender_share):
			_win(id)


## The defenders surrendered: the fight stops and the boarding ship gets the winner's choices.
func _win(id: int) -> void:
	var a: Dictionary = actions[id]
	a["won"] = true
	var ship := _bus.registry.get_entity(id) as Ship
	var target := _bus.registry.get_entity(a["target"]) as Ship
	_bus.boarding_ended.emit(ship, target, &"won")
	_offer(id)


func _offer(id: int) -> void:
	var target := _bus.registry.get_entity(actions[id]["target"]) as Ship
	_bus.request_interaction.emit(0, [target.net_id], id, target.faction, CFG.interaction_id)


## An outcome that could not be done offers the choices again; any other end of the choice returns the boarders.
func _on_resolved(ship: Node, _group: int, interaction_id: StringName, result: StringName) -> void:
	var id := EntityRegistry.id_of(ship)
	if interaction_id != CFG.interaction_id or not actions.has(id) or not actions[id]["won"]:
		return
	if result == &"cannot":
		_offer.call_deferred(id)
	else:
		_end(id, &"left")


# ─── Outcomes ────────────────────────────────────────────────────────────────

func _on_outcome(ship_id: int, action: StringName) -> void:
	var a: Dictionary = actions.get(ship_id, {})
	if a.is_empty() or not a["won"]:
		return
	var ship := _bus.registry.get_entity(ship_id) as Ship
	var target := _bus.registry.get_entity(a["target"]) as Ship
	if ship == null or target == null:
		return
	match action:
		&"take_cargo":
			_take_cargo(ship, target)
		&"take_crew":
			_take_crew(ship, target)
		&"capture":
			_capture(ship, target)
		_:
			action = &"left"
	_end(ship_id, action)


## Goods move into the boarder's hold, highest unit price first, while they fit. An AI ship with no hold
## drops its cargo as flotsam.
func _take_cargo(ship: Ship, target: Ship) -> void:
	if target.cargo.is_empty():
		if target.has_meta(&"cargo_drop"):
			_bus.request_jettison.emit(target.net_id, {})
		return
	var hold := ship.cargo.duplicate()
	var left := target.cargo.duplicate()
	var keys: Array = left.keys()
	keys.sort_custom(func(x: String, y: String) -> bool: return TermsCargoShare._price(x) > TermsCargoShare._price(y) or (TermsCargoShare._price(x) == TermsCargoShare._price(y) and x < y))
	for key: String in keys:
		var unit := Cargo.volume({key: 1}, ContentRegistry.goods)
		var room := ship.cargo_volume - Cargo.volume(hold, ContentRegistry.goods)
		var n := int(left[key]) if unit <= 0.0 else mini(int(left[key]), floori(room / unit))
		if n <= 0:
			continue
		hold[key] = int(hold.get(key, 0)) + n
		left[key] = int(left[key]) - n
		if left[key] <= 0:
			left.erase(key)
	ship.set_cargo(hold)
	target.set_cargo(left)
	for s: Ship in [ship, target]:
		var rec: PlayerRecord = Session.record_of_ship(s.net_id)
		if rec != null:
			Session.economy.send_cargo(rec.peer_id, s.net_id, s.cargo, s.cargo_volume)


## The surrendered crew join up to the free quarters and berths; the rest are ransomed to a player winner.
func _take_crew(ship: Ship, target: Ship) -> void:
	var c := ship.crew.duplicate()
	var room_s := int(ship.crew_limits.get("capacity", 0)) - int(c["sailors"])
	var room_m := int(ship.crew_limits.get("marines", 0)) - int(c["marines"])
	var js := mini(int(target.crew.get("sailors", 0)), maxi(room_s, 0))
	var jm := mini(int(target.crew.get("marines", 0)), maxi(room_m, 0))
	var rest := target.crew_heads() - js - jm
	c["sailors"] = int(c["sailors"]) + js
	c["marines"] = int(c["marines"]) + jm
	ship.set_crew(c)
	target.set_crew({"sailors": 0, "marines": 0})
	var rec: PlayerRecord = Session.record_of_ship(ship.net_id)
	# The pilot goes with the crew: joins the player's pool when any of them join, else ransomed.
	if rec != null and js + jm > 0 and Pilots.is_npc(target.pilot):
		rec.pilots.append(target.pilot)
	target.pilot = {}
	if rec != null and rest > 0:
		Session.economy.credit(EconomyService.account_of(rec.peer_id), rest * CFG.ransom_per_head, &"ransom")


## The surviving boarders become the prize crew; the surrendered crew leave; the ship takes the winner's side
## in place (no rebuild, no motion write). A player's controlled ship is lost through the death path.
func _capture(ship: Ship, target: Ship) -> void:
	var old: PlayerRecord = Session.record_of_ship(target.net_id)
	if old != null and target.is_player:
		target.set_meta(&"death_cause", "boarded")
		target.apply_damage(target.hull_hp + target.shield_hp)
		_bus.ship_destroyed.emit(target, target.global_position, target.faction)
		return
	if old != null:
		old.on_ship_destroyed(target.net_id)   # the old owner loses it (escort, stance, owned)
	var rec: PlayerRecord = Session.record_of_ship(ship.net_id)
	var prize := target.boarders.duplicate()
	target.boarders = {}
	target.set_crew(prize)
	target.change_side(ship, rec.peer_id if rec != null else 0)
	# The old pilot left with the crew. A pool pilot takes the ship, else one of the prize crew.
	target.pilot = rec.pilots.pop_back() if rec != null and not rec.pilots.is_empty() \
			else Pilots.create(Pilots.CFG.prize_skill, target.faction, hash([target.net_id, "prize"]))
	if rec != null:
		rec.owned[target.net_id] = true
	var ai := target.get_node_or_null("AIController") as AIController
	if ai != null:   # same fleet profile as a bought ship (DockingService)
		ai.leave_group(ContentRegistry.get_ai_profile("fleet_default") if rec != null else null)
	_bus.request_tactical_stop.emit([target.net_id])
	_bus.ship_captured.emit(target, ship, target.faction, target.owner_peer)


func _end(id: int, result: StringName) -> void:
	var a: Dictionary = actions.get(id, {})
	if a.is_empty():
		return
	actions.erase(id)
	var ship := _bus.registry.get_entity(id) as Ship
	var target := _bus.registry.get_entity(a["target"]) as Ship
	if target != null and result != &"capture":
		var party := target.boarders
		target.boarders = {}
		if ship != null and result in RETURN:
			ship.set_crew({"sailors": int(ship.crew.get("sailors", 0)) + int(party.get("sailors", 0)),
				"marines": int(ship.crew.get("marines", 0)) + int(party.get("marines", 0))})
	_bus.boarding_ended.emit(ship, target, result)
