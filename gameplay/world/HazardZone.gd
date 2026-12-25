extends Node3D
class_name HazardZone

## A hazard zone (system-sites_hazard.md): a circle on the play plane that acts on every ship inside,
## AI ships included. `kind` "radiation": every `interval_sec` each ship gets `dps x intensity x
## interval_sec` hull damage through the DamageResolver (bus `hazard_damage`, shields bypassed);
## intensity falls from 1 at the centre to 0 at the edge along `falloff`. `kind` "drag": gas cloud,
## writes `Ship.ambient_drag` = `drag_max x density(ship)` (1/s) each tick, which the ship applies as a
## force. Server only. Built by LocationSpawner.run from a `hazard_zone` entry; the zone does not move.
## `kind` "time" (collapsed ancient gate): the same drag, and `shot_slow` slows shots (the projectile pools read the
## announcement); no fog, no wind.
## It announces itself on the instance bus (`hazard_zone_changed`) for the client look and sound.

var kind: String = "radiation"
var radius_m: float = 1000.0
var dps: float = 0.0
var interval_sec: float = 1.0
var drag_max: float = 0.0
var site_key: String = ""
## Centre on the play plane (a plain value, not the node transform).
var center: Vector3 = Vector3.ZERO
## The spawn entry (site params.zone + site_key + centre): the mirrored dictionary is built from it.
var entry: Dictionary = {}
var field: ZoneField

var _t: float = 0.0
var _bus: LocationEventBus


func _ready() -> void:
	_bus = LocationEventBus.of(self)
	var e := entry.duplicate()
	e["center"] = center
	e["kind"] = kind
	e["radius_m"] = radius_m
	field = ZoneField.from_dict(e)
	if _bus != null:
		_bus.hazard_zone_changed.emit(announcement(), true)


func _exit_tree() -> void:
	if _bus != null and is_instance_valid(_bus):
		_bus.hazard_zone_changed.emit(announcement(), false)


## The mirrored dictionary: the client rebuilds the same field from it.
func announcement() -> Dictionary:
	var d := field.to_dict()
	d["key"] = site_key
	d["kind"] = kind
	d["noise"] = entry.get("noise", {})
	d["look"] = entry.get("look", {})
	d["shot_slow"] = float(entry.get("shot_slow", 0.0))
	return d


func _physics_process(delta: float) -> void:
	_t += delta
	var pulse := kind == "radiation" and _t >= interval_sec
	if pulse:
		_t = 0.0
	for s: Node3D in EntityRegistry.of(self).query(&"ship"):
		if not is_instance_valid(s) or s.is_queued_for_deletion():
			continue
		if kind == "drag" or kind == "time":
			var dens := field.density(s.global_position)
			if dens > 0.0:
				s.set(&"ambient_drag", maxf(float(s.get(&"ambient_drag")), drag_max * dens))
		elif pulse and _bus != null:
			var k := field.intensity(s.global_position)
			if k > 0.0:
				_bus.hazard_damage.emit(s, dps * k * interval_sec, true, &"radiation")
