extends Node
class_name AIController

## Behavior node (system-ai_behavior.md; the spec's AIBehavior): state machine, detection,
## aim prediction and fire decisions. It produces one goal per frame on its sibling AIPilot,
## which flies the ship (system-ai_pilot.md). Every simulated ship has both. On the player
## ship this node is attack-only: no detection, no wander, only TACTICAL_ATTACK.
## Stance rules (system-ai_behavior.md §4.1): autonomous engagement (PURSUE / ENGAGE) only on
## the stance's terms; while engaging, the pilot flies this node's goal instead of the move
## order or formation slot, which it keeps and returns to when the engagement ends.

# ─── State Machine ─────────────────────────────────────────────────────────
enum State { IDLE, PURSUE, ENGAGE, FLEE, REGROUP, SEARCH, ORBIT, TACTICAL_ATTACK }

var _current_state: State = State.IDLE

# ─── References ────────────────────────────────────────────────────────────
var profile: AIProfile = null
var _is_player: bool = false
var _pilot: AIPilot = null

# ─── Detection ─────────────────────────────────────────────────────────────
var _contacts: Array[Node3D] = []     # bodies in detection_groups inside DetectionVolume
var _attackers: Dictionary = {}       # Node3D → true: hit this ship (Defensive self-defence)
var _target: Node3D = null

# ─── Tactical ─────────────────────────────────────────────────────────────
var _tactical_target: Node3D = null

# ─── Patrol ────────────────────────────────────────────────────────────────
var _spawn_position: Vector3 = Vector3.ZERO
var _wander_target: Vector3 = Vector3.ZERO
var _wander_pause_timer: float = 0.0
## Traffic route (system-ai_behavior.md §5, system-sites_traffic.md): set at spawn. Non-empty: IDLE
## flies the nodes in a loop instead of wandering, around obstacles, and stops route_dwell[i] seconds
## at node i.
var route: Array[Vector3] = []
var route_dwell: Array[float] = []
var route_index: int = 0
var _leg := PackedVector3Array()   # waypoints to route[route_index]; last = the stop point
var _dwell_left := -1.0            # < 0: not stopped yet at the current node

# ─── Engage ────────────────────────────────────────────────────────────────
var _circle_direction: float = 1.0

# ─── Cached services ──────────────────────────────────────────────────────
var _perf: Node
var _event_bus: Node
## Effective stance pushed by the owner's StanceController (ship_stance_changed).
## A ship with no owner (hostile / neutral AI) has no stance and acts as AGGRESSIVE.
enum Stance { HOLD_FIRE, DEFENSIVE, AGGRESSIVE }   # = StanceController.Stance
var _stance: int = Stance.AGGRESSIVE
const _BALANCE = preload("res://core/resources/default_balance.tres")

## Physics layer 9 ("player_ships" in project.godot): player ships are on it as well as
## layer 1, and AI detection volumes look only at it (system-ai_behavior.md §9, P7).
const PLAYER_DETECT_LAYER := 1 << 8

## AI group of this ship (system-ai_commander.md), 0 = none. A group ship takes hostiles from the faction
## relations (not profile.detection_groups) and reports contacts to its Commander.
var group_id: int = 0
var _fires_moving := false   # group doctrine fire_on_the_move
var _scan_t := 0.0   # group ship: time to the next contact scan
var _sensor_factor := 1.0   # share of detection_range: below 1 while the sensors are off
## Fire groups (0-based) this ship fires under an attack order (system-ai_commander.md §12 Tools).
var _fire_groups: Array[int] = [0]
## Group ship: a commander move ended here; it holds and starts no fight until a stop (§12 Held ships).
var _held := false

## Live non-player AI controllers. Feeds the canonical AIController.active_count metric.
static var _active_ai_count: int = 0

# ─── Skill state (system-ai/system-pilots.md §5) ──────────────────────────
var _rng := RandomNumberGenerator.new()
var _rng_seed := 0
var _noticed: Node3D = null    # contact the pilot reacts to
var _react_t := 0.0            # delay left before it acts on a new target or order
var _aim_from := 0.0           # aim error, -1..1: a smooth walk between random values
var _aim_to := 0.0
var _aim_t := 0.0
var _aim_error := 0.0          # radians
var _aligned_t := 0.0          # time on target
var _under_fire := 0.0         # time left of "under fire"
var _evade_wait := 0.0
var _jink := 1.0
var _jink_t := 0.0
var _tool_t := 0.0             # delay left before a newly ordered fire group (a tool) fires
var _tool_groups: Array[int] = []


