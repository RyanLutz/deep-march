extends Node
class_name Commander

## Server: coordinates one group of AI ships in one location instance (system-ai_commander.md §6).
## A child of the instance root. It knows only what the ships of its group detect and it only emits
## the order signals a player's fleet uses; it never moves a ship.

static var _next_group_id: int = 1

var group_id: int = 0
var faction: String = ""
var doctrine: Doctrine
var ship_ids: Array[int] = []
## target net_id → { "seen_by": {ship_id: true}, "pos": Vector3, "age": float }
var contacts: Dictionary = {}
var focus_id: int = 0
var target_destroyed := false
var tactic: Tactic = null
var phase: TacticPhase = null
var phase_time := 0.0
## Unit vector target → group, taken when the phase starts (flank bearings are off this line).
var phase_dir := Vector3.BACK
var retreating := false
var charges: Dictionary = {}   # order key → fixed goal of an OrderCharge, this phase

var _initial := 0
var _bus: LocationEventBus
var _reg: EntityRegistry
var _slots: Array = []
var _t := 0.0
var _sent: Dictionary = {}        # order key → [kind, ids, goal]
var _leaving: Dictionary = {}     # ship_id → start position of its withdraw
var _perf: Node


## A new group of `ships` (spawned under `parent`, the instance root). The commander is added after
## them, so their AI nodes are ready when it joins them to the group.
static func create(parent: Node, group_faction: String, group_doctrine: Doctrine, ships: Array) -> Commander:
	var c := Commander.new()
	c.group_id = _next_group_id
	_next_group_id += 1
	c.name = "Commander_%d" % c.group_id
	c.faction = group_faction
	c.doctrine = group_doctrine
	for s: Ship in ships:
		c.ship_ids.append(s.net_id)
	c._initial = c.ship_ids.size()
	parent.add_child.call_deferred(c)
	return c


func _ready() -> void:
	_perf = PerformanceMonitor
	_bus = LocationEventBus.of(self)
	_reg = EntityRegistry.of(self)
	_bus.contact_changed.connect(_on_contact_changed)
	_bus.ship_destroyed.connect(_on_ship_destroyed)
	var path := "res://content/formations/%s/formation.tres" % doctrine.formation
	if ResourceLoader.exists(path):
		_slots = (ResourceLoader.load(path) as FormationData).slots
	_t = fmod(group_id * 0.31, maxf(doctrine.think_s, 0.001))   # groups think on different frames
	var player_hostile := Session.records.values().any(func(r: PlayerRecord) -> bool:
		return FactionData.hostile(faction, r.faction))
	for s: Ship in members():
		if player_hostile:
			s.add_to_group("enemies")   # escorts hunt this group
		var ai := s.get_node_or_null("AIController") as AIController
		if ai != null:
			ai.join_group(group_id, doctrine.fire_on_the_move)


func _physics_process(delta: float) -> void:
	for c: Dictionary in contacts.values():
		if (c.seen_by as Dictionary).is_empty():
			c.age += delta
	phase_time += delta
	_t += delta
	if _t < doctrine.think_s:
		return
	_t -= doctrine.think_s
	think()


func think() -> void:
	_perf.begin("AI.commander")
	_think()
	_perf.end("AI.commander")


func _think() -> void:
	var alive := members()
	ship_ids.assign(alive.map(func(s: Ship) -> int: return s.net_id))
	if alive.is_empty():
		queue_free()
		return
	_update_contacts()
	_leave()
	if not retreating and doctrine.retreat != null and doctrine.retreat.check(self):
		withdraw()
	if retreating:
		send_withdraw(&"retreat", members())
		return
	_pick_focus()
	if tactic != null:
		for e in phase.ends:
			if e.condition.check(self):
				_enter_phase(e.next)
				break
	if tactic == null:
		_pick_tactic()
	if tactic == null:
		return
	var groups := _by_role(tactic, phase)
	for role: StringName in phase.orders:
		if groups.has(role):
			(phase.orders[role] as CommanderOrder).issue(self, role, groups[role])


## Give up the fight and leave the location (retreat condition, or the director ends a raid).
func withdraw() -> void:
	retreating = true
	tactic = null
	phase = null


# ─── Group state (read by orders and conditions) ───────────────────────────

func members() -> Array:
	var out: Array = []
	for id in ship_ids:
		var s := _reg.get_entity(id) as Ship
		if s != null and not s.is_queued_for_deletion():
			out.append(s)
	return out


func center() -> Vector3:
	var sum := Vector3.ZERO
	var ships := members()
	for s: Ship in ships:
		sum += _xz(s.global_position)
	return sum / maxi(ships.size(), 1)


func losses() -> float:
	return 1.0 - float(members().size()) / maxi(_initial, 1)


func has_focus() -> bool:
	return contacts.has(focus_id)


func focus_seen() -> bool:
	return has_focus() and not (contacts[focus_id].seen_by as Dictionary).is_empty()


func focus_pos() -> Vector3:
	return contacts[focus_id].pos


