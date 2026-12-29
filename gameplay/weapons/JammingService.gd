extends Node
class_name JammingService

## Jammers of one location instance (system-jamming.md §7). Server only. Changes knowledge and
## permissions (Ship.jammed_level, Ship.jammer_on); never motion. Not saved.

const CFG: JammingConfig = preload("res://data/jamming_config.tres")

var _bus: LocationEventBus
var _t := 0.0
var _jammed: Dictionary = {}   # Ship -> level > 0


func _ready() -> void:
	name = "JammingService"
	_bus = LocationEventBus.of(self)
	_bus.request_jammer_toggle.connect(_on_toggle)


## jammer_switched arguments of every running jammer (for a peer that enters the location).
func announcements() -> Array:
	return _bus.registry.query(&"ship").filter(func(s: Node) -> bool: return s is Ship and (s as Ship).jammer_on) \
		.map(func(s: Ship) -> Array: return [s, true, s.jammer_radius_m])


func _on_toggle(ship_id: int) -> void:
	var s := _bus.registry.get_entity(ship_id) as Ship
	if s != null and s.jammer_level > 0:
		_switch(s, not s.jammer_on)


func _switch(s: Ship, on: bool) -> void:
	s.jammer_on = on
	_bus.jammer_switched.emit(s, on, s.jammer_radius_m)


func _physics_process(delta: float) -> void:
	_t += delta
	if _t < CFG.tick_sec:
		return
	var dt := _t
	_t = 0.0
	PerformanceMonitor.begin("Sensors.jamming")
	var level: Dictionary = {}   # Ship -> highest hostile jammer level
	for s: Node in _bus.registry.query(&"ship"):
		var j := s as Ship
		if j == null or not j.jammer_on:
			continue
		if not j.drain_power(j.jammer_power_per_sec, dt):
			_switch(j, false)
			continue
		if not (j.system_on(&"sensors") and j.system_on(&"power")):
			continue
		for t: Node in _bus.registry.query_radius(&"ship", j.global_position, j.jammer_radius_m):
			if t != j and t is Ship and FactionData.hostile(j.faction, (t as Ship).faction):
				level[t] = maxi(int(level.get(t, 0)), j.jammer_level)
	for t in level.keys():
		_set_level(t, maxi(0, int(level[t]) - ((t as Ship).counter_level if (t as Ship).has_power() else 0)))
	for t in _jammed.keys():
		if not level.has(t):
			_set_level(t, 0)
	PerformanceMonitor.end("Sensors.jamming")


func _set_level(t: Variant, lvl: int) -> void:
	if not is_instance_valid(t):
		_jammed.erase(t)
		return
	if lvl > 0:
		_jammed[t] = lvl
	else:
		_jammed.erase(t)
	var ship := t as Ship
	if ship.jammed_level != lvl:
		ship.jammed_level = lvl
		_bus.ship_jam_level_changed.emit(ship, lvl)
