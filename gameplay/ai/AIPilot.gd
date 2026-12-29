extends Node
class_name AIPilot

## Flight intelligence on every simulated ship (system-ai_pilot.md). Reads the ship's
## position, velocity and heading plus one goal, and writes input_forward / input_strafe /
## input_aim_target. Goal priority: EMERGENCY_BRAKE > tactical REACH_POSITION >
## HOLD_FORMATION > behavior goal (set each frame by the sibling AIController). While the
## behavior engages on its own (`engaging`, system-ai_behavior.md §4.1) its goal outranks the
## order and the formation slot, which are kept and resumed after.
## Algorithm: system-ai_pilot.md §6 "As built". Group moves (F4, §4.1): a tactical order can
## be a group leader path (waypoints around obstacles, speed limit) or a follower slot around
## the leader (with local avoidance).

enum Goal { NONE, REACH_POSITION, MAINTAIN_DISTANCE }
## Group leader state as a follower sees it (lead_state).
enum Lead { ACTIVE, ARRIVED, ENDED }

var profile: AIProfile = null
## Set by AIController in PURSUE / ENGAGE (system-ai_pilot.md §5, priority 1b).
var engaging := false
## Strafe jink under fire, -1..1 (system-ai/system-pilots.md §5). Set by AIController.
var jink := 0.0

const _BALANCE = preload("res://core/resources/default_balance.tres")

var _ship: Ship
var _bus: Node
var _perf: Node
var _id: int = 0

# ─── Fleet Command goals (priorities 1–3) ─────────────────────────────────
var _brake := false
var _order := false
var _order_dest := Vector3.ZERO
var _formation := false
var _slot := Vector3.ZERO
var _slot_vel := Vector3.ZERO
var _slot_mid := Vector3.INF   # last raw push-to-push velocity (INF = none)
var _slot_facing := Vector3.ZERO
var _slot_age := 0.0        # seconds since the last push
var _push_interval := 0.0   # seconds between the last two pushes

# ─── Group move (F4; part of the tactical order) ──────────────────────────
var _gid := 0                         # group of the current order (0 = plain order)
var _path := PackedVector3Array()     # leader: remaining points, last = destination
var _seg_from := Vector3.ZERO         # leader: start of the current segment
var _cap := INF                       # leader: speed limit
var _arrived_gid := 0                 # leader: last group it brought to the destination
var _lead_id := 0                     # follower: leader net_id (0 = leader or plain order)
var _offset := Vector3.ZERO           # follower: slot offset, leader frame
var _heading := Vector3.ZERO          # leader: path heading; follower: last read from the leader
var _fixed := false                   # follower: the slot is fixed in _order_dest
var _dodge := Vector3.INF             # follower: avoidance point (INF = none)
var _check_t := 0.0                   # leader re-plan / follower avoidance timer
var _gate_pass := false               # the order is an auto fly-through of a gate ring

# ─── Work goal (system-ai_pilot.md §4.3; part of the tactical order) ───────
var _work: Dictionary = {}            # {point, aim} from request_work_goal ({} = none)
var _work_there := false              # arrived: holds the point

# ─── Dock goal (DOCK_APPROACH, system-docking.md §11.1) ───────────────────
var _dock: Dictionary = {}                # goal from request_dock_goal ({} = none)
var _dock_path := PackedVector3Array()    # group path of the current leg (last = its end point)
var _dock_in := false                     # lane mode: past the mouth, driving in to the hold point
var _dock_t := 0.0                        # re-plan timer

# ─── Behavior goal (priority 4) ───────────────────────────────────────────
var _goal: Goal = Goal.NONE
var _goal_pos := Vector3.ZERO
var _goal_vel := Vector3.ZERO
var _goal_frac := 0.0
var _goal_arrival := 0.0
var _goal_dist := 0.0
var _goal_circle := 0.0
var _goal_aim: Variant = null   # Vector3 = behavior owns the aim
var _goal_arrived := false

# ─── Cruise sources (system-cruise.md) ────────────────────────────────────
var _manual_cruise := false   # the pilot's toggle: pilot thrust does not end it
var _spool := 0.0             # manual cruise countdown left (s); 0 = none
var _auto_cruise := false     # a long move order turned cruise on: it ends near the destination


func _ready() -> void:
	_ship = get_parent() as Ship
	_perf = PerformanceMonitor
	_bus = LocationEventBus.of(self)
	if _bus:
		_bus.request_tactical_move.connect(_on_tactical_move)
		_bus.request_tactical_stop.connect(_on_tactical_stop)
		_bus.request_tactical_attack.connect(_on_tactical_attack)
		_bus.request_formation_destination.connect(_on_formation_destination)
		_bus.request_group_move.connect(_on_group_move)
		_bus.request_dock_goal.connect(_on_dock_goal)
		_bus.request_work_goal.connect(_on_work_goal)
		_bus.request_cruise.connect(_on_cruise)
		_bus.request_cruise_interrupt.connect(_on_cruise_interrupt)
		_bus.request_manual_cruise.connect(_on_manual_cruise)
		_bus.request_escort_cruise.connect(_on_escort_cruise)
		_bus.request_gate_pass.connect(_on_gate_pass)
		if SiteGenerator.config().cruise_interrupt_on_damage:   # placeholder rule (system-cruise.md)
			_bus.ship_damaged.connect(func(victim: Node, _a: Node, _n: float) -> void:
				if victim == _ship:
					_on_cruise_interrupt(_id, &"damage"))


