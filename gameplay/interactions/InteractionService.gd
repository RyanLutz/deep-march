extends Node
class_name InteractionService

## Server, one per location instance (system-ship_interactions.md §3): open ship interactions, answers,
## generic ends. Knows no interaction, cargo or faction: all comes from the Interaction data.

var open: Dictionary = {}       # target net_id -> {id, group, senders, terms, left}
var _remembered: Dictionary = {}   # "<interaction id>/<payer key>" -> result
var _bus: LocationEventBus
var _step := 0.0


func _ready() -> void:
	name = "InteractionService"
	_bus = LocationEventBus.of(self)
	_bus.request_interaction.connect(_on_request)
	_bus.request_answer_interaction.connect(_on_answer)
	_bus.ship_damaged.connect(_on_damaged)
	_bus.warp_charge_started.connect(func(ship: Node, _t: float, _jump: bool) -> void: _end(EntityRegistry.id_of(ship), &"warp"))


func _physics_process(delta: float) -> void:
	_step += delta
	if _step < 0.25 or open.is_empty():
		return
	for id: int in open.keys():
		var t := _bus.registry.get_entity(id) as Ship
		if t == null or t.is_queued_for_deletion():
			open.erase(id)   # lost: nobody to tell; the commander loses the contact
			continue
		open[id]["left"] -= _step
		if open[id]["left"] <= 0.0:
			_end(id, &"timeout")
	_step = 0.0


## Payer key: the player (peer) for a player ship, else the ship.
func _payer(ship: Ship) -> String:
	var rec: PlayerRecord = Session.record_of_ship(ship.net_id)
	return "p%d" % rec.peer_id if rec != null else "s%d" % ship.net_id


func _on_request(group_id: int, sender_ids: Array, target_id: int, faction: String, interaction_id: StringName) -> void:
	var def := ContentRegistry.get_interaction(interaction_id)
	var t := _bus.registry.get_entity(target_id) as Ship
	if def == null or t == null or open.has(target_id):
		return
	var key := "%s/%s" % [interaction_id, _payer(t)]
	if _remembered.has(key):
		_bus.interaction_resolved.emit(t, group_id, interaction_id, _remembered[key])
		return
	var senders := sender_ids.map(func(id: int) -> Node: return _bus.registry.get_entity(id))
	var terms := def.terms.make(t, senders) if def.terms != null else {}
	if terms.is_empty():
		_bus.interaction_resolved.emit(t, group_id, interaction_id, &"no_terms")
		return
	var entry := {"id": interaction_id, "group": group_id, "senders": sender_ids.duplicate(), "terms": terms,
		"left": def.timeout_sec}
	if Session.record_of_ship(target_id) == null:   # an AI ship answers at once
		open[target_id] = entry
		_on_answer(target_id, def.ai_rule.pick(_bus, senders, t, terms) if def.ai_rule != null else &"")
		return
	open[target_id] = entry
	_bus.interaction_offered.emit(t, group_id, faction, interaction_id, terms, def.timeout_sec)


## Owner's answer (RequestRouter checked the ownership and shape).
func _on_answer(ship_id: int, choice_id: StringName) -> void:
	var e: Dictionary = open.get(ship_id, {})
	var t := _bus.registry.get_entity(ship_id) as Ship
	if e.is_empty() or t == null:
		return
	var def := ContentRegistry.get_interaction(e["id"])
	var c := def.choice(choice_id)
	if c == null:
		return
	var result := c.result
	if c.outcome != null and not c.outcome.apply(_bus, t, e["terms"]):
		result = c.fail_result
	if def.remember_result != &"" and result == def.remember_result:
		_remembered["%s/%s" % [e["id"], _payer(t)]] = result
	_end(ship_id, result)


func _end(target_id: int, result: StringName) -> void:
	var e: Dictionary = open.get(target_id, {})
	if e.is_empty():
		return
	open.erase(target_id)
	var t := _bus.registry.get_entity(target_id)
	if t != null:
		_bus.interaction_resolved.emit(t, int(e["group"]), e["id"], result)


## A hit by the target's side on a sender ship ends the interaction.
func _on_damaged(victim: Node, attacker: Node, _amount: float) -> void:
	if open.is_empty() or not attacker is Ship:
		return
	var by := Session.record_of_ship((attacker as Ship).net_id)
	for id: int in open.keys():
		var same_side := EntityRegistry.id_of(attacker) == id or (by != null and by == Session.record_of_ship(id))
		if same_side and EntityRegistry.id_of(victim) in (open[id]["senders"] as Array):
			_end(id, &"shot")
