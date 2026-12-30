extends SpaceBody
class_name Ship

## Ship physics layer. Translates unified input interface into Jolt force/torque
## commands. Never writes velocity or position to produce motion — forces only.
## Stats are populated at spawn time via initialize_stats().

const _BALANCE = preload("res://core/resources/default_balance.tres")
const _DISRUPTION = preload("res://data/disruption_config.tres")

# ─── Identity ─────────────────────────────────────────────────────────────────
var class_id: String = ""
var variant_id: String = ""
var faction: String = ""
var display_name: String = ""
var is_player: bool = false
## Peer that controls this ship (0 = none: AI, or the server's own player; system-netcode.md §3.1.1).
var owner_peer: int = 0
## Drawn weapons of a world-spawned ship ({"weapons", "npc"}); empty for all others.
var npc_loadout: Dictionary = {}
## Client copy driven by snapshots (system-netcode.md §5.3). Set by ShipFactory.
var replica: bool = false
## Replica only: newest snapshot velocity (system-netcode.md §5.1.3); a frozen body reports none.
var replica_velocity: Vector3 = Vector3.ZERO
var _hardpoints: Array = []
var _turrets = null   # Array of TurretComponent, built on first get_turrets()

# ─── Physics (populated from resolved stats) ─────────────────────────────────
var thruster_force: float = 0.0   # forward, and the turning budget
var reverse_thrust: float = 0.0
var left_thrust: float = 0.0
var right_thrust: float = 0.0
var torque_thrust_ratio: float = 0.0
var max_torque: float = 0.0
## Share of max_torque the steering assist plans to brake with: below 1 it starts to brake earlier.
var steering_brake: float = 1.0
## Cruise (system-cruise.md): thruster_force and max_speed are scaled while true. Writer: set_cruise.
var cruise: bool = false
var _ghost := false           # cruise ended but the ship still overlaps a body: not solid yet
var _solid: Array = [1, 1]    # [collision_layer, collision_mask] while not cruising
var _pre_cruise: Array = []   # [thruster_force, max_speed, max_torque, reverse, left, right] from before cruise

# ─── Cargo (system-economy.md §4.7) ──────────────────────────────────────────
## good id (String) -> units (int). Set only through set_cargo.
var cargo: Dictionary = {}
## Hold size in volume units, from the resolved stats.
var cargo_volume: float = 0.0
var _stats_mass: float = 0.0
var _gyration: float = 1.29
## Server: records of the ships docked in this ship's bays (system-carrier_docking.md §3 rule 7).
## They add no mass. CarrierDock owns the list; ShipTransfer carries it through warps.
var bay_records: Array = []

# ─── Combat resources ────────────────────────────────────────────────────────
var hull_hp: float = 0.0
var hull_max: float = 0.0
var power_current: float = 0.0
var power_capacity: float = 0.0
var power_regen: float = 0.0
var shield_hp: float = 0.0
var shield_max: float = 0.0
var shield_regen_rate: float = 0.0
var shield_regen_delay: float = 0.0
var shield_regen_power_draw: float = 0.0
## Constant energy per second of the parts and modules that are on (system-loadout.md §5).
var power_draw: float = 0.0
var _starved := false   # the capacitor ran empty (has_power)
# Tractor beam module (system-tethers_and_disruption.md §7). tractor_range 0 = none.
var tractor_range: float = 0.0
var tractor_pull_force: float = 0.0
var tractor_hold_distance: float = 0.0
var tractor_power_per_sec: float = 0.0
## Server: net_id of the selected target (0 = none). Writer: TetherService (request_select_target).
var target_id: int = 0
var time_since_last_hit: float = 999.0