func distance_to_focus() -> float:
	var best := INF
	if has_focus():
		for s: Ship in members():
			best = minf(best, _xz(s.global_position).distance_to(focus_pos()))
	return best


## Distance the slowest charge of this phase still has to go (INF = no charge).
func charge_left() -> float:
	var left := -INF
	for key: StringName in charges:
		var first := INF
		for id: int in (_sent[key][1] if _sent.has(key) else []):
			var s := _reg.get_entity(id) as Ship
			if s != null:
				first = minf(first, _xz(s.global_position).distance_to(charges[key]))
		left = maxf(left, first)
	return left if left >= 0.0 else INF


func strength_ratio() -> float:
	var foe := 0.0
	for id: int in contacts:
		var t := _reg.get_entity(id) as Ship
		if t != null and not (contacts[id].seen_by as Dictionary).is_empty():
			foe += t.hull_hp + t.shield_hp
	if foe <= 0.0:
		return INF
	var own := 0.0
	for s: Ship in members():
		own += s.hull_hp + s.shield_hp
	return own / foe


func first_of_role(role: StringName) -> Ship:
	for s: Ship in members():
		if _role_of(s, tactic) == role:
			return s
	return null


# ─── Orders (the same instance-bus signals a player's fleet uses) ──────────

func send_move(key: StringName, ships: Array, goal: Vector3) -> void:
	var ids := _ids(ships)
	var old: Array = _sent.get(key, [])
	if ids.is_empty() or (not old.is_empty() and old[0] == &"move" and old[1] == ids
			and (old[2] as Vector3).distance_to(goal) <= doctrine.repath_m):
		return
	_sent[key] = [&"move", ids, goal]
	var offsets: Array = [Vector3.ZERO]
	for i in ids.size() - 1:
		offsets.append(FormationController.offset_in(_slots, i))
	_bus.request_tactical_move.emit(ids, goal, "replace")
	var far: bool = (ships[0] as Ship).global_position.distance_to(goal) >= SiteGenerator.config().cruise_auto_distance_m
	GroupMove.send(_bus, ids, offsets, ids, far)


func send_attack(key: StringName, ships: Array, target_id: int) -> void:
	var ids := _ids(ships)
	var old: Array = _sent.get(key, [])
	if ids.is_empty() or (not old.is_empty() and old[0] == &"attack" and old[1] == ids and old[2] == target_id):
		return
	_sent[key] = [&"attack", ids, target_id]
	_bus.request_tactical_attack.emit(ids, target_id, "replace")


func send_formation(key: StringName, ships: Array, anchor: Ship) -> void:
	var ids := _ids(ships)
	if ids.is_empty():
		return
	var old: Array = _sent.get(key, [])
	if old.is_empty() or old[0] != &"form" or old[1] != ids or old[2] != anchor.net_id:
		_sent[key] = [&"form", ids, anchor.net_id]
		_bus.request_tactical_stop.emit(ids)   # an attack or move order ends first
	var forward := _xz(-anchor.global_transform.basis.z).normalized()
	var frame := FormationController.frame(forward)
	for i in ids.size():
		_bus.request_formation_destination.emit(ids[i],
			_xz(anchor.global_position) + frame * FormationController.offset_in(_slots, i), forward)


func send_hold(key: StringName, ships: Array) -> void:
	var ids := _ids(ships)
	var old: Array = _sent.get(key, [])
	if ids.is_empty() or (not old.is_empty() and old[0] == &"hold" and old[1] == ids):
		return
	_sent[key] = [&"hold", ids, null]
	for s: Ship in ships:
		_bus.request_tactical_move.emit([s.net_id], _xz(s.global_position), "replace")


func send_withdraw(key: StringName, ships: Array) -> void:
	if ships.is_empty():
		return
	var from := Vector3.ZERO
	for c: Dictionary in contacts.values():
		from += c.pos
	var c0 := center()
	var away := c0 - from / contacts.size() if not contacts.is_empty() else c0
	away = away.normalized() if away.length() > 0.001 else Vector3.FORWARD
	for s: Ship in ships:
		if not _leaving.has(s.net_id):
			_leaving[s.net_id] = _xz(s.global_position)
	var old: Array = _sent.get(key, [])
	if old.is_empty() or old[0] != &"move" or old[1] != _ids(ships):   # one goal, not a moving one
		send_move(key, ships, c0 + away * _location_radius())


## Withdrawing ships far enough from their start (or at the edge) leave the location.
func _leave() -> void:
	var gone: Array = []
	for id: int in _leaving.keys():
		var s := _reg.get_entity(id) as Ship
		if s == null:
			_leaving.erase(id)
			continue
		var p := _xz(s.global_position)
		if p.distance_to(_leaving[id]) >= doctrine.leave_distance_m or p.length() >= _location_radius() - 1.0:
			gone.append(id)
			_leaving.erase(id)
			ship_ids.erase(id)
			_initial -= 1   # left, not lost
			s.queue_free()
	if not gone.is_empty():
		_bus.group_withdrew.emit(group_id, gone)