func _exit_tree() -> void:
	if _perf and not _is_player:
		_active_ai_count -= 1
		_perf.set_count("AIController.active_count", _active_ai_count)


func _ready() -> void:
	_perf = PerformanceMonitor
	_event_bus = LocationEventBus.of(self)

	var ship := get_parent() as Ship
	_pilot = ship.get_node_or_null("AIPilot") as AIPilot if ship != null else null
	_is_player = ship.is_player if ship != null else false
	if not _is_player:
		_active_ai_count += 1
		_perf.set_count("AIController.active_count", _active_ai_count)
	_spawn_position = ship.global_position if ship != null else Vector3.ZERO
	_spawn_position.y = 0.0

	if _event_bus:
		_event_bus.request_tactical_attack.connect(_on_request_tactical_attack)
		_event_bus.request_tactical_stop.connect(_on_request_tactical_stop)
		_event_bus.request_tactical_move.connect(_on_request_tactical_move)
		_event_bus.request_fire_groups.connect(_on_request_fire_groups)
		_event_bus.request_cruise.connect(func(id: int, dest: Vector3) -> void: _on_request_tactical_move([id], dest, ""))
		_event_bus.request_gate_pass.connect(func(id: int, _p: Array) -> void: _on_request_tactical_move([id], Vector3.ZERO, ""))
		_event_bus.request_work_goal.connect(_on_dock_goal)   # a mining order ends an attack order too
		_event_bus.navigation_order_completed.connect(_on_order_completed)
		_event_bus.ship_stance_changed.connect(func(id: int, stance: int) -> void:
			if id == EntityRegistry.id_of(get_parent()):
				_stance = stance)
		if not _is_player:
			_event_bus.ship_damaged.connect(_on_ship_damaged)

	# Combat-only init: detection, wander target.
	if not _is_player:
		var detection := ship.get_node_or_null("DetectionVolume")
		if detection:
			detection.body_entered.connect(_on_detection_volume_body_entered)
			detection.body_exited.connect(_on_detection_volume_body_exited)
			# Groups are set after spawn_ship returns: fleet ships hunt enemies (any body).
			(func() -> void:
				if is_instance_valid(detection) and ship.is_in_group("player_fleet"):
					detection.collision_mask = 1).call_deferred()
		_pick_new_wander_target()
		_current_state = State.IDLE


# ─── Public API ────────────────────────────────────────────────────────────

## True while a tactical move (pilot) or a tactical attack (this node) drives the ship;
## the command applier cancels it on direct pilot control (N-20).
func has_tactical_order() -> bool:
	return (_pilot != null and _pilot.has_tactical_order()) or _current_state == State.TACTICAL_ATTACK


## Captured by boarding (system-crew_and_boarding.md §4): out of the AI group. A player fleet ship scans with
## its detection volume like every fleet ship and takes the fleet profile (`fleet` null = keep the profile).
func leave_group(fleet: AIProfile) -> void:
	group_id = 0
	_held = false
	_contacts.clear()
	_attackers.clear()
	if fleet != null:
		profile = fleet
		if _pilot != null:
			_pilot.profile = fleet
	var detection := get_parent().get_node_or_null("DetectionVolume") as Area3D
	if detection and fleet != null:
		detection.monitoring = true
		detection.collision_mask = 1


func join_group(id: int, fires_moving := false) -> void:
	group_id = id
	_fires_moving = fires_moving
	_contacts.clear()
	_attackers.clear()
	var detection := get_parent().get_node_or_null("DetectionVolume") as Area3D
	if detection:   # a group ship scans instead: volumes that overlap every ship cost the physics step
		detection.monitoring = false
		detection.collision_mask = 0
	# Spread the scans of a group over different frames.
	_scan_t = fmod(EntityRegistry.id_of(get_parent()) * 0.037, _BALANCE.ai_group_scan_sec)


