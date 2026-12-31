extends Node
class_name DamageResolver

## One per location instance (system-instance_isolation.md §5). Server only. Runs the results of projectile
## triggers (system-projectile_data.md §5) and every other damage source of its instance bus.

const _BALANCE = preload("res://core/resources/default_balance.tres")

var _event_bus: Node = null
var _content_registry: Node = null
## Projectiles that stay on an object without a cable (`attach`): {def, target, at (body space), owner_id, depth, age}.
var _attached: Array[Dictionary] = []


## The shot whose trigger runs now.
class Shot:
	var def: ProjectileDefinition
	var at: Vector3
	var normal := Vector3.UP
	var flight: Vector3     # flight velocity; for an instant projectile its direction
	var owner_id: int
	var target: Node = null
	var surface: StringName = &""   # "" = nothing was hit
	var scale := 1.0        # share of one hit: the charge share, times the physics tick of a continuous beam
	var depth := 0


func _ready() -> void:
	_event_bus = LocationEventBus.of(self)
	_content_registry = ContentRegistry
	if _event_bus:
		_event_bus.projectile_impact.connect(_on_projectile_impact)
		_event_bus.projectile_triggered.connect(_on_projectile_triggered)
		_event_bus.hazard_damage.connect(_on_hazard_damage)
		_event_bus.ship_collided.connect(_on_ship_collided)


## `target` null: another projectile was hit (its damage is done by the pool that holds it).
func _on_projectile_impact(position: Vector3, projectile_id: String, owner_id: int, target: Node,
		normal := Vector3.UP, velocity := Vector3.ZERO, scale := 1.0, depth := 0) -> void:
	if target != null and (not is_instance_valid(target) or target.is_queued_for_deletion()):
		return
	var shot := _shot(position, projectile_id, owner_id, velocity, depth)
	if shot.def == null:
		return
	PerformanceMonitor.begin("HitDetection.component_resolve")
	shot.normal = normal
	shot.scale = scale
	shot.target = target
	shot.surface = SurfaceData.of(target) if target != null else &"projectile"
	for t in shot.def.impact_triggers(shot.surface):
		_run(shot, t)
	if target != null:
		_push(shot)
	PerformanceMonitor.end("HitDetection.component_resolve")


## A time, distance, interval, proximity or destroyed trigger. `target`: the ship that is near, or null.
func _on_projectile_triggered(position: Vector3, projectile_id: String, trigger: int, owner_id: int, target: Node,
		velocity: Vector3, depth: int, scale := 1.0) -> void:
	var shot := _shot(position, projectile_id, owner_id, velocity, depth)
	if shot.def == null or trigger >= shot.def.triggers.size():   # the weapon lab removed it while the shot was in flight
		return
	shot.target = target
	shot.scale = scale
	PerformanceMonitor.begin("HitDetection.component_resolve")
	_run(shot, shot.def.triggers[trigger])
	PerformanceMonitor.end("HitDetection.component_resolve")


func _shot(position: Vector3, projectile_id: String, owner_id: int, velocity: Vector3, depth: int) -> Shot:
	var s := Shot.new()
	s.def = _content_registry.get_projectile(projectile_id)
	s.at = position
	s.owner_id = owner_id
	s.flight = velocity
	s.depth = depth
	return s


# ─── Results ─────────────────────────────────────────────────────────────────

## `reflect`, `pierce`, `end` and a cable are done by the pool and by TetherService.
func _run(shot: Shot, trigger: ProjectileTrigger) -> void:
	var ore := trigger.has_result("mine") and shot.target is SiteBody and (shot.target as SiteBody).is_mineable()
	for r in trigger.results:
		match r.kind:
			"damage":
				if not ore:   # a mining beam does not damage ore (system-mining.md §5)
					_damage(shot, r)
			"explode":
				_explode(shot, r)
			"spawn":
				_spawn(shot, r)
			"attach":
				if r.cable == null and shot.surface != &"" and shot.target is Node3D:
					_attach(shot)
			"mine":
				if ore:
					PerformanceMonitor.begin("Mining.beam")
					_mine(shot.target as SiteBody, shot.owner_id, r.mine_rate * shot.scale, r.mine_tier)
					PerformanceMonitor.end("Mining.beam")
			"effect":
				_effect(shot, r, trigger)