# ─── Public API ────────────────────────────────────────────────────────────

func is_idle() -> bool:
	return not has_override()


## A Fleet Command goal (priorities 1–3) is active: the behavior state machine pauses.
func has_override() -> bool:
	return _brake or _order or _formation or has_dock_goal()


## A tactical order or a dock goal drives the ship (N-20 cancels both on direct control).
func has_tactical_order() -> bool:
	return _order or has_dock_goal()


func has_dock_goal() -> bool:
	return not _dock.is_empty()


## The ship holds the point of its work goal (MiningOrders).
func work_arrived() -> bool:
	return _work_there and _order and not engaging


## Auto fly-through of a gate ring (system-sites_gate.md §6): like a dock goal, a pilot command
## without thrust does not cancel it (Session).
func has_gate_pass() -> bool:
	return _order and _gate_pass


## Cruise speed under autopilot thrust: max_speed, or the speed where drag equals thrust.
## as_cruise: the speed the ship would have in cruise (a ship not in cruise yet).
func cruise_speed(as_cruise := false) -> float:
	var cfg := SiteGenerator.config()
	var scaled := as_cruise and not _ship.cruise
	var top := _ship.max_speed if _ship.max_speed > 0.0 else INF
	if scaled:
		top *= cfg.cruise_speed_scale
	if profile != null and _ship.linear_damp > 0.0 and _ship.mass > 0.0:
		var force := _ship.thruster_force * (cfg.cruise_thrust_scale if scaled else 1.0)
		top = minf(top, profile.autopilot_thrust_fraction * force / _ship.mass / _ship.linear_damp)
	return top


## Length (m) of the planned path from here to the order destination (GroupMove: auto cruise).
func planned_length() -> float:
	var obs := GroupPath.obstacles(EntityRegistry.of(self), _BALANCE.group_obstacle_min_radius)
	var path := GroupPath.plan(_pos(), _order_dest, obs, _BALANCE.group_path_clearance, _BALANCE.group_path_max_depth)
	return _path_length(_pos(), path)


static func _path_length(from: Vector3, path: PackedVector3Array) -> float:
	var total := 0.0
	var at := from
	for w in path:
		total += at.distance_to(w)
		at = w
	return total


## Remaining path (leader) or distance to the order destination (follower).
func _remaining() -> float:
	return _path_length(_pos(), _path) if not _path.is_empty() else _pos().distance_to(_order_dest)


## For followers: is this ship still leading group `gid`?
func lead_state(gid: int) -> Lead:
	if _order and _gid == gid and _lead_id == 0:
		return Lead.ACTIVE
	return Lead.ARRIVED if _arrived_gid == gid else Lead.ENDED


## Direction of the leader's current path segment (ZERO = none yet).
func path_heading() -> Vector3:
	return _heading


func request_emergency_stop() -> void:
	_brake = true


## Behavior goals. Called by AIController each frame before this node runs.
func set_reach(dest: Vector3, frac: float, arrival: float, target_vel := Vector3.ZERO, aim: Variant = null) -> void:
	if _goal != Goal.REACH_POSITION or not dest.is_equal_approx(_goal_pos):
		_goal_arrived = false
	_goal = Goal.REACH_POSITION
	_goal_pos = Vector3(dest.x, 0.0, dest.z)
	_goal_vel = target_vel
	_goal_frac = frac
	_goal_arrival = arrival
	_goal_aim = aim


func set_maintain(target_pos: Vector3, target_vel: Vector3, distance: float, frac: float,
		circle_dir: float, aim: Vector3) -> void:
	_goal = Goal.MAINTAIN_DISTANCE
	_goal_pos = Vector3(target_pos.x, 0.0, target_pos.z)
	_goal_vel = Vector3(target_vel.x, 0.0, target_vel.z)
	_goal_dist = distance
	_goal_frac = frac
	_goal_circle = circle_dir
	_goal_aim = aim


func clear_goal() -> void:
	_goal = Goal.NONE
	_goal_arrived = false


## True once the current REACH_POSITION behavior goal is reached (near and slow).
func goal_arrived() -> bool:
	return _goal == Goal.REACH_POSITION and _goal_arrived