## Group ship: the ships inside detection_range (same radius as the DetectionVolume of other ships).
func _scan_contacts() -> void:
	var me := get_parent() as Node3D
	var near := EntityRegistry.of(self).query_radius(&"ship", me.global_position, profile.detection_range * _sensor_factor)
	for i in range(_contacts.size() - 1, -1, -1):
		if not is_instance_valid(_contacts[i]):
			_contacts.remove_at(i)
		elif not _contacts[i] in near:
			_on_detection_volume_body_exited(_contacts[i])
	for s: Node3D in near:
		_on_detection_volume_body_entered(s)   # adds a new hostile only


## A group ship under a move order does not start a fight on its own: the order comes first.
func _ordered() -> bool:
	return group_id != 0 and (_held or (_pilot != null and _pilot.has_tactical_order()))


# ─── Physics Process ───────────────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	if _pilot == null:
		return
	var me := get_parent() as Ship
	if not me.ai_can_fly():   # no pilot: nobody flies or fires (system-pilots.md §6)
		if _current_state != State.IDLE:
			_transition_to(State.IDLE)
		_set_fire(false)
		return
	_update_skill(delta, me)
	_apply_sensors()
	if group_id != 0:
		_scan_t -= delta
		if _scan_t <= 0.0:
			_scan_t += _BALANCE.ai_group_scan_sec
			_scan_contacts()
	if _current_state == State.TACTICAL_ATTACK and _pilot.has_override():
		return   # a Fleet Command goal flies the ship (system-ai_pilot.md §5)
	if _is_player and _current_state != State.TACTICAL_ATTACK:
		return
	if _pilot.has_dock_goal() and (_current_state == State.PURSUE or _current_state == State.ENGAGE):
		_transition_to(State.IDLE)   # a fight must not hold a lane (system-docking.md §11.1)
	_perf.begin("AIController.state_updates")
	match _current_state:
		State.IDLE:             _idle_process(delta)
		State.PURSUE:           _pursue_process(delta)
		State.ENGAGE:           _engage_process(delta)
		State.TACTICAL_ATTACK:  _tactical_attack_process(delta)
	_perf.end("AIController.state_updates")


## Sensors off: the detection range shrinks and a lock outside it drops
## (system-tethers_and_disruption.md §3).
func _apply_sensors() -> void:
	var ship := get_parent() as Ship
	var f := 1.0 if ship.has_lock() else ship.systems.cfg.sensor_range_fraction
	if f == _sensor_factor or profile == null:
		return
	_sensor_factor = f
	var detection := ship.get_node_or_null("DetectionVolume") as Area3D
	if detection and group_id == 0:   # the exit signals drop the contacts outside the new radius
		((detection.get_child(0) as CollisionShape3D).shape as SphereShape3D).radius = profile.detection_range * f
	elif group_id != 0:
		_scan_contacts()


# ─── State: IDLE ───────────────────────────────────────────────────────────

func _idle_process(delta: float) -> void:
	var t := _pick_target()
	if t != null:
		if t != _noticed and _noticed == null:
			_react_t = (get_parent() as Ship).skill().reaction_s
		_noticed = t
		if _react_t <= 0.0:
			_noticed = null
			_target = t
			_transition_to(State.PURSUE)
			return
	else:
		_noticed = null
	if _fires_moving:
		_fire_ahead()
	if _pilot.has_override():
		return   # move order / formation flies the ship; IDLE only watches for contacts

	if _held:
		_pilot.set_reach(_spawn_position, profile.wander_thrust_fraction, profile.wander_arrival_distance)
		return
	if not route.is_empty():
		_fly_route(delta)
		return

	if _wander_pause_timer > 0.0 and _pilot.goal_arrived():
		_wander_pause_timer -= delta
		if _wander_pause_timer <= 0.0:
			_pick_new_wander_target()
		return
	_pilot.set_reach(_wander_target, profile.wander_thrust_fraction, profile.wander_arrival_distance)


## Under a move order: fire at any contact ahead, inside engage_distance. The pilot keeps the flight.
func _fire_ahead() -> void:
	var ship := get_parent() as Ship
	var on_target := false
	if _ordered():
		for c in _contacts:
			if not is_instance_valid(c):
				continue
			var to := (_predict_aim_position(c) - ship.global_position) * Vector3(1, 0, 1)
			if to.length() <= profile.engage_distance and _in_fire_angle(ship, to):
				on_target = true
				break
	_set_fire(_held_on_target(ship, on_target), 0.0, true)