func _damage(shot: Shot, r: ProjectileResult) -> void:
	var target := shot.target
	if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
		return
	var part := &""
	if target is Ship and (target as Ship).parts != null:   # the part nearest to the hit point (§Part damage)
		part = (target as Ship).parts.at((target as Ship).to_local(shot.at))
	var local := (target as Node3D).to_local(shot.at) if target is Node3D else Vector3.ZERO
	_typed_damage(target, r.amount * shot.scale, r.damage_type, part, local, shot.owner_id)


## `raw` damage points of one damage type (data/damage_types/) on any object.
func _typed_damage(target: Node, raw: float, damage_type: String, part: StringName, local: Vector3, owner_id: int) -> void:
	var dt: DamageTypeData = _content_registry.get_damage_type(damage_type)
	if dt == null:
		_apply(target, raw, 1.0, 1.0, part, local, owner_id, false, 0.0, false, 0.0, damage_type)
		return
	var vs_body := dt.vs_rock if SurfaceData.of(target) == &"rock" else dt.vs_hull
	_apply(target, raw, dt.vs_shields, vs_body, part, local, owner_id, false, raw * dt.vs_systems, false, raw * dt.weapon_heat, damage_type)


## Every object in the radius takes the full amount, also the launcher.
func _explode(shot: Shot, r: ProjectileResult) -> void:
	_event_bus.explosion_triggered.emit(shot.at, r.radius, 1.0)
	var pool := get_parent().get_node("ProjectileManager")
	for target: Node3D in pool.call(&"BodiesNear", shot.at, r.radius, _BALANCE.explosion_max_objects):
		if not is_instance_valid(target):
			continue
		var part := &""
		if target is Ship and (target as Ship).parts != null:
			part = (target as Ship).parts.at((target as Ship).to_local(shot.at))
		_typed_damage(target, r.amount * shot.scale, r.damage_type, part, target.to_local(shot.at), shot.owner_id)
	pool.call(&"BlastProjectiles", shot.at, r.radius, r.amount * shot.scale, r.damage_type)


## New projectiles, evenly spaced over `spread` around the flight direction. Stops at `spawn_depth_max`.
func _spawn(shot: Shot, r: ProjectileResult) -> void:
	var def: ProjectileDefinition = _content_registry.get_projectile(r.projectile)
	if def == null or shot.depth >= _BALANCE.spawn_depth_max:
		return
	var forward := Vector3(shot.flight.x, 0.0, shot.flight.z)
	forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	# From a surface the children leave it; the parent's speed ended there.
	var base := shot.flight if shot.surface == &"" else Vector3.ZERO
	var from := shot.at
	if shot.surface != &"":
		var n := Vector3(shot.normal.x, 0.0, shot.normal.z).normalized()
		forward = forward.bounce(n) if n != Vector3.ZERO and forward.dot(n) < 0.0 else -forward
		from += forward * _BALANCE.spawn_surface_gap_m
	var step := deg_to_rad(r.spread) / (r.count if r.spread >= 360.0 else maxi(r.count - 1, 1))
	for i in r.count:
		var angle := 0.0 if r.count == 1 else i * step - deg_to_rad(r.spread) * 0.5
		launch(_event_bus, def, from, forward.rotated(Vector3.UP, angle), base, shot.owner_id, shot.depth + 1, "",
				1.0 if shot.def.movement == "instant" else shot.scale)   # the scale of a beam can be its tick


