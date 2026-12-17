extends Node3D
class_name HazardZone

## A hazard zone (system-sites_hazard.md): a circle on the play plane that acts on every ship inside,
## AI ships included. `kind` "radiation": hull damage `dps` per second, applied every `interval_sec`
## through the DamageResolver (bus `hazard_damage`, shields bypassed). `kind` "drag": gas cloud, writes
## `Ship.ambient_drag` (1/s) each tick, which the ship applies as a force. Server only. Built by
## LocationSpawner.run from a `hazard_zone` entry; the zone does not move.

var kind: String = "radiation"
var radius_m: float = 1000.0
var dps: float = 0.0
var interval_sec: float = 1.0
var drag: float = 0.0
var site_key: String = ""
## Centre on the play plane (a plain value, not the node transform).
var center: Vector3 = Vector3.ZERO

var _t: float = 0.0
var _bus: LocationEventBus


func _ready() -> void:
	_bus = LocationEventBus.of(self)


func _physics_process(delta: float) -> void:
	_t += delta
	var pulse := kind == "radiation" and _t >= interval_sec
	if pulse:
		_t = 0.0
	var r2 := radius_m * radius_m
	for s: Node3D in EntityRegistry.of(self).query(&"ship"):
		if not is_instance_valid(s) or s.is_queued_for_deletion():
			continue
		var d := s.global_position - center
		if d.x * d.x + d.z * d.z > r2:
			continue
		if kind == "drag":
			s.set(&"ambient_drag", maxf(float(s.get(&"ambient_drag")), drag))
		elif pulse and _bus != null:
			_bus.hazard_damage.emit(s, dps * interval_sec, true, &"radiation")