# ─── System disruption (system-tethers_and_disruption.md §3) ──────────────────
var systems := SystemDisruption.new(_DISRUPTION)
# Jamming (system-jamming.md §7): module stats, and state written only by the instance's JammingService.
var jammer_level: int = 0
var jammer_radius_m: float = 0.0
var jammer_power_per_sec: float = 0.0
var counter_level: int = 0
var jammer_on: bool = false
var jammed_level: int = 0
var _arcs: DisruptionArcs
## Part armor and HP (phase-damage_resolution.md §Part damage). Built by ShipFactory; null on a ship with no parts.
var parts: ShipParts = null
var _linear_drag: float = 0.0

# ─── Crew (system-crew/system-crew_and_boarding.md §3) ───────────────────────
## {sailors, marines}: heads aboard. Server; written only through set_crew.
var crew: Dictionary = {}
## {capacity, marines, required} from the stats and the size class (set_crew_limits).
var crew_limits: Dictionary = {}

# ─── Pilot (system-ai/system-pilots.md §6) ───────────────────────────────────
## The pilot record; {} = none (the player's own ship, or a fleet ship that waits for one). Server.
var pilot: Dictionary = {}
## Range (m) inside which this ship's sensors mark a command ship (module stat); 0 = none.
var command_scan_m: float = 0.0
## {sailors, marines} of a foreign boarding party aboard (BoardingService writes it; {} = none).
var boarders: Dictionary = {}

# ─── Unified Input Interface ─────────────────────────────────────────────────
## Player or AI writes these each frame. Ship.gd reads unconditionally.
var input_forward: float = 0.0      # -1.0 to 1.0
var input_strafe: float = 0.0       # -1.0 to 1.0
var input_aim_target: Vector3 = Vector3.ZERO  # world-space aim point (Y = 0)
var input_fire: Array[bool] = [false, false, false]

## Applied forward thrust 0..1, drives the engine effects. Replicas: from the snapshot.
var throttle: float = 0.0

# ─── VFX references (set by ShipFactory) ─────────────────────────────────────
var shield_mesh: MeshInstance3D = null

# ─── Warp drive reference (discovered in _ready) ─────────────────────────────
var _warp_drive: WarpDrive = null

# ─── Cached services ─────────────────────────────────────────────────────────
var _perf: Node
var _event_bus: Node


static var _active_ship_count: int = 0

func _ready() -> void:
	_perf = PerformanceMonitor
	_event_bus = LocationEventBus.of(self)

	_warp_drive = get_node_or_null("WarpDrive") as WarpDrive

	add_to_group("physics_bodies")
	if replica:
		# READY turns physics processing back on after ShipFactory turned it off (P7):
		# a replica is driven by snapshots only (system-netcode.md §5.3).
		set_physics_process(false)
		GameEventBus.ship_captured.connect(_on_captured_replica)
		GameEventBus.crew_changed.connect(func(ship: Node, sailors: int, marines: int) -> void:
			if ship == self:   # the owner's replica knows its crew (board key party)
				crew = {"sailors": sailors, "marines": marines})
	elif _event_bus and not crew_limits.is_empty():
		set_crew.call_deferred(crew)   # the owner's HUD learns the crew (crew_changed)

	_active_ship_count += 1
	if _perf:
		_perf.set_count("Ships.active_count", _active_ship_count)


func _exit_tree() -> void:
	_active_ship_count -= 1
	if _perf:
		_perf.set_count("Ships.active_count", _active_ship_count)


## Velocity to show (HUD speed, camera lead): the snapshot velocity on a replica.
func get_display_velocity() -> Vector3:
	return replica_velocity if replica else linear_velocity


## Hardpoints with a weapon, sorted by hardpoint_id: the same order on server and client
## (weapon-state message, fire events; system-netcode.md §5.1.3). Cached after assembly.
func get_hardpoints() -> Array:
	if _hardpoints.is_empty():
		for hp: HardpointComponent in find_children("*", "HardpointComponent", true, false):
			if hp.has_weapon():
				_hardpoints.append(hp)
		_hardpoints.sort_custom(func(a: HardpointComponent, b: HardpointComponent) -> bool:
			return a.hardpoint_id < b.hardpoint_id)
	return _hardpoints


