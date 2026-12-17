extends SiteBody
class_name Mine

## A mine (system-sites_hazard.md): a still SiteBody with `look.mine` {trigger_radius_m, blast_radius_m,
## damage, visible_range_m, effect}. It explodes when a ship comes within the trigger radius, or when
## anything damages it (a shot). The blast goes through the DamageResolver (bus `hazard_damage`).
## Server only: a replica (net_id != 0) is a picture. Built by LocationSpawner.spawn_asteroid.

var _detonated: bool = false
var _replica: bool = false


func _ready() -> void:
	_replica = net_id != 0   # a client replica is spawned with the server's id; the server gets its id in register
	super._ready()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _replica or _detonated:
		return
	var r2 := pow(float(_cfg().get("trigger_radius_m", 0.0)), 2.0)
	for s: Node3D in EntityRegistry.of(self).query(&"ship"):   # ponytail: every tick, all ships; add a check interval if mines x ships grows
		if is_instance_valid(s) and not s.is_queued_for_deletion() \
				and _flat(s.global_position - global_position) <= r2:
			detonate()
			return


## Any damage sets the mine off (a shot, a blast next to it).
func apply_damage(_amount: float, _attacker_id: int = -1) -> void:
	if not _replica:
		detonate()


func detonate() -> void:
	if _detonated:
		return
	_detonated = true
	var c := _cfg()
	var r2 := pow(float(c.get("blast_radius_m", 0.0)), 2.0)
	if _event_bus != null:
		for s: Node3D in EntityRegistry.of(self).query(&"ship"):
			if is_instance_valid(s) and not s.is_queued_for_deletion() \
					and _flat(s.global_position - global_position) <= r2:
				_event_bus.hazard_damage.emit(s, float(c.get("damage", 0.0)), false, &"mine")
		_event_bus.effect_requested.emit(String(c.get("effect", "explosion_small")), global_position, {})
		_event_bus.explosion_triggered.emit(global_position, float(c.get("blast_radius_m", 0.0)), 0.6)
	queue_free()


func setup_mesh(scale_factor: float) -> void:
	super.setup_mesh(scale_factor)
	var range_m := float(_cfg().get("visible_range_m", 0.0))
	if _mesh != null and range_m > 0.0:   # hidden from the eye at long range (the scan is not built)
		_mesh.visibility_range_end = range_m


func _cfg() -> Dictionary:
	return look.get("mine", {})


static func _flat(v: Vector3) -> float:
	return v.x * v.x + v.z * v.z