# ─── Physics Process ───────────────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	if _ship == null or profile == null:
		return
	if not _ship.ai_can_fly():   # no pilot (system-pilots.md §6)
		_ship.input_forward = 0.0
		_ship.input_strafe = 0.0
		return
	_perf.begin("AIController.state_updates")
	if _spool > 0.0:
		_spool_tick(delta)
	_slot_age += delta
	if _brake:
		_brake_update()
	elif has_dock_goal():
		_dock_fly(delta)
	elif engaging:
		_behavior()
	elif _order:
		if _auto_cruise and _remaining() < SiteGenerator.config().cruise_brake_margin_m:
			_auto_cruise = false   # leave cruise and brake at normal limits to the point
			_ship.set_cruise(false)
			_bus.cruise_changed.emit(_ship, false)
			if not _work.is_empty():
				_cap = cruise_speed()
		if _work_there:
			_fly(_order_dest, Vector3.ZERO, profile.autopilot_thrust_fraction, Vector3.ZERO, _work.get("aim"), -1.0, true)
		elif _lead_id != 0:
			_follow(delta)
		elif not _path.is_empty():
			_lead(delta)
		elif _fly(_order_dest, Vector3.ZERO, profile.autopilot_thrust_fraction, Vector3.ZERO, null,
				profile.arrival_distance):
			_complete()
	elif _formation:
		var pos := _slot
		var vel := _slot_vel
		if _slot_age > _push_interval * 2.0:
			vel = Vector3.ZERO   # pushes stopped (leader in Tactical): hold the slot
		else:
			pos += _slot_vel * _slot_age
		_fly(pos, vel, profile.formation_thrust_fraction, _slot_facing, null, -1.0)
	else:
		_behavior()
	_perf.end("AIController.state_updates")


## Priority 4 (and 1b while engaging): the behavior goal set by AIController.
func _behavior() -> void:
	match _goal:
		Goal.REACH_POSITION:
			if _goal_arrived or _fly(_goal_pos, _goal_vel, _goal_frac, Vector3.ZERO, _goal_aim, _goal_arrival):
				_goal_arrived = true
				_hold()
		Goal.MAINTAIN_DISTANCE:
			_maintain()
		Goal.NONE:
			if not _ship.is_player:   # player ship: its own command drives it
				_ship.input_forward = 0.0
				_ship.input_strafe = 0.0


# ─── Dock goal flight (system-docking.md §11.1) ──────────────────────────────

## wait: ring route to the wait point, then hold it. lane: ring route to the lane mouth, then drive in
## to the hold point inside the speed bands. leave: fly out along the lane. DockingService decides
## every end (dock, clear, cancel); this only writes the ship's input.
func _dock_fly(delta: float) -> void:
	var frac := profile.dock_thrust_fraction
	var facing: Vector3 = _dock.get("facing", Vector3.ZERO)
	var cruise := _dock_cruise(frac)
	match String(_dock.get("mode", "")):
		"wait":
			_dock_leg(delta, _dock["point"], facing, frac)
		"leave":
			# Out of a hollow asteroid (system-hollow_asteroid.md §5): through its entry first.
			if not _dock_in:
				_dock_in = true
				_dock_path = PackedVector3Array(_dock.get("route", []))
			while not _dock_path.is_empty() and _pos().distance_to(_dock_path[0]) <= _BALANCE.group_waypoint_radius:
				_dock_path.remove_at(0)
			if _dock_path.is_empty():
				_fly(_dock["point"], Vector3.ZERO, frac, facing, null, -1.0, false, cruise)
			else:
				var leg := cruise * 0.6
				_fly(_dock_path[0], (_dock_path[0] - _pos()).normalized() * leg, frac, Vector3.ZERO, null, -1.0, false, leg)
		"bay":
			_bay_fly(frac)
		"lane":
			var hold: Vector3 = _dock["hold"]
			if not _dock_in:
				# Phase 1: to the mouth, arriving with the normal braking (no sideways error left).
				_dock_in = _dock_leg(delta, _dock["mouth"], facing, frac, profile.arrival_distance, true)
			if _dock_in:
				_dock_drive_in(hold, facing, _dock["bands"], frac, int(_dock.get("ahead", 0)))


## Carrier bay (system-carrier_docking.md §3 rule 4). The bay point and its velocity come from the
## carrier each step. hold: keep a place behind the lane start (moving with the carrier). Else: to the
## lane start, around the carrier when it is in the way, then in to the bay point matching its
## velocity, nose in. CarrierDock decides capture, break-off and every end; this only writes input.
func _bay_fly(frac: float) -> void:
	var carrier := EntityRegistry.of(self).get_entity(int(_dock["carrier"])) as Ship
	if carrier == null or carrier.is_queued_for_deletion() or int(_dock["bay"]) >= CarrierDock.bays_of(carrier).size():
		_ship.input_forward = 0.0
		_ship.input_strafe = 0.0
		return
	var cfg := ContentRegistry.get_carrier_config()
	var f := CarrierDock.bay_frame(carrier, int(_dock["bay"]))
	var out: Vector3 = f["out"]
	var hold: bool = _dock.get("hold", false)
	var centre := Vector3(carrier.global_position.x, 0.0, carrier.global_position.z)
	var cv := Vector3(carrier.linear_velocity.x, 0.0, carrier.linear_velocity.z)
	var w := carrier.angular_velocity
	if hold or not _dock_in:
		var back := cfg.lane_length_m + (cfg.wait_spacing_m * (int(_dock.get("slot", 0)) + 1) if hold else 0.0)
		var lane: Vector3 = f["point"] + out * back
		var lane_vel := cv + w.cross(lane - centre)
		lane_vel.y = 0.0
		var via := CarrierDock.route_point(_pos(), lane, centre, CarrierDock.carrier_radius(carrier, cfg))
		if via != lane:   # the carrier is in the way: a point beside it first
			_fly(via, cv, frac, Vector3.ZERO, null, -1.0)
		elif _fly(lane, lane_vel, frac, -out, null, -1.0 if hold else cfg.lane_arrive_m, false, INF, cfg.lane_arrive_speed):
			_dock_in = true
		return
	_fly(f["point"], f["vel"], frac, -out, null, -1.0, true)