## Built-in turrets sorted by turret node name: the same order on server and client
## (weapon-state message, system-netcode.md §5.1.3). Cached after assembly.
func get_turrets() -> Array:
	if _turrets == null:
		_turrets = find_children("*", "TurretComponent", true, false)
		_turrets.sort_custom(func(a: Node, b: Node) -> bool:
			return String(a.get_parent().name) < String(b.get_parent().name))
	return _turrets


## Called by ShipFactory (or test scene) after instantiation.
## stats is the resolved Dictionary: base_stats + all part deltas merged.
func initialize_stats(stats: Dictionary) -> void:
	# Physics
	_stats_mass = stats.get("mass", 1000.0)
	_gyration = stats.get("gyration_radius", 1.29)
	cargo_volume = stats.get("cargo_volume", 0.0)
	_apply_mass()
	max_speed = stats.get("max_speed", 300.0)
	_linear_drag = stats.get("linear_drag", 0.05)
	linear_damp = _linear_drag
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE   # no project default on top: 0 = no turn-rate limit
	angular_damp = stats.get("angular_drag", 3.0)
	alignment_drag_base = stats.get("alignment_drag_base", stats.get("alignment_drag", 0.3))
	alignment_drag_current = alignment_drag_base
	thruster_force = stats.get("thruster_force", 12000.0)
	var side := thruster_force * _BALANCE.default_side_thrust_fraction
	reverse_thrust = stats.get("reverse_thrust", side)
	left_thrust = stats.get("left_thrust", side)
	right_thrust = stats.get("right_thrust", side)
	torque_thrust_ratio = stats.get("torque_thrust_ratio", 0.3)
	max_torque = stats.get("max_torque", 4000.0)
	steering_brake = stats.get("steering_brake", 1.0)

	# Combat
	hull_max = stats.get("hp", 100.0)
	hull_hp = hull_max
	power_capacity = stats.get("power_capacity", 100.0)
	power_current = power_capacity
	power_regen = stats.get("power_regen", 10.0)
	shield_max = stats.get("shield_max", 0.0)
	shield_hp = shield_max
	shield_regen_rate = stats.get("shield_regen_rate", 0.0)
	shield_regen_delay = stats.get("shield_regen_delay", 4.0)
	shield_regen_power_draw = stats.get("shield_regen_power_draw", 0.0)
	power_draw = stats.get("power_draw", 0.0)
	tractor_range = stats.get("tractor_range", 0.0)
	tractor_pull_force = stats.get("tractor_pull_force", 0.0)
	tractor_hold_distance = stats.get("tractor_hold_distance", 0.0)
	tractor_power_per_sec = stats.get("tractor_power_per_sec", 0.0)
	jammer_level = int(stats.get("jammer_level", 0))
	jammer_radius_m = stats.get("jammer_radius_m", 0.0)
	jammer_power_per_sec = stats.get("jammer_power_per_sec", 0.0)
	counter_level = int(stats.get("counter_level", 0))
	command_scan_m = stats.get("command_scan_range_m", 0.0)


## New stats on a live ship (in-flight ship menu): hull, shield and power keep their values.
func apply_stats(stats: Dictionary) -> void:
	var kept := [hull_hp, shield_hp, power_current]
	initialize_stats(stats)
	set_crew_limits(stats)
	hull_hp = minf(kept[0], hull_max)
	shield_hp = minf(kept[1], shield_max)
	power_current = minf(kept[2], power_capacity)
	if cruise:   # keep the cruise scale on the new values
		_start_cruise_stats()


## Saves the normal values and applies the cruise scale.
func _start_cruise_stats() -> void:
	_pre_cruise = [thruster_force, max_speed, max_torque, reverse_thrust, left_thrust, right_thrust]
	var cfg := SiteGenerator.config()
	thruster_force *= cfg.cruise_thrust_scale
	reverse_thrust *= cfg.cruise_thrust_scale
	left_thrust *= cfg.cruise_thrust_scale
	right_thrust *= cfg.cruise_thrust_scale
	max_speed *= cfg.cruise_speed_scale
	max_torque *= cfg.cruise_torque_scale


