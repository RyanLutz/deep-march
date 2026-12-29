extends Resource
class_name WeaponLabTarget

## One target setting of the weapon lab (system-weapon_lab.md §3).

@export var name: String = ""
@export_enum("shield", "hull", "rock") var surface: String = "hull"
## Radius (m).
@export_range(2.0, 100.0, 1.0) var size_m: float = 15.0
@export_enum("still", "line", "circle") var movement: String = "still"
## `line` and `circle` only.
@export_range(0.0, 500.0, 5.0) var speed_mps: float = 100.0
@export_range(50.0, 2000.0, 10.0) var distance_m: float = 200.0
@export_range(1, 20) var count: int = 1
## Damage that destroys one target, for the time to destroy.
@export_range(10.0, 20000.0, 10.0) var target_hp: float = 500.0