## One step of the ring route to `dest` (system-docking.md §4.5): waypoints at ring speed, the last leg
## ends at rest. With arrival >= 0 it returns true once the ship has arrived (near and slow);
## otherwise it holds the point.
func _dock_leg(delta: float, dest: Vector3, facing: Vector3, frac: float, arrival := -1.0, rolling := false) -> bool:
	var p := _pos()
	var centre: Vector3 = _dock["centre"]
	var radius: float = _dock["radius"]
	var m: float = _BALANCE.group_path_clearance
	_dock_t -= delta
	if _dock_path.is_empty() or _dock_t <= 0.0:
		_dock_t = _BALANCE.group_replan_sec
		_perf.begin("AIPilot.path_plan")
		var obs := GroupPath.obstacles(EntityRegistry.of(self), _BALANCE.group_obstacle_min_radius)
		if _dock_path.is_empty() or GroupPath.first_block(p, _dock_path[0], obs, m) >= 0:
			_dock_path = PackedVector3Array()
			var from := p
			# Into a hollow asteroid: round the ring to the entry, then in (system-hollow_asteroid.md §5).
			# Already inside, or in the entry: the plan alone.
			var via := GroupPath.hollow_via(p, dest, obs)
			var ring_to := dest
			if GroupPath.in_cavity(p, obs) or (not via.is_empty() and (via[3] or not via[2])):
				_dock_path = GroupPath.plan(p, dest, obs, m, _BALANCE.group_path_max_depth)
			else:
				if not via.is_empty():
					ring_to = via[0]
				for w in GroupPath.ring(p, ring_to, centre, radius, ContentRegistry.get_station_config().dock_ring_step_deg):
					_dock_path.append_array(GroupPath.plan(from, w, obs, m, _BALANCE.group_path_max_depth))
					from = w
				if ring_to != dest:
					_dock_path.append_array([via[1], dest])
		_perf.end("AIPilot.path_plan")
	while _dock_path.size() > 1 and p.distance_to(_dock_path[0]) <= _BALANCE.group_waypoint_radius:
		_dock_path.remove_at(0)
	# Slow to the ring speed before the ring, so the turn onto it stays outside the station.
	var a := _ship.reverse_thrust / maxf(_ship.mass, 0.001) * frac / maxf(profile.brake_safety_margin, 1.0)
	var out_by := maxf(p.distance_to(centre) - radius, 0.0)
	var speed := minf(_dock_cruise(frac), sqrt(a * (radius - float(_dock["clear"])) + 2.0 * a * out_by))
	# rolling: arrived when slow enough to stop inside the slack, so the lane phase starts at once.
	var arrive_speed := sqrt(2.0 * a * profile.dock_mouth_slack_m) if rolling else -1.0
	if _dock_path.size() > 1:
		var wp := _dock_path[0]
		_fly(wp, (wp - p).normalized() * speed, frac, Vector3.ZERO, null, -1.0, false, speed)
		return false
	return _fly(_dock_path[0], Vector3.ZERO, frac, facing, null, arrival, false, speed, arrive_speed)


## Cruise speed of docking flight: max_speed, or the speed where drag equals the dock thrust.
func _dock_cruise(frac: float) -> float:
	var top := _ship.max_speed if _ship.max_speed > 0.0 else INF
	if _ship.linear_damp > 0.0 and _ship.mass > 0.0:
		top = minf(top, frac * _ship.thruster_force / _ship.mass / _ship.linear_damp)
	return top


## Lane phase 2: fly to the hold point along the lane axis. The speed stays inside the bands
## (limit_at, and early braking for the next slower band). The aim point leads on the axis so a
## sideways error closes gently (a curve onto the axis). The arrival braking of _fly does the stop; DockingService docks
## the ship when it is inside the tolerance and slow enough.
func _dock_drive_in(hold: Vector3, facing: Vector3, bands: Array, frac: float, ahead_id := 0) -> void:
	var p := _pos()
	var out := -facing
	var rel := p - hold
	var along := rel.dot(out)
	var aim := hold + out * maxf(along - profile.dock_lane_lead, 0.0)
	var d := rel.length()
	var a := _ship.reverse_thrust / maxf(_ship.mass, 0.001) * frac / maxf(profile.brake_safety_margin, 1.0)
	var cap := BerthDefinition.limit_at(bands, d)
	for b: Dictionary in bands:
		var bd := float(b.get("distance", 0.0))
		if bd < d:
			var ms := float(b.get("max_speed", INF))
			cap = minf(cap, sqrt(ms * ms + 2.0 * a * (d - bd)))
	# A ship still in the lane in front: stop profile to the follow gap behind it.
	var front := EntityRegistry.of(self).get_entity(ahead_id) as Ship if ahead_id != 0 else null
	if front != null and not front.is_queued_for_deletion():
		var fr := front.global_position - hold
		var f_along := fr.dot(out)
		if f_along < along and (fr - out * f_along).length() < 40.0:
			cap = minf(cap, sqrt(2.0 * a * maxf(along - f_along - profile.dock_follow_gap_m, 0.0)))
	_fly(aim, Vector3.ZERO, frac, facing, null, -1.0, true, cap)