## Sets the hold and applies its mass (system-economy.md §4.7). Mass and inertia only: no
## position, rotation or velocity is written.
func set_cargo(c: Dictionary) -> void:
	cargo = c.duplicate()
	_apply_mass()


## Server: adds (or with a negative count takes) units of one good or item, and tells the pilot.
func add_cargo(key: String, count: int) -> void:
	var hold := cargo.duplicate()
	hold[key] = int(hold.get(key, 0)) + count
	if hold[key] <= 0:
		hold.erase(key)
	set_cargo(hold)
	var rec: PlayerRecord = Session.record_of_ship(net_id)
	if rec != null and rec.controlled_id == net_id:
		Session.economy.send_cargo(rec.peer_id, net_id, cargo, cargo_volume)


func _apply_mass() -> void:
	mass = _stats_mass + Cargo.mass(cargo, ContentRegistry.goods)
	# Explicit inertia: hull collision shapes must not set handling (physics spec §4).
	inertia = Vector3.ONE * mass * _gyration * _gyration


## Cruise on / off (system-cruise.md). Scales the thrust budget and the autopilot speed cap only;
## the ship still moves by thruster force. Also scales max_torque (turn rate). Called by the ship's own AIPilot.
func set_cruise(on: bool) -> void:
	if on == cruise:
		return
	cruise = on
	if on:
		_start_cruise_stats()
		if not _ghost:
			_solid = [collision_layer, collision_mask]
		_ghost = false
		collision_layer = 0   # cruise does not collide (system-cruise.md)
		collision_mask = 0
	else:
		thruster_force = _pre_cruise[0]
		max_speed = _pre_cruise[1]
		max_torque = _pre_cruise[2]
		reverse_thrust = _pre_cruise[3]
		left_thrust = _pre_cruise[4]
		right_thrust = _pre_cruise[5]
		_ghost = true   # solid again when the ship overlaps nothing (_ghost_check)


## After cruise: collision returns only when the hull overlaps nothing (system-cruise.md).
func _ghost_check() -> void:
	collision_mask = _solid[1]
	var params := PhysicsTestMotionParameters3D.new()
	params.from = global_transform
	params.motion = Vector3.ZERO
	if PhysicsServer3D.body_test_motion(get_rid(), params, null):
		collision_mask = 0
		return
	collision_layer = _solid[0]
	_ghost = false


# ─── Physics process ─────────────────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	if _ghost:
		_ghost_check()
	if systems.is_disrupted():
		_update_disruption(delta)
	_perf.begin("Physics.thruster_allocation")
	_apply_thrust_forces()
	if system_on(&"engines"):   # flight assist: a ship with dead engines keeps its momentum
		_apply_alignment_drag()
	_apply_ambient_drag()
	_perf.end("Physics.thruster_allocation")

	# Reset per-frame overrides — anything wanting elevated alignment drag
	# must write it again next frame
	alignment_drag_current = alignment_drag_base

	# Combat resource regen
	_update_shield_regen(delta)
	_update_power(delta)
	time_since_last_hit += delta


# ─── System disruption ───────────────────────────────────────────────────────

func system_on(system: StringName) -> bool:
	return systems.is_on(system) and not (is_derelict() and system in Boarding.CFG.derelict_systems)


# ─── Crew ────────────────────────────────────────────────────────────────────

## Limits from resolved stats; a ship with no crew yet gets a full crew, else its crew is cut to the limits.
func set_crew_limits(stats: Dictionary) -> void:
	crew_limits = Boarding.limits(stats, _size_class())
	crew = Boarding.full(crew_limits) if crew.is_empty() else Boarding.clamp_crew(crew, crew_limits)