## Starts one projectile of any movement. `velocity`: of the ship or the parent projectile. Returns the start
## velocity. `hardpoint_id`: the muzzle, "" for a spawned projectile. Used by WeaponComponent too.
static func launch(bus: LocationEventBus, def: ProjectileDefinition, from: Vector3, direction: Vector3, velocity: Vector3,
		owner_id: int, depth: int, hardpoint_id: String, scale: float) -> Vector3:
	var start := Vector3(velocity.x, 0.0, velocity.z)
	match def.movement:
		"instant":
			bus.request_fire_hitscan.emit(Vector3(from.x, 0.0, from.z), direction, def.range, def.id, owner_id, hardpoint_id, scale, depth)
		"coast":
			start = direction * def.launch_speed + start
			bus.request_spawn_dumb.emit(from, start, depth, def.id, owner_id, scale)
		"thrust":
			bus.request_spawn_guided.emit(from, start, depth, def.id, owner_id, direction, scale)
		"arc":
			bus.request_spawn_arc.emit(from, start, depth, def.id, owner_id, direction, scale)
	return start


func _effect(shot: Shot, r: ProjectileResult, trigger: ProjectileTrigger) -> void:
	var id := r.effect.id if r.effect != null else ""
	if id.is_empty():
		id = _content_registry.default_effect(shot.def, trigger, String(shot.surface))
	_event_bus.projectile_hit.emit(shot.at, shot.normal, id, r.effect.values() if r.effect != null else {},
			r.sound.resource_path if r.sound != null else "")


## The push on a hit (system-projectile_data.md §3): momentum of the projectile, or `impact_force` for a beam.
## A force on the body for this one physics tick.
func _push(shot: Shot) -> void:
	var body := shot.target as RigidBody3D if is_instance_valid(shot.target) else null
	if body == null or body.freeze or body.is_queued_for_deletion():
		return
	var force := Vector3.ZERO
	if shot.def.movement == "instant":
		force = shot.flight * shot.def.impact_force
	elif shot.def.mass > 0.0:
		force = (shot.flight - body.linear_velocity) * shot.def.mass / get_physics_process_delta_time()
	force.y = 0.0
	if force != Vector3.ZERO:
		var arm := shot.at - body.global_position
		body.apply_force(force, Vector3(arm.x, 0.0, arm.z))


# ─── Attached projectiles ────────────────────────────────────────────────────

## `attach` with no cable: the flight ends and the projectile stays on the object as a record. Its time and
## interval triggers count from now.
# ponytail: a record, not a body: nothing draws it and it cannot be shot down; make it a node when a swarm needs that.
func _attach(shot: Shot) -> void:
	_attached.append({"def": shot.def, "target": shot.target, "at": (shot.target as Node3D).to_local(shot.at),
		"owner_id": shot.owner_id, "depth": shot.depth, "scale": shot.scale, "age": 0.0})


func _physics_process(delta: float) -> void:
	if _attached.is_empty():
		return
	PerformanceMonitor.begin("HitDetection.component_resolve")
	for i in range(_attached.size() - 1, -1, -1):
		var a := _attached[i]
		if not is_instance_valid(a["target"]) or (a["target"] as Node).is_queued_for_deletion():
			_attached.remove_at(i)
			continue
		var target := a["target"] as Node3D
		var before: float = a["age"]
		a["age"] = before + delta
		for t: ProjectileTrigger in (a["def"] as ProjectileDefinition).triggers:
			if not (t.condition == "time" and before < t.value and a["age"] >= t.value) \
					and not (t.condition == "interval" and t.value > 0.0 and floorf(a["age"] / t.value) > floorf(before / t.value)):
				continue
			var shot := Shot.new()
			shot.def = a["def"]
			shot.target = target
			shot.at = target.to_global(a["at"]) * Vector3(1, 0, 1)
			shot.normal = (shot.at - target.global_position).normalized()
			shot.flight = -shot.normal
			shot.surface = SurfaceData.of(target)
			shot.owner_id = a["owner_id"]
			shot.depth = a["depth"]
			shot.scale = a["scale"]
			_run(shot, t)
			if t.has_result("end"):
				_attached.remove_at(i)
				break
			if not is_instance_valid(target):
				break
	PerformanceMonitor.end("HitDetection.component_resolve")