func _location_radius() -> float:
	var inst := get_parent() as LocationInstance
	return LocationDirectory.radius_of(inst.definition if inst != null else null)


# ─── Contacts and choices ──────────────────────────────────────────────────

func _on_contact_changed(ship_id: int, target_id: int, seen: bool) -> void:
	if not ship_id in ship_ids:
		return
	var c: Dictionary = contacts.get(target_id, {})
	var t := _reg.get_entity(target_id) as Node3D
	if c.is_empty():
		if not seen or t == null:
			return
		c = { "seen_by": {}, "pos": _xz(t.global_position), "age": 0.0 }
		contacts[target_id] = c
	if t != null:
		c.pos = _xz(t.global_position)
	if seen:
		c.seen_by[ship_id] = true
		c.age = 0.0
	else:
		c.seen_by.erase(ship_id)


func _on_ship_destroyed(ship: Node, _pos: Vector3, _faction: String) -> void:
	var id := EntityRegistry.id_of(ship)
	for c: Dictionary in contacts.values():
		c.seen_by.erase(id)   # a dead ship sees nothing
	if contacts.erase(id) and id == focus_id:
		target_destroyed = true


func _update_contacts() -> void:
	for id: int in contacts.keys():
		var c: Dictionary = contacts[id]
		for sid: int in (c.seen_by as Dictionary).keys():
			if not sid in ship_ids:
				c.seen_by.erase(sid)
		var t := _reg.get_entity(id) as Node3D
		if t == null or t.is_queued_for_deletion():
			contacts.erase(id)
		elif not (c.seen_by as Dictionary).is_empty():
			c.pos = _xz(t.global_position)
		elif c.age > doctrine.memory_s:
			contacts.erase(id)


## Keeps the target while the group knows it; a new one by the doctrine priorities, seen first.
func _pick_focus() -> void:
	if focus_seen():
		return
	var from := center()
	var best := 0
	var best_key: Array = []
	for id: int in contacts:
		var t := _reg.get_entity(id) as Ship
		var k: Array = [(contacts[id].seen_by as Dictionary).is_empty()]
		for p in doctrine.target_priorities:
			match p:
				"nearest": k.append(from.distance_to(contacts[id].pos))
				"weakest": k.append(t.hull_hp + t.shield_hp)
				"armed": k.append(t.get_hardpoints().is_empty())
				"cargo": k.append(t.cargo_volume <= 0.0)
		if best == 0 or k < best_key:
			best = id
			best_key = k
	focus_id = best


func _pick_tactic() -> void:
	var best: Tactic = null
	for t in doctrine.tactics:
		if (best != null and t.weight <= best.weight) or not t.start.all(func(c: CommanderCondition) -> bool: return c.check(self)):
			continue
		var groups := _by_role(t, t.phases[0])
		# Eligible: every role its first phase names has a ship.
		if not groups.is_empty() and t.phases[0].orders.keys().all(func(r: StringName) -> bool:
				return r == Doctrine.ANY_ROLE or groups.has(r)):
			best = t
	if best == null:
		return
	tactic = best
	_enter_phase(best.phases[0].id)


## A phase of the current tactic; &"" ends the tactic and releases the ships.
func _enter_phase(id: StringName) -> void:
	phase = null
	if id != &"":
		for p in tactic.phases:
			if p.id == id:
				phase = p
	phase_time = 0.0
	target_destroyed = false
	_sent.clear()   # another phase may have given these ships other orders since
	charges.clear()
	if phase == null:
		tactic = null
		var ids := _ids(members())
		_leaving.clear()
		_bus.request_tactical_stop.emit(ids)
		return
	var from := center() - (focus_pos() if has_focus() else Vector3.ZERO)
	phase_dir = from.normalized() if from.length() > 0.001 else Vector3.BACK


## Role → ships for one phase. A ship takes its first tag that the tactic names, else the default
## role; a role the phase does not name falls under "*".
func _by_role(t: Tactic, p: TacticPhase) -> Dictionary:
	var out: Dictionary = {}
	for s: Ship in members():
		var role := _role_of(s, t)
		if not p.orders.has(role):
			if not p.orders.has(Doctrine.ANY_ROLE):
				continue
			role = Doctrine.ANY_ROLE
		out.get_or_add(role, []).append(s)
	return out


func _role_of(s: Ship, t: Tactic) -> StringName:
	var def: ShipDefinition = ContentRegistry.get_ship(s.class_id)
	if def != null:
		for tag in def.roles:
			for p in t.phases:
				if p.orders.has(tag) or p.orders.values().any(func(o: CommanderOrder) -> bool:
						return o is OrderFormUp and (o as OrderFormUp).on_role == tag):
					return tag
	return doctrine.default_role


static func _ids(ships: Array) -> Array:
	return ships.map(func(s: Ship) -> int: return s.net_id)


static func _xz(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