func set_crew(c: Dictionary) -> void:
	crew = Boarding.clamp_crew(c, crew_limits)
	if _event_bus and not replica:
		_event_bus.crew_changed.emit(self, int(crew["sailors"]), int(crew["marines"]))


func crew_heads() -> int:
	return Boarding.heads(crew)


## A boarding capture (system-crew_and_boarding.md §4): the ship takes the side of `by` in place.
## Faction, owner and groups only; no motion is written. Hull colours stay as they were.
func change_side(by: Ship, peer: int) -> void:
	faction = by.faction
	owner_peer = peer
	for g in [&"enemies", &"player_fleet", &"looters"]:
		if by.is_in_group(g):
			add_to_group(g)
		else:
			remove_from_group(g)


func _on_captured_replica(ship: Node, by: Node, _faction: String, peer: int) -> void:
	if ship == self and by is Ship:
		change_side(by as Ship, peer)


func skill() -> PilotSkill:
	return Pilots.skill_of(pilot)


## A player fleet ship with a crew needs a pilot before the AI can fly it (system-pilots.md §6).
func ai_can_fly() -> bool:
	return is_player or not pilot.is_empty() or int(crew_limits.get("capacity", 0)) == 0 \
			or not is_in_group("player_fleet")


## Reload and disruption recovery factor (1 with crew_required aboard).
func crew_factor() -> float:
	return Boarding.factor(crew, crew_limits)


## No crew aboard a ship with quarters: engines, steering and weapons are off.
func is_derelict() -> bool:
	return Boarding.derelict(crew, crew_limits)


## A target lock is possible: sensors on and not jammed at level 2 or more (system-jamming.md §7).
func has_lock() -> bool:
	return system_on(&"sensors") and jammed_level < 2


## The one call for every disruption source (EMP, electrified grapple, ...).
func disrupt(system: StringName, amount: float) -> void:
	systems.add(system, amount)
	if _arcs == null and systems.is_disrupted() and DisplayServer.get_name() != "headless":
		_arcs = DisruptionArcs.new()
		add_child(_arcs)


func disrupt_all(amount: float) -> void:
	for system in SystemDisruption.SYSTEMS:
		disrupt(system, amount)


## Heat from a hit on every weapon hardpoint (DamageTypeData.weapon_heat): the weapons can overheat.
func heat_weapons(amount: float) -> void:
	for hp: HardpointComponent in get_hardpoints():
		hp.apply_heat(amount)


## Factor on the disruption and the weapon heat of one hit: larger ships take less.
func disruption_scale() -> float:
	return float(systems.cfg.hit_scale.get(_size_class(), 1.0))


## Shield that absorbs hits now: 0 while the shield system is off (the value is kept).
func active_shield() -> float:
	return shield_hp if system_on(&"shields") and has_power() else 0.0


func _size_class() -> StringName:
	var def: ShipDefinition = ContentRegistry.get_ship(class_id)
	return def.size_class if def != null else &""


func _update_disruption(delta: float) -> void:
	for system in systems.tick(delta, float(systems.cfg.recover_per_sec.get(_size_class(), 0.1)) * crew_factor()):
		if _event_bus:
			_event_bus.system_state_changed.emit(self, system, systems.state(system))
	linear_damp = _linear_drag if system_on(&"engines") else 0.0


# ─── Assisted Steering ────────────────────────────────────────────────────────

func _compute_steering_torque() -> float:
	return steering_torque(input_aim_target, max_torque, steering_brake, _BALANCE.steering_settle_gain)


# ─── Thruster Budget Allocation ───────────────────────────────────────────────

