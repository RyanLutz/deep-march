extends Resource
class_name CableData

## Cable of an `attach` result (system-projectile_data.md §5, system-tethers_and_disruption.md §6).

@export var max_length: float = 250.0
@export var line_hp: float = 60.0
@export var break_force: float = 100000.0
@export var stiffness: float = 4000.0
@export var damping: float = 2500.0
@export var reel_speed: float = 15.0
@export var reel_force: float = 60000.0
## After the hit the reel still pays out for this long.
@export var brake_sec: float = 0.15
## Speed of a hook that reels back after a miss or a bounce.
@export var retract_speed: float = 100.0
@export var power_draw_per_sec: float = 4.0
## Disruption of all systems of the ship on the hook.
@export var disruption_per_sec: float = 0.0