# ─── Flight ────────────────────────────────────────────────────────────────

## One step toward target (moving at target_vel). facing: nose direction near the target
## (ZERO = hold heading). aim: Vector3 = behavior aim point (pilot does not choose the nose).
## arrival >= 0: returns true when within arrival of the target and slower than arrival_speed
## relative to it. free_strafe: full projection of the acceleration (station keeping, orbit).
func _fly(target: Vector3, target_vel: Vector3, frac: float, facing: Vector3, aim: Variant,
		arrival: float, free_strafe := false, cap := INF, arrival_speed_max := -1.0) -> bool:
	var p := _ship.global_position
	p.y = 0.0
	var v := _ship.linear_velocity
	v.y = 0.0
	var to := target - p
	to.y = 0.0
	var d := to.length()
	var w := v - target_vel   # motion relative to the target
	if arrival >= 0.0 and d <= arrival and w.length() < (arrival_speed_max if arrival_speed_max >= 0.0 else profile.arrival_speed):
		return true

	var tau := maxf(profile.velocity_response_sec, 0.01)
	var a_full := _ship.thruster_force / maxf(_ship.mass, 0.001)
	var a := a_full * frac
	var u := to / d if d > 0.001 else Vector3.ZERO
	# The nose stays on the target, so the reverse thrust is what stops the ship.
	var a_stop := _ship.reverse_thrust / maxf(_ship.mass, 0.001) * frac
	var closing := minf(sqrt(2.0 * a_stop * d / maxf(profile.brake_safety_margin, 1.0)), d / (4.0 * tau))
	var want := (target_vel + u * closing).limit_length(minf(_ship.max_speed if _ship.max_speed > 0.0 else INF, cap))
	# + v · linear_damp: thrust that cancels the drag the ship will feel (no steady lag behind a
	# moving slot); while braking it lets the drag do part of the work.
	var acc := ((want - v) / tau + v * _ship.linear_damp).limit_length(a)

	# Nose: toward the target, tilted toward the drift to cancel; near the target the facing.
	var fwd := -_ship.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var near := profile.station_keep_distance
	var nose: Vector3
	if aim is Vector3:
		_ship.input_aim_target = aim
		nose = fwd
	else:
		var a_par := acc.dot(u)
		var chase := u * (maxf(a_par, 0.0) + a) + (acc - u * a_par)
		if chase.length_squared() < 0.0001:
			chase = fwd
		var station := facing.normalized() if facing != Vector3.ZERO else fwd
		# 0 (facing) within near, 1 (chase) from 2× near on; strafe is free inside 2× near (below),
		# so the blend never leaves the ship facing away from where it may thrust.
		var k := clampf((d - near) / maxf(near, 0.001), 0.0, 1.0)
		nose = station.lerp(chase.normalized(), k)
		if nose.length_squared() < 0.0001:
			nose = fwd
		_ship.input_aim_target = p + nose.normalized() * 1000.0

	# Thrust: main thrust always; reverse / strafe only to cancel relative motion.
	var right := _ship.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var f := acc.dot(fwd)
	var r := acc.dot(right)
	if not free_strafe and d > near * 2.0:
		var wf := w.dot(fwd)
		var wr := w.dot(right)
		f = maxf(f, -maxf(wf, 0.0) / tau)
		r = clampf(r, -maxf(wr, 0.0) / tau, maxf(-wr, 0.0) / tau)
	_set_thrust(f, r)
	return false


## Acceleration wanted ahead (f) and to the right (r) as a share of that direction's thrust.
func _set_thrust(f: float, r: float) -> void:
	var m := maxf(_ship.mass, 0.001)
	var axial := _ship.thruster_force if f >= 0.0 else _ship.reverse_thrust
	var side := _ship.right_thrust if r >= 0.0 else _ship.left_thrust
	_ship.input_forward = clampf(f * m / maxf(axial, 1.0), -1.0, 1.0)
	_ship.input_strafe = clampf(r * m / maxf(side, 1.0), -1.0, 1.0)


## MAINTAIN_DISTANCE: hold the preferred distance on the line from the threat, circling it.
func _maintain() -> void:
	var p := _ship.global_position
	p.y = 0.0
	var from := p - _goal_pos
	if from.length_squared() < 0.01:
		from = _ship.global_transform.basis.z
	from.y = 0.0
	from = from.normalized()
	var a_full := _ship.thruster_force / maxf(_ship.mass, 0.001)
	var circle_speed := sqrt(profile.strafe_thrust_fraction * a_full * _goal_dist)
	var tangent := Vector3.UP.cross(from) * _goal_circle
	var frac := maxf(_goal_frac, profile.strafe_thrust_fraction)
	_fly(_goal_pos + from * _goal_dist, _goal_vel + tangent * circle_speed, frac, Vector3.ZERO,
		_goal_aim, -1.0, true)
	_ship.input_strafe = clampf(_ship.input_strafe + jink, -1.0, 1.0)