func _in_fire_angle(ship: Ship, to: Vector3) -> bool:
	return to.length() > 0.001 and (-ship.transform.basis.z).angle_to(to) <= deg_to_rad(ship.skill().fire_angle_deg)


## Fire control: the pilot fires after `fire_hold_s` on target.
func _held_on_target(ship: Ship, on_target: bool) -> bool:
	_aligned_t = _aligned_t + get_physics_process_delta_time() if on_target else 0.0
	return on_target and _aligned_t >= ship.skill().fire_hold_s


## Timers, the aim wander and the jink of this ship's pilot.
func _update_skill(delta: float, ship: Ship) -> void:
	var skill := ship.skill()
	var seed_value := int(ship.pilot.get("seed", 0))
	if seed_value != _rng_seed:
		_rng_seed = seed_value
		_rng.seed = seed_value
		_aim_to = _rng.randf_range(-1.0, 1.0)
	_react_t = maxf(_react_t - delta, 0.0)
	_tool_t = maxf(_tool_t - delta, 0.0)
	_aim_t += delta
	if _aim_t >= skill.aim_drift_s:
		_aim_t = 0.0
		_aim_from = _aim_to
		_aim_to = _rng.randf_range(-1.0, 1.0)
	_aim_error = lerpf(_aim_from, _aim_to, smoothstep(0.0, 1.0, _aim_t / maxf(skill.aim_drift_s, 0.001))) \
			* deg_to_rad(skill.aim_error_deg)
	_under_fire = maxf(_under_fire - delta, 0.0)
	_evade_wait = maxf(_evade_wait - delta, 0.0)
	_jink_t -= delta
	if _jink_t <= 0.0:
		_jink_t = _rng.randf_range(Pilots.CFG.jink_min_s, Pilots.CFG.jink_max_s)
		_jink = -_jink
	_pilot.jink = _jink * skill.evasion if _under_fire > 0.0 and _evade_wait <= 0.0 else 0.0


## Route leg: detour waypoints are passed within the arrival distance; the stop point (the node,
## pushed out of any station or asteroid circle) is reached and held for the node's dwell.
func _fly_route(delta: float) -> void:
	if _leg.is_empty():
		_plan_leg()
	var p := (get_parent() as Node3D).global_position * Vector3(1, 0, 1)
	if _leg.size() > 1 and p.distance_to(_leg[0]) < profile.wander_arrival_distance:
		_leg.remove_at(0)
	elif _leg.size() == 1 and _pilot.goal_arrived():
		if _dwell_left < 0.0:
			_dwell_left = route_dwell[route_index] if route_index < route_dwell.size() else 0.0
		_dwell_left -= delta
		if _dwell_left <= 0.0:
			route_index = (route_index + 1) % route.size()
			_plan_leg()
	_pilot.set_reach(_leg[0], profile.wander_thrust_fraction, profile.wander_arrival_distance)


func _plan_leg() -> void:
	_dwell_left = -1.0
	var p := (get_parent() as Node3D).global_position * Vector3(1, 0, 1)
	var obs := GroupPath.obstacles(EntityRegistry.of(self), _BALANCE.group_obstacle_min_radius)
	var node := route[route_index]
	var stop := GroupPath.push_out(node + (p - node).normalized() * 0.01, obs, _BALANCE.group_path_clearance)
	_leg = GroupPath.plan(p, stop, obs, _BALANCE.group_path_clearance, _BALANCE.group_path_max_depth)


func _pick_new_wander_target() -> void:
	var angle := randf() * TAU
	var dist: float = randf() * float(profile.wander_radius)
	_wander_target = _spawn_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
	_wander_pause_timer = randf_range(
		profile.wander_pause_min,
		profile.wander_pause_max
	)


# ─── State: PURSUE ─────────────────────────────────────────────────────────

func _pursue_process(_delta: float) -> void:
	if not _keeps_target():
		_transition_to(State.IDLE)
		return

	var ship := get_parent() as RigidBody3D
	var dist_to_target := ship.global_position.distance_to(_target.global_position)

	if dist_to_target <= profile.engage_distance:
		_transition_to(State.ENGAGE)
		return

	_pilot.set_reach(_target.global_position, profile.pursue_thrust_fraction, -1.0,
		_velocity_of(_target), _target.global_position)