# ─── Projectiles as targets (system-projectile_data.md §6) ───────────────────

## Damage that `attacker` does to `victim` on a hit.
static func projectile_damage(attacker: ProjectileDefinition, victim: ProjectileDefinition) -> float:
	return attacker.impact_damage("projectile", func(type: String) -> float: return projectile_multiplier(victim, type))


static func projectile_multiplier(victim: ProjectileDefinition, damage_type: String) -> float:
	return float(victim.damage_multipliers.get(damage_type, 1.0))


# ─── Other damage sources ────────────────────────────────────────────────────

## Hazard damage (system-sites_hazard.md): mine blast (shields absorb) and radiation (`bypass_shields`:
## hull only). No damage type, no part.
func _on_hazard_damage(target: Node, amount: float, bypass_shields: bool, _source: StringName) -> void:
	if amount <= 0.0:
		return
	_apply(target, amount, 1.0, 1.0, &"", Vector3.ZERO, 0, bypass_shields, 0.0, true)


## Collision damage (phase-damage_resolution.md §Collision damage): impact = reduced mass × closing speed above
## the minimum; damage type `collision`; the part whose shape touched. No attacker (proposal).
func _on_ship_collided(ship: Node, _other: Node, part: StringName, closing_mps: float, reduced_mass: float) -> void:
	var cfg := ShipParts.CFG
	var raw := reduced_mass * maxf(closing_mps - cfg.collision_min_speed_mps, 0.0) * cfg.collision_damage_per_impulse
	if raw <= 0.0:
		return
	if _other is Ship:
		ship.set_meta(&"last_attacker_id", (_other as Ship).net_id)   # a ram counts for kill credit
	var dt: DamageTypeData = _content_registry.get_damage_type("collision") if _content_registry else null
	_apply(ship, raw, dt.vs_shields if dt else 1.0, dt.vs_hull if dt else 1.0, part, Vector3.ZERO, 0, false, 0.0, false,
			0.0, "collision")