func _brake_update() -> void:
	var v := _ship.linear_velocity
	v.y = 0.0
	if v.length() < _BALANCE.default_ai_emergency_stop_speed:
		_brake = false
		_hold()
		return
	var fwd := -_ship.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var line := -v.normalized()   # main engine against the velocity: far stronger than reverse
	_ship.input_aim_target = _ship.global_position + line * 1000.0
	# Full thrust against the velocity, limited to what stops the ship in this frame.
	var a_full := _ship.thruster_force / maxf(_ship.mass, 0.001)
	var acc := (-v / get_physics_process_delta_time() + v * _ship.linear_damp).limit_length(a_full)
	var right := _ship.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	_set_thrust(acc.dot(fwd), acc.dot(right))


# ─── Tactical order end and group move (F4, system-ai_pilot.md §4.1) ─────────

func _complete() -> void:
	if not _work.is_empty():   # a work goal does not complete: hold the point
		_work_there = true
		_bus.group_path_changed.emit(_ship, [])
		return
	if _gid != 0 and _lead_id == 0:
		_arrived_gid = _gid
	_end_order()
	_hold()
	_bus.navigation_order_completed.emit(EntityRegistry.id_of(_ship))


## Clears the tactical order and its group state; a leader's path display ends; cruise ends.
func _end_order() -> void:
	if _order and _lead_id == 0 and not _path.is_empty():
		_bus.group_path_changed.emit(_ship, [])
	_auto_cruise = false
	if _ship.cruise and not _manual_cruise:
		_ship.set_cruise(false)
		_bus.cruise_changed.emit(_ship, false)
	_order = false
	_work = {}
	_work_there = false
	_gate_pass = false
	_gid = 0
	_path = PackedVector3Array()
	_cap = INF
	_lead_id = 0
	_fixed = false
	_dodge = Vector3.INF


func _pos() -> Vector3:
	var p := _ship.global_position
	return Vector3(p.x, 0.0, p.z)


## Leader: (re)plan from p to the destination around the large obstacles.
func _plan(p: Vector3, obs: Variant = null) -> void:
	_perf.begin("AIPilot.path_plan")
	if obs == null:
		obs = _lead_obstacles()
	_path = GroupPath.plan(p, _order_dest, obs, _BALANCE.group_path_clearance, _BALANCE.group_path_max_depth)
	_perf.end("AIPilot.path_plan")
	_seg_from = p
	_next_segment()


## A work goal ends beside a rock, so its path also avoids the small rocks.
func _lead_obstacles() -> Array:
	return GroupPath.obstacles(EntityRegistry.of(self), _BALANCE.group_obstacle_min_radius if _work.is_empty() else 0.0)


func _next_segment() -> void:
	var h := _path[0] - _seg_from
	h.y = 0.0
	if h.length_squared() > 1.0:
		_heading = h.normalized()
	elif _heading == Vector3.ZERO:
		_heading = (-_ship.global_transform.basis.z * Vector3(1, 0, 1)).normalized()
	_bus.group_path_changed.emit(_ship, Array(_path))


func _lead(delta: float) -> void:
	var p := _pos()
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = _BALANCE.group_replan_sec
		_perf.begin("AIPilot.path_plan")
		var obs := _lead_obstacles()
		var blocked := GroupPath.first_block(p, _path[0], obs, _BALANCE.group_path_clearance) >= 0
		_perf.end("AIPilot.path_plan")
		if blocked:
			_plan(p, obs)
	var frac := profile.autopilot_thrust_fraction
	if _path.size() > 1:
		var wp := _path[0]
		if p.distance_to(wp) <= _BALANCE.group_waypoint_radius:
			_seg_from = wp
			_path.remove_at(0)
			_next_segment()
			wp = _path[0]
		if _path.size() > 1:
			# Through an intermediate waypoint at the speed limit (no braking).
			var u := (wp - p).normalized()
			_fly(wp, u * (_cap if is_finite(_cap) else 0.0), frac, Vector3.ZERO, null, -1.0, false, _cap)
			return
	if _fly(_path[0], Vector3.ZERO, frac, Vector3.ZERO, null, profile.arrival_distance, false, _cap):
		_complete()


func _follow(delta: float) -> void:
	var lead := EntityRegistry.of(self).get_entity(_lead_id) as Ship
	var lp := lead.get_node_or_null("AIPilot") as AIPilot if lead != null else null
	if not _fixed:
		if lp == null:   # leader destroyed: own slot at the destination
			_fix(_order_dest)
		else:
			match lp.lead_state(_gid):
				Lead.ENDED:
					_complete()   # the leader's order ended early: so does the group's
					return
				Lead.ARRIVED:
					_heading = lp.path_heading() if lp.path_heading() != Vector3.ZERO else _heading
					_fix(Vector3(lead.global_position.x, 0.0, lead.global_position.z))
				_:
					if lp.path_heading() != Vector3.ZERO:
						_heading = lp.path_heading()
	var slot := _order_dest
	var vel := Vector3.ZERO
	if not _fixed:
		var lpos := lead.global_position
		slot = Vector3(lpos.x, 0.0, lpos.z) + FormationController.frame(_heading) * _offset
		vel = lead.linear_velocity
		vel.y = 0.0
	var p := _pos()
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = _BALANCE.group_avoid_check_sec
		_avoid(p, slot, vel)
	var frac := profile.formation_thrust_fraction
	if _dodge != Vector3.INF:
		_fly(_dodge, vel, frac, Vector3.ZERO, null, -1.0)
	elif _fly(slot, vel, frac, _heading, null, profile.arrival_distance if _fixed else -1.0):
		_complete()