# ─── State: ENGAGE ──────────────────────────────────────────────────────────

func _engage_process(_delta: float) -> void:
	if not _keeps_target():
		_transition_to(State.IDLE)
		return
	_attack(_target)


# ─── Stance rules (system-ai_behavior.md §4.1) ─────────────────────────────

## May the stance engage this contact on its own?
func _allows(body: Node3D) -> bool:
	match _stance:
		Stance.AGGRESSIVE: return true
		Stance.DEFENSIVE: return _attackers.has(body)
	return false   # HOLD_FIRE


## The nearest contact the stance allows, or null.
func _pick_target() -> Node3D:
	if _stance == Stance.HOLD_FIRE or _contacts.is_empty() or _ordered() or (_pilot != null and _pilot.has_dock_goal()):
		return null
	var p := (get_parent() as Node3D).global_position
	var best: Node3D = null
	var best_d := INF
	for c in _contacts:
		if is_instance_valid(c) and _allows(c):
			var d := p.distance_squared_to(c.global_position)
			if d < best_d:
				best_d = d
				best = c
	return best


## PURSUE / ENGAGE go on while the target lives, is in contact (B-3), the stance allows it,
## and the ship is inside its leash.
func _keeps_target() -> bool:
	if not is_instance_valid(_target) or _target not in _contacts or not _allows(_target) or _ordered():
		return false
	var ship := get_parent() as Node3D
	return ship.global_position.distance_to(_spawn_position) <= profile.leash_range


# ─── State: TACTICAL_ATTACK ───────────────────────────────────────────────

func _tactical_attack_process(_delta: float) -> void:
	if not is_instance_valid(_tactical_target):
		_tactical_target = null
		_transition_to(State.IDLE)
		if _event_bus:
			_event_bus.navigation_order_completed.emit(EntityRegistry.id_of(get_parent()))
		return
	_attack(_tactical_target)


## ENGAGE / TACTICAL_ATTACK: MAINTAIN_DISTANCE goal around the target, aim with lead, fire.
func _attack(target: Node3D) -> void:
	if _react_t > 0.0:   # a new order: the pilot does not act yet
		_set_fire(false)
		return
	var ship := get_parent() as Ship
	var predicted_pos := _predict_aim_position(target)
	_pilot.set_maintain(target.global_position, _velocity_of(target),
		float(profile.preferred_engage_distance), float(profile.engage_thrust_fraction),
		_circle_direction, predicted_pos)

	# An explicit attack order overrides Hold Fire (user 2026-11-28, system-ai_behavior.md §4.1):
	# Hold Fire only stops the ship from starting a fight on its own.
	if _should_hold_fire() and _current_state != State.TACTICAL_ATTACK:
		_set_fire(false)
		return
	var to_predicted := predicted_pos - ship.global_position
	to_predicted.y = 0.0
	# Sensors off: an ordered target outside the reduced range has no lock. The order stays.
	if not ship.has_lock() and to_predicted.length() > profile.detection_range * _sensor_factor:
		_set_fire(false)
		return
	_set_fire(_held_on_target(ship, _in_fire_angle(ship, to_predicted)), to_predicted.length(), true)


## Fire (or stop) the fire groups of the current order; the other groups stay off. With a target
## distance, a group fires only when one of its weapons reaches it (system-ai_behavior.md §7).
## `keep_charge`: a group with a charging weapon stays held, so that it fires at full charge.
func _set_fire(on: bool, distance := 0.0, keep_charge := false) -> void:
	var ship := get_parent() as Ship
	for i in ship.input_fire.size():
		ship.input_fire[i] = i in _fire_groups and not (_tool_t > 0.0 and i in _tool_groups) \
				and (on and distance <= _group_range(ship, i) or keep_charge and _group_charges(ship, i))


func _group_charges(ship: Ship, i: int) -> bool:
	return ship.get_hardpoints().any(func(hp: HardpointComponent) -> bool:
		return i in hp.fire_groups and hp.get_weapon().is_charging())