## The one damage path (phase-damage_resolution.md §One damage path): shield, part armor and HP, hull,
## ship_damaged, ship_destroyed. `always_report`: emit ship_damaged also when nothing was taken (hazards).
func _apply(target: Node, raw: float, vs_shields: float, vs_hull: float, part: StringName, hit_local: Vector3,
		owner_id: int, bypass_shields: bool, disruption: float, always_report: bool, weapon_heat := 0.0,
		damage_type := "") -> void:
	if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
		return
	if owner_id > 0 and owner_id != EntityRegistry.id_of(target):
		# Friendly fire off (system-arena.md §6): the match lists its ships on the instance root.
		if target is Ship and get_parent().get_meta(&"no_friendly_fire", {}).get(owner_id, "") == (target as Ship).faction:
			return
		target.set_meta(&"last_attacker_id", owner_id)   # kill credit also when the shooter is dead
	var shield_hp := _shield_of(target)
	var absorbed := 0.0
	var remaining := raw
	# No bleed-through (N-01): the hull takes only the raw damage the shield could not absorb.
	if not bypass_shields and shield_hp > 0.0 and vs_shields > 0.0:
		absorbed = minf(raw * vs_shields, shield_hp)
		remaining = maxf(0.0, raw - absorbed / vs_shields)
		target.shield_hp = maxf(0.0, shield_hp - absorbed)
		# Any hit, shield or hull, resets the shield regen delay (weapons spec §7, D-2).
		if "time_since_last_hit" in target:
			target.time_since_last_hit = 0.0
		if _event_bus and target is Node3D:
			_event_bus.shield_hit.emit(target as Node3D, hit_local)
		if target.shield_hp <= 0.0 and _event_bus:
			_event_bus.shield_depleted.emit(target)

	var hull := remaining * vs_hull
	if hull > 0.0 and part != &"" and target is Ship:
		hull = (target as Ship).hit_part(part, hull)   # armor, part HP, broken part (§Part damage)

	# owner_id is the attacker's net_id (system-instance_isolation.md §4).
	var attacker: Node = EntityRegistry.of(target).get_entity(owner_id) if owner_id > 0 else null
	if hull > 0.0 and target.has_method("apply_damage"):
		target.apply_damage(hull, owner_id)
	# F5: shield hits count as damage taken too (warp interrupt sum, combat lock, stance, hit flash).
	var taken := absorbed + hull
	# Disruption (system-tethers_and_disruption.md §4): only a hit that found no shield.
	var disrupts := disruption > 0.0 and shield_hp <= 0.0 and target is Ship
	if disrupts:
		(target as Ship).disrupt_all(disruption * (target as Ship).disruption_scale())
		(target as Ship).time_since_last_hit = 0.0
	if weapon_heat > 0.0 and shield_hp <= 0.0 and target is Ship:
		(target as Ship).heat_weapons(weapon_heat * (target as Ship).disruption_scale())
	if (taken > 0.0 or disrupts or always_report) and _event_bus:   # a disrupting hit is an attack, also with amount 0
		_event_bus.ship_damaged.emit(target, attacker, taken)

	if not is_instance_valid(target):
		return
	var target_hull: float = 999.0
	if target.has_method("get_hull"):
		target_hull = target.get_hull()
	elif "hull_hp" in target:
		target_hull = target.hull_hp
	if target_hull <= 0.0 and _event_bus:
		var faction: String = String(target.faction) if "faction" in target else "unknown"
		_event_bus.ship_destroyed.emit(target, (target as Node3D).global_position if target is Node3D else Vector3.ZERO, faction, damage_type)

static func _shield_of(target: Node) -> float:
	if target is Ship:
		return (target as Ship).active_shield()
	return target.shield_hp if "shield_hp" in target else 0.0


static func _once_a_second(ship: Ship, key: StringName) -> bool:
	var now := Time.get_ticks_msec()
	if now < int(ship.get_meta(key, 0)):
		return false
	ship.set_meta(key, now + 1000)
	return true


## One mining beam tick (system-mining.md §5): whole units go from the body to the hold of the firing ship.
## Fractions add up per ship (meta), so two beams mine twice as fast.
func _mine(body: SiteBody, owner_id: int, amount: float, mine_tier: int) -> void:
	var ship := EntityRegistry.of(body).get_entity(owner_id) as Ship
	if ship == null or ship.is_queued_for_deletion():
		return
	if mine_tier < body.hardness():   # no ore; the screen shows the tier it needs (user 2026-12-29)
		if _once_a_second(ship, &"too_hard_next"):
			_event_bus.mining_too_hard.emit(ship, body.hardness())
		return
	var good := String(body.ore_good())
	var room := ship.cargo_volume - Cargo.volume(ship.cargo, ContentRegistry.goods)
	if room + 0.0001 < Cargo.volume({good: 1}, ContentRegistry.goods):
		ship.set_meta(&"mine_part", 0.0)
		if _once_a_second(ship, &"hold_full_next"):
			_event_bus.mining_hold_full.emit(ship)
		return
	var part := float(ship.get_meta(&"mine_part", 0.0)) + amount
	if part >= 1.0:   # the beam rate is far below one unit per tick
		part -= 1.0
		ship.add_cargo(good, 1)
		_event_bus.ore_mined.emit(ship, body, StringName(good), body.units_left() - 1)
		body.take_ore(1)
	ship.set_meta(&"mine_part", part)
