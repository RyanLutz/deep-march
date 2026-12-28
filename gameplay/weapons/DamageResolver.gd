extends Node
class_name DamageResolver

## One per location instance (system-instance_isolation.md §5). Sole subscriber to its
## instance bus's `projectile_impact`; turns weapon hits into `apply_damage()` calls.

var _event_bus: Node = null
var _content_registry: Node = null

func _ready() -> void:
	_event_bus = LocationEventBus.of(self)
	_content_registry = ContentRegistry
	if _event_bus:
		_event_bus.projectile_impact.connect(_on_projectile_impact)
		_event_bus.hazard_damage.connect(_on_hazard_damage)
		_event_bus.ship_collided.connect(_on_ship_collided)

func _on_projectile_impact(position: Vector3, weapon_id: String, owner_id: int, target: Node) -> void:
	PerformanceMonitor.begin("HitDetection.component_resolve")
	_resolve(position, weapon_id, owner_id, target)
	PerformanceMonitor.end("HitDetection.component_resolve")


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
	var dt: DamageTypeData = _content_registry.get_damage_type("collision") if _content_registry else null
	_apply(ship, raw, dt.vs_shields if dt else 1.0, dt.vs_hull if dt else 1.0, part, Vector3.ZERO, 0, false, 0.0, false)


func _resolve(position: Vector3, weapon_id: String, owner_id: int, target: Node) -> void:
	if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
		return

	# 1. Resolve weapon data (typed resource — get_weapon returns WeaponDefinition or null)
	var weapon_data: WeaponDefinition = null
	if _content_registry and _content_registry.has_method("get_weapon"):
		weapon_data = _content_registry.get_weapon(weapon_id)
	if weapon_data == null:
		return

	var stats: Dictionary = weapon_data.stats
	var mine_rate := float(stats.get("mine_units_per_sec", 0.0))
	if mine_rate > 0.0 and target is SiteBody and (target as SiteBody).is_mineable():
		PerformanceMonitor.begin("Mining.beam")
		_mine(target as SiteBody, owner_id, mine_rate * get_physics_process_delta_time())
		PerformanceMonitor.end("Mining.beam")
		return   # a mining beam does not damage ore
	var raw_damage: float = float(stats.get("damage", 0.0))
	# Beams hit once per physics tick: damage per hit = damage_per_second × tick (D-3).
	if raw_damage == 0.0 and stats.has("damage_per_second"):
		raw_damage = float(stats.get("damage_per_second", 0.0)) * get_physics_process_delta_time()

	# Damage type multipliers — data/damage_types/<type>.tres (weapons spec §11).
	# Missile archetypes share one damage type, same mapping as ProjectileManager.
	var archetype: String = weapon_data.archetype
	var damage_type_id: String = "missile" if archetype.begins_with("missile") else archetype
	if not weapon_data.damage_type.is_empty():
		damage_type_id = weapon_data.damage_type
	var damage_type: DamageTypeData = _content_registry.get_damage_type(damage_type_id) if _content_registry else null
	var vs_shields: float = damage_type.vs_shields if damage_type else 1.0
	var vs_hull: float = damage_type.vs_hull if damage_type else 1.0

	# Part hit: the nearest part to the hit point (§Part damage).
	var part := &""
	if target is Ship and (target as Ship).parts != null:
		part = (target as Ship).parts.at((target as Ship).to_local(position))
	var local := (target as Node3D).to_local(position) if target is Node3D else Vector3.ZERO
	_apply(target, raw_damage, vs_shields, vs_hull, part, local, owner_id, false,
			float(stats.get("disruption_per_hit", 0.0)), false)


## The one damage path (phase-damage_resolution.md §One damage path): shield, part armor and HP, hull,
## ship_damaged, ship_destroyed. `always_report`: emit ship_damaged also when nothing was taken (hazards).
func _apply(target: Node, raw: float, vs_shields: float, vs_hull: float, part: StringName, hit_local: Vector3,
		owner_id: int, bypass_shields: bool, disruption: float, always_report: bool) -> void:
	if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
		return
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
		_event_bus.ship_destroyed.emit(target, (target as Node3D).global_position if target is Node3D else Vector3.ZERO, faction)

static func _shield_of(target: Node) -> float:
	if target is Ship:
		return (target as Ship).active_shield()
	return target.shield_hp if "shield_hp" in target else 0.0


## One mining beam tick (system-mining.md §5): whole units go from the body to the hold of the firing ship.
## Fractions add up per ship (meta), so two beams mine twice as fast.
func _mine(body: SiteBody, owner_id: int, amount: float) -> void:
	var ship := EntityRegistry.of(body).get_entity(owner_id) as Ship
	if ship == null or ship.is_queued_for_deletion():
		return
	var good := String(body.ore_good())
	var room := ship.cargo_volume - Cargo.volume(ship.cargo, ContentRegistry.goods)
	if room + 0.0001 < Cargo.volume({good: 1}, ContentRegistry.goods):
		ship.set_meta(&"mine_part", 0.0)
		var now := Time.get_ticks_msec()
		if now >= int(ship.get_meta(&"hold_full_next", 0)):
			ship.set_meta(&"hold_full_next", now + 1000)
			_event_bus.mining_hold_full.emit(ship)
		return
	var part := float(ship.get_meta(&"mine_part", 0.0)) + amount
	if part >= 1.0:   # the beam rate is far below one unit per tick
		part -= 1.0
		var hold := ship.cargo.duplicate()
		hold[good] = int(hold.get(good, 0)) + 1
		ship.set_cargo(hold)
		var rec: PlayerRecord = Session.record_of_ship(ship.net_id)
		if rec != null and rec.controlled_id == ship.net_id:
			Session.economy.send_cargo(rec.peer_id, ship.net_id, ship.cargo, ship.cargo_volume)
		_event_bus.ore_mined.emit(ship, body, StringName(good), body.units_left() - 1)
		body.take_ore(1)
	ship.set_meta(&"mine_part", part)