## Longest weapon range of fire group `i` (0-based); INF when the group has no weapon.
func _group_range(ship: Ship, i: int) -> float:
	var r := -1.0
	for hp: HardpointComponent in ship.get_hardpoints():
		if i in hp.fire_groups:
			r = maxf(r, hp.get_weapon().reach())
	return INF if r < 0.0 else r


func _on_request_fire_groups(ship_ids: Array, groups: Array) -> void:
	if EntityRegistry.id_of(get_parent()) in ship_ids:
		var next := groups.map(func(g: int) -> int: return g - 1)
		# A group that the order adds holds tools (EMP, grapple): the pilot needs time (system-pilots.md §5).
		_tool_groups.assign(next.filter(func(g: int) -> bool: return not g in _fire_groups))
		_tool_t = (get_parent() as Ship).skill().tool_delay_s
		_fire_groups.assign(next)


static func _velocity_of(n: Node3D) -> Vector3:
	var v: Vector3 = n.linear_velocity if n is RigidBody3D else Vector3.ZERO
	v.y = 0.0
	return v


# ─── Signal Handlers ──────────────────────────────────────────────────────

func _on_request_tactical_stop(ship_ids: Array) -> void:
	var ship := get_parent() as Node3D
	if EntityRegistry.id_of(ship) not in ship_ids:
		return
	# A stopped fleet ship (also an escort removed from the queue, B-4) holds where it is.
	if ship.is_in_group("player_fleet") or group_id != 0:
		_spawn_position = Vector3(ship.global_position.x, 0.0, ship.global_position.z)
		if _current_state == State.IDLE:
			_pick_new_wander_target()
	_held = false
	_end_tactical_attack()


func _end_tactical_attack() -> void:
	if _current_state == State.TACTICAL_ATTACK:
		_tactical_target = null
		_transition_to(State.IDLE)


## A move order replaces an attack order (system-ai_pilot.md §5 as built).
func _on_request_tactical_move(ship_ids: Array, _destination: Vector3, _queue_mode: String) -> void:
	if EntityRegistry.id_of(get_parent()) in ship_ids:
		_held = group_id != 0
		_end_tactical_attack()


## A dock goal or a work goal ends an attack order (the pilot clears move orders itself).
func _on_dock_goal(ship_id: int, goal: Dictionary) -> void:
	if not goal.is_empty() and ship_id == EntityRegistry.id_of(get_parent()):
		_end_tactical_attack()


## F4: a fleet ship stays where its order ended (system-ai_behavior.md §5): the wander
## anchor moves there.
func _on_order_completed(ship_id: int) -> void:
	var ship := get_parent() as Node3D
	if ship_id != EntityRegistry.id_of(ship) or not (ship.is_in_group("player_fleet") or group_id != 0):
		return
	_spawn_position = Vector3(ship.global_position.x, 0.0, ship.global_position.z)
	if _current_state == State.IDLE:
		_pick_new_wander_target()


func _on_request_tactical_attack(ship_ids: Array, target_id: int, _queue_mode: String) -> void:
	var my_id := EntityRegistry.id_of(get_parent())
	if my_id not in ship_ids:
		return
	var target_node := EntityRegistry.of(self).get_entity(target_id)
	if target_node == null:
		return
	if _current_state == State.TACTICAL_ATTACK and target_node == _tactical_target:
		return   # B-2: repeat order (Defensive fan-out on every hit): keep state and circle
	_tactical_target = target_node as Node3D
	_transition_to(State.TACTICAL_ATTACK)
	_react_t = (get_parent() as Ship).skill().reaction_s


## Defensive self-defence: remember who hit this ship (system-ai_behavior.md §4.1).
func _on_ship_damaged(victim: Node, attacker: Node, _amount: float) -> void:
	if victim == get_parent():
		if _under_fire <= 0.0:
			_evade_wait = (get_parent() as Ship).skill().reaction_s
		_under_fire = Pilots.CFG.under_fire_s
	if victim == get_parent() and attacker is Node3D and _in_groups(attacker):
		_attackers[attacker] = true


# ─── Stance ───────────────────────────────────────────────────────────────

func _should_hold_fire() -> bool:
	# StanceController.Stance.HOLD_FIRE == 0
	return _stance == 0


# ─── Aim Prediction ────────────────────────────────────────────────────────

