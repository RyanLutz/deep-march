extends Resource
class_name WeaponLabSupply

## Energy supply and heat limit of the weapon lab (system-weapon_lab.md §4).

@export var name: String = ""
@export_range(0.0, 2000.0, 10.0) var power_capacity: float = 160.0
@export_range(0.0, 500.0, 1.0) var power_regen: float = 40.0
@export_range(1.0, 1000.0, 5.0) var heat_capacity: float = 100.0
@export_range(0.0, 200.0, 1.0) var cooling: float = 15.0
@export_range(0.0, 20.0, 0.1) var overheat_cooldown_s: float = 2.0