## Follower: the slot becomes fixed around the leader point (moved out of any obstacle).
func _fix(leader_pos: Vector3) -> void:
	_fixed = true
	var slot := leader_pos + FormationController.frame(_heading) * _offset
	var obs := GroupPath.obstacles(EntityRegistry.of(self), 0.0)
	_order_dest = GroupPath.push_out(slot, obs, _BALANCE.group_avoid_clearance)


## Follower local avoidance: only this ship, only for its own slot.
func _avoid(p: Vector3, slot: Vector3, vel: Vector3) -> void:
	_perf.begin("AIPilot.path_plan")
	var m := _BALANCE.group_avoid_clearance
	var obs := GroupPath.obstacles(EntityRegistry.of(self), 0.0)
	var target := GroupPath.push_out(slot, obs, m)
	var ahead := GroupPath.push_out(slot + vel * _BALANCE.group_avoid_lookahead_sec, obs, m)
	var i := GroupPath.first_block(p, ahead, obs, m)
	if i >= 0:
		_dodge = GroupPath.detour(p, ahead, obs[i], obs, m)
	elif not target.is_equal_approx(slot):
		_dodge = target   # the slot point is in an obstacle: wait at its edge
	else:
		_dodge = Vector3.INF
	_perf.end("AIPilot.path_plan")


## Zero thrust and keep the current heading.
func _hold() -> void:
	_ship.input_forward = 0.0
	_ship.input_strafe = 0.0
	var fwd := -_ship.global_transform.basis.z
	fwd.y = 0.0
	_ship.input_aim_target = _ship.global_position + fwd.normalized() * 1000.0


# ─── Signal Handlers ──────────────────────────────────────────────────────

func _mine(ids: Array) -> bool:
	if _id == 0:
		_id = EntityRegistry.id_of(_ship)
	return _id in ids


func _on_tactical_move(ship_ids: Array, destination: Vector3, _queue_mode: String) -> void:
	if not _mine(ship_ids):
		return
	_stop_manual()   # a Tactical order replaces manual cruise
	_end_order()
	_clear_dock()
	_order_dest = Vector3(destination.x, 0.0, destination.z)
	_order = true
	_formation = false   # F4: no stale slot after the order; formation returns with the next push


## Stop ends the order and the formation goal (B-4: an escort removed from the queue gets a
## stop and no more pushes; a queue member gets its slot back with the next push).
func _on_tactical_stop(ship_ids: Array) -> void:
	if not _mine(ship_ids) or not (_order or _formation or has_dock_goal() or _manual_cruise):
		return
	_stop_manual()
	_end_order()
	_clear_dock()
	_formation = false
	if not engaging:
		_hold()


func _on_tactical_attack(ship_ids: Array, _target_id: int, _queue_mode: String) -> void:
	if _mine(ship_ids):
		_stop_manual()
		_end_order()
		_clear_dock()
		_formation = false   # the behavior flies the attack; formation returns with the next push


func _on_formation_destination(ship_id: int, destination: Vector3, facing: Vector3) -> void:
	if not _mine([ship_id]) or _brake or _order or has_dock_goal():
		return
	var dest := Vector3(destination.x, 0.0, destination.z)
	# Slot velocity from two pushes in a row (not across a gap in the pushes).
	# (dest - last) / age is the velocity half a push ago; step it forward by the change since
	# the push before (a braking leader is otherwise followed 1/2 push late).
	if _formation and _slot_age > 0.0 and (_push_interval == 0.0 or _slot_age <= _push_interval * 2.0):
		var mid := (dest - _slot) / _slot_age
		_slot_vel = mid + (mid - _slot_mid) * 0.5 if _slot_mid != Vector3.INF else mid
		_slot_mid = mid
	else:
		_slot_vel = Vector3.ZERO
		_slot_mid = Vector3.INF
	_push_interval = _slot_age if _formation else 0.0
	_slot = dest
	_slot_facing = Vector3(facing.x, 0.0, facing.z)
	_slot_age = 0.0
	_formation = true


## F4: the tactical order of this ship belongs to a group (system-ai_pilot.md §4.1).
func _on_group_move(gid: int, ship_ids: Array, offsets: Array, speed: float, cruise: bool) -> void:
	if not _mine(ship_ids) or not _order:
		return
	if cruise:   # long order: auto cruise for every ship in it (system-cruise.md)
		_auto_cruise = true
		if not _ship.cruise:
			_ship.set_cruise(true)
			_bus.cruise_changed.emit(_ship, true)
	var k := ship_ids.find(_id)
	_gid = gid
	_check_t = 0.0
	if k == 0:
		_cap = speed
		_check_t = _BALANCE.group_replan_sec
		_plan(_pos())
	else:
		_lead_id = int(ship_ids[0])
		_offset = offsets[k]