func _apply_thrust_forces() -> void:
	# 1. Compute desired torque from assisted steering
	var torque_demand := _compute_steering_torque() if system_on(&"steering") else 0.0
	var torque_cost := absf(torque_demand) * torque_thrust_ratio
	var remaining := maxf(0.0, thruster_force - torque_cost)

	# 2. Translation gets whatever is left
	var forward_dir := get_heading()
	var right_dir := transform.basis.x
	var fwd := input_forward
	var strafe := input_strafe

	# Clamp diagonal input to unit magnitude — no extra thrust for holding W+D
	var input_len_sq := fwd * fwd + strafe * strafe
	if input_len_sq > 1.0:
		var inv_len := 1.0 / sqrt(input_len_sq)
		fwd *= inv_len
		strafe *= inv_len

	if not system_on(&"engines"):
		fwd = 0.0
		strafe = 0.0

	throttle = clampf(fwd, 0.0, 1.0)

	# Each direction has its own thrust; turning takes the same share from all of them.
	var share := remaining / thruster_force if thruster_force > 0.0 else 0.0
	var axial := fwd * (thruster_force if fwd >= 0.0 else reverse_thrust)
	var lateral := strafe * (right_thrust if strafe >= 0.0 else left_thrust)
	var translation_force := (forward_dir * axial + right_dir * lateral) * share

	# 3. Hand off to Jolt
	apply_central_force(translation_force)
	apply_torque(Vector3(0.0, torque_demand, 0.0))


# ─── Alignment Drag ──────────────────────────────────────────────────────────

func _apply_alignment_drag() -> void:
	var heading := get_heading()
	var v := linear_velocity
	v.y = 0.0

	var axial := heading * v.dot(heading)
	var lateral := v - axial

	# Drag force opposes lateral velocity, scaled by the current coefficient
	var drag_force := -lateral * alignment_drag_current * mass
	apply_central_force(drag_force)


## Drag from a gas cloud (system-sites_hazard.md): a hazard zone writes `ambient_drag` (1/s) each
## physics tick it holds the ship; it is applied as a force (physics-only rule) and reset here.
var ambient_drag: float = 0.0


func _apply_ambient_drag() -> void:
	if ambient_drag > 0.0:
		apply_central_force(-linear_velocity * Vector3(1.0, 0.0, 1.0) * ambient_drag * mass)
		ambient_drag = 0.0


# ─── Combat Resource Regen ────────────────────────────────────────────────────

func _update_shield_regen(delta: float) -> void:
	if shield_max <= 0.0 or shield_hp >= shield_max or not system_on(&"shields") or not has_power():
		return
	if time_since_last_hit < shield_regen_delay:
		return
	if power_current < shield_regen_power_draw * delta:
		return
	var regen := shield_regen_rate * delta
	shield_hp = minf(shield_hp + regen, shield_max)
	power_current -= shield_regen_power_draw * delta


## One supply (system-loadout.md §5): the core's output fills the capacitor, the constant draw empties it.
func _update_power(delta: float) -> void:
	var made := power_regen if system_on(&"power") else 0.0
	var used := power_draw if has_power() else 0.0
	power_current = clampf(power_current + (made - used) * delta, 0.0, power_capacity)


# ─── Power Draw (weapons, modules in use) ────────────────────────────────────

## False after the capacitor ran empty, until it is back to `power_restart_fraction`: weapons cannot fire
## and modules stop. Parts and modules draw nothing while false.
func has_power() -> bool:
	if power_current <= 0.0:
		_starved = true
	elif _starved and power_current >= power_capacity * _BALANCE.power_restart_fraction:
		_starved = false
	return not _starved


func draw_power(amount: float) -> bool:
	if has_power() and power_current >= amount:
		power_current -= amount
		return true
	return false


## Drain power per frame (rate in units/sec). Returns true if sufficient energy.
func drain_power(rate: float, delta: float) -> bool:
	return draw_power(rate * delta)


# ─── Collision contacts (phase-damage_resolution.md §Collision damage) ───────

