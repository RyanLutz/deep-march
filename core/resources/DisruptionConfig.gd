extends Resource
class_name DisruptionConfig

## Ship system disruption tunables (system-tethers_and_disruption.md §3). Data: data/disruption_config.tres.

## Disruption from this value: the system cuts out in random pulses.
@export_range(0.0, 1.0) var sporadic_from: float = 0.25
## A disabled system (it reached 1) comes back when disruption falls below this value.
@export_range(0.0, 1.0) var restart_below: float = 0.5
@export var pulse_min_sec: float = 0.1
@export var pulse_max_sec: float = 0.6
## Share of the detection range a ship keeps while `sensors` is off.
@export_range(0.0, 1.0) var sensor_range_fraction: float = 0.25
## Size class (StationConfig.ship_size_order) -> disruption that goes away per second.
@export var recover_per_sec: Dictionary = {}
## Size class -> factor on the disruption of one hit.
@export var hit_scale: Dictionary = {}