## Work goal (system-ai_pilot.md §4.3). The same point with a new aim keeps the path.
func _on_work_goal(ship_id: int, goal: Dictionary) -> void:
	if not _mine([ship_id]):
		return
	if goal.is_empty():
		if not _work.is_empty():
			_end_order()
			if not engaging:
				_hold()
		return
	var point: Vector3 = goal["point"]
	var same := not _work.is_empty() and point.distance_to(_order_dest) < 1.0
	if _work.is_empty():   # replaces another order
		_stop_manual()
		_end_order()
		_clear_dock()
		_formation = false
	_work = goal
	if same:
		return
	_work_there = false
	_order_dest = Vector3(point.x, 0.0, point.z)
	_order = true
	_check_t = _BALANCE.group_replan_sec
	_plan(_pos())
	if not _ship.cruise and _remaining() >= SiteGenerator.config().cruise_auto_distance_m:
		_ship.set_cruise(true)
		_bus.cruise_changed.emit(_ship, true)
	_auto_cruise = _ship.cruise
	_cap = cruise_speed()


## Cruise order (system-cruise.md): a leader path at the cruise cap to the stop point.
func _on_cruise(ship_id: int, destination: Vector3) -> void:
	if not _mine([ship_id]):
		return
	_stop_manual()
	_end_order()
	_clear_dock()
	_formation = false
	_order_dest = Vector3(destination.x, 0.0, destination.z)
	_order = true
	_ship.set_cruise(true)
	_bus.cruise_changed.emit(_ship, true)
	_cap = cruise_speed()
	_check_t = _BALANCE.group_replan_sec
	_plan(_pos())


## Gate auto fly-through (system-sites_gate.md §6): a leader path through `points` (approach on the
## ring axis, then past the ring) at the pass speed cap; thrust only. The fly-through check
## (RequestRouter) starts the jump when the ship crosses the ring.
func _on_gate_pass(ship_id: int, points: Array) -> void:
	if not _mine([ship_id]) or points.is_empty():
		return
	_stop_manual()
	_end_order()
	_clear_dock()
	_formation = false
	_order_dest = points[-1]
	_order = true
	_gate_pass = true
	_cap = minf(cruise_speed(), GateNetwork.config().pass_speed_mps)
	_check_t = _BALANCE.group_replan_sec
	_path = PackedVector3Array(points)
	_seg_from = _pos()
	_next_segment()


## An escort follows the player ship's cruise state (system-cruise.md). Only the cruise limits change;
## the escort still flies its slot by thrust. An escort with its own order keeps it (FormationController skips it).
func _on_escort_cruise(ship_id: int, active: bool) -> void:
	if _mine([ship_id]) and not _order:
		_ship.set_cruise(active)


## Manual cruise (system-cruise.md): the pilot's toggle, checked by RequestRouter. Only the pilot's toggle,
## a stop, a new order, a dock goal or the interrupt hook end it; pilot thrust does not.
func _on_manual_cruise(ship_id: int, on: bool) -> void:
	if not _mine([ship_id]):
		return
	if on and _spool > 0.0:   # same key during the countdown cancels it
		_stop_manual()
	elif on and not _ship.cruise:
		_spool = SiteGenerator.config().cruise_spool_s
		_bus.cruise_spool_changed.emit(_ship, ceili(_spool))
	elif not on:
		var was := _manual_cruise
		_stop_manual()
		if was:
			_ship.set_cruise(false)
			_bus.cruise_changed.emit(_ship, false)


func _spool_tick(delta: float) -> void:
	var before := ceili(_spool)
	_spool -= delta
	if _spool <= 0.0:
		_spool = 0.0
		_bus.cruise_spool_changed.emit(_ship, 0)
		_manual_cruise = true
		_ship.set_cruise(true)
		_bus.cruise_changed.emit(_ship, true)
	elif ceili(_spool) != before:
		_bus.cruise_spool_changed.emit(_ship, ceili(_spool))


## Ends the manual cruise flag and any countdown (cruise itself is ended by the caller).
func _stop_manual() -> void:
	_manual_cruise = false
	if _spool > 0.0:
		_spool = 0.0
		_bus.cruise_spool_changed.emit(_ship, 0)


## Interrupt hook: end cruise and brake with normal thrust. The rule that emits it is open.
func _on_cruise_interrupt(ship_id: int, _reason: StringName) -> void:
	if not _mine([ship_id]) or not _ship.cruise:
		return
	_stop_manual()
	_end_order()
	_brake = true


func _clear_dock() -> void:
	_dock = {}
	_dock_path = PackedVector3Array()
	_dock_in = false


## DockingService pushes the goal (system-docking.md §11.1); {} ends it. A new goal replaces the
## tactical order and the formation slot.
func _on_dock_goal(ship_id: int, goal: Dictionary) -> void:
	if not _mine([ship_id]):
		return
	var had := has_dock_goal()
	_clear_dock()
	if goal.is_empty():
		if had and not engaging:
			_hold()
		return
	_stop_manual()
	_end_order()
	_formation = false
	_dock = goal
	_dock_t = 0.0