## Reads the contacts only; writes no motion. One `ship_collided` per collider above the minimum closing speed.
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var count := state.get_contact_count()
	if count == 0 or replica or _event_bus == null:
		return
	var best := {}   # collider -> [closing speed, own shape index]
	for i in count:
		var closing := (state.get_contact_local_velocity_at_position(i)
				- state.get_contact_collider_velocity_at_position(i)).dot(-state.get_contact_local_normal(i))
		if closing < ShipParts.CFG.collision_min_speed_mps:
			continue
		var other := state.get_contact_collider_object(i)
		if other != null and (not best.has(other) or closing > best[other][0]):
			best[other] = [closing, state.get_contact_local_shape(i)]
	for other: Object in best:
		var body := other as RigidBody3D
		var mu := mass   # static, frozen or non-rigid collider: infinite mass
		if body != null and not body.freeze:
			mu = mass * body.mass / (mass + body.mass)
		_event_bus.ship_collided.emit(self, other as Node, _part_of_shape(best[other][1]), best[other][0], mu)


func _part_of_shape(index: int) -> StringName:
	var owner_node := shape_owner_get_owner(shape_find_owner(index))
	return StringName(owner_node.get_meta(&"part_category", "")) if owner_node != null else &""


# ─── Part damage (phase-damage_resolution.md §Part damage) ───────────────────

## Armor cuts `amount`; the part loses the cut damage. Returns the hull damage after armor.
func hit_part(category: StringName, amount: float) -> float:
	if parts == null:
		return amount
	var r := parts.hit(category, amount)
	if r[1]:
		_break_part(category)
	return r[0]


## A ram: a whole part with armor of at least ram_armor_min (§Ramming).
func has_ram() -> bool:
	return parts != null and parts.has_ram()


## category -> missing HP, for the ship transfer record.
func part_damage() -> Dictionary:
	return parts.missing() if parts != null else {}


## Restores the missing HP of a record after a rebuild (warp, undock). Broken parts break again.
func restore_parts(missing: Dictionary) -> void:
	if parts == null:
		return
	for category: String in missing:
		var p: Dictionary = parts.parts.get(StringName(category), {})
		if not p.is_empty():
			p["hp"] = maxf(float(p["max"]) - float(missing[category]), 0.0)
			if p["hp"] <= 0.0:
				_break_part(StringName(category))


func _break_part(category: StringName) -> void:
	for hp: HardpointComponent in parts.parts[category]["hardpoints"]:
		if is_instance_valid(hp) and hp.damage_state != "destroyed":
			hp.destroy()
			if _event_bus:
				_event_bus.hardpoint_destroyed.emit(self, hp.hardpoint_id)
	if _event_bus:
		_event_bus.part_destroyed.emit(self, category)
	var broken := parts.broken_systems()
	for system in SystemDisruption.SYSTEMS:
		var b := broken.has(system)
		if b != (systems.state(system) == SystemDisruption.BROKEN):
			systems.set_broken(system, b)
			if _event_bus:
				_event_bus.system_state_changed.emit(self, system, systems.state(system))


# ─── Damage (SpaceBody contract) ─────────────────────────────────────────────

func apply_damage(amount: float, attacker_id: int = -1) -> void:
	time_since_last_hit = 0.0

	var was_above: bool = hull_hp / hull_max >= _BALANCE.hull_critical_fraction
	hull_hp -= amount

	if hull_hp <= 0.0:
		_die()
	elif was_above and hull_hp / hull_max < _BALANCE.hull_critical_fraction and _event_bus:
		_event_bus.hull_critical.emit(self, hull_hp / hull_max)


func _die() -> void:
	queue_free()


# ─── Warp drive query delegates ───────────────────────────────────────────────

var warp_state: String:
	get:
		if _warp_drive != null:
			return _warp_drive.get_state_name()
		return "IDLE"


var warp_charge: float:
	get:
		if _warp_drive != null:
			return _warp_drive.get_charge_ratio()
		return 0.0


func is_warp_active() -> bool:
	if _warp_drive != null:
		return _warp_drive.is_warp_active()
	return false