func _predict_aim_position(target: Node3D) -> Vector3:
	var ship := get_parent() as RigidBody3D
	var to_target := target.global_position - ship.global_position
	to_target.y = 0.0
	var distance := to_target.length()

	var speed := _shot_speed(ship as Ship)
	if speed <= 0.0:   # no shot to lead: only the aim error
		return ship.global_position + (target.global_position - ship.global_position).rotated(Vector3.UP, _aim_error)

	# A shot keeps the shooter's velocity: lead with the velocity relative to the shooter (§8).
	var travel_time := distance / speed
	var rel_vel: Vector3 = _velocity_of(target) - ship.linear_velocity
	var predicted: Vector3 = target.global_position + rel_vel * travel_time * (ship as Ship).skill().lead_factor
	var out := ship.global_position + (predicted - ship.global_position).rotated(Vector3.UP, _aim_error)
	out.y = 0.0
	return out


# ─── Detection ─────────────────────────────────────────────────────────────

func _in_groups(body: Node) -> bool:
	if group_id != 0:
		return body is Ship and FactionData.hostile((get_parent() as Ship).faction, (body as Ship).faction)
	for g in profile.detection_groups:
		if body.is_in_group(g):
			return true
	return false


func _on_detection_volume_body_entered(body: Node3D) -> void:
	if body != get_parent() and body not in _contacts and _in_groups(body):
		_contacts.append(body)
		if group_id != 0:
			_event_bus.contact_changed.emit(EntityRegistry.id_of(get_parent()), EntityRegistry.id_of(body), true)


func _on_detection_volume_body_exited(body: Node3D) -> void:
	if group_id != 0 and body in _contacts and _event_bus and is_instance_valid(body):
		_event_bus.contact_changed.emit(EntityRegistry.id_of(get_parent()), EntityRegistry.id_of(body), false)
	_contacts.erase(body)   # contact lost: PURSUE / ENGAGE end next frame (B-3)
	if not is_instance_valid(body) or body.is_queued_for_deletion():
		_attackers.erase(body)


# ─── State Transitions ─────────────────────────────────────────────────────

func _transition_to(new_state: State) -> void:
	var old_state := _current_state
	_on_exit_state(_current_state)
	_current_state = new_state
	_on_enter_state(new_state)
	if new_state == State.IDLE and (old_state == State.PURSUE or old_state == State.ENGAGE):
		_event_bus.ai_target_lost.emit(EntityRegistry.id_of(get_parent()))
	_event_bus.ai_state_changed.emit(
		EntityRegistry.id_of(get_parent()),
		State.keys()[old_state],
		State.keys()[new_state])


func _on_enter_state(state: State) -> void:
	# Engagement outranks the move order / formation slot, which the pilot keeps (§4.1).
	if _pilot != null:
		_pilot.engaging = state == State.PURSUE or state == State.ENGAGE
	match state:
		State.IDLE:
			_pick_new_wander_target()
			_leg.clear()   # a route ship plans its leg again from where it is
		State.PURSUE:
			if group_id != 0:   # a group roams: the leash starts where the engagement does
				_spawn_position = (get_parent() as Node3D).global_position * Vector3(1, 0, 1)
			_event_bus.ai_target_acquired.emit(EntityRegistry.id_of(get_parent()), EntityRegistry.id_of(_target))
		State.ENGAGE:
			_circle_direction = 1.0 if randf() > 0.5 else -1.0
		State.TACTICAL_ATTACK:
			_circle_direction = 1.0 if randf() > 0.5 else -1.0


func _on_exit_state(_state: State) -> void:
	# Clear fire inputs and the pilot goal on leaving any state
	if get_parent() is Ship:
		_set_fire(false)
	if _pilot != null:
		_pilot.clear_goal()


# ─── Helpers ───────────────────────────────────────────────────────────────

## Muzzle speed of the slowest travelling shot in the order's fire groups; 0 = no shot to lead (§8).
func _shot_speed(ship: Ship) -> float:
	var speed := INF
	for hp: HardpointComponent in ship.get_hardpoints():
		var w := hp.get_weapon()
		if w.shot_speed() > 0.0 and _fire_groups.any(func(g: int) -> bool: return g in hp.fire_groups):
			speed = minf(speed, w.shot_speed())
	return 0.0 if speed == INF else speed
