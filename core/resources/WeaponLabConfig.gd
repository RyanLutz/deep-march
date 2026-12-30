extends Resource
class_name WeaponLabConfig

## Settings of test/WeaponLab.tscn (system-weapon_lab.md): data/weapon_lab.tres.

@export_group("Target")
@export var target: WeaponLabTarget
## Radius of the `circle` movement (m).
@export_range(10.0, 500.0, 5.0) var circle_radius_m: float = 100.0
## Length of the `line` movement (m).
@export_range(20.0, 1000.0, 10.0) var line_length_m: float = 300.0
## Gap between the targets of a group, in target radii.
@export_range(2.0, 10.0, 0.5) var group_spacing: float = 3.0

@export_group("Supply")
@export_enum("small", "medium", "large") var preset: String = "small"
@export var supplies: Array[WeaponLabSupply] = []

@export_group("Kill target")
## Time until the killed target is back (s).
@export_range(0.5, 10.0, 0.5) var kill_hide_s: float = 4.0

@export_group("Automatic run")
@export_range(1.0, 120.0, 1.0) var auto_fire_s: float = 15.0
## Time after the trigger is released, so that shots in flight arrive.
@export_range(0.0, 30.0, 1.0) var auto_drain_s: float = 8.0
@export var auto_seed: int = 1
@export_enum("small", "medium", "large") var auto_preset: String = "small"
@export var auto_targets: Array[WeaponLabTarget] = []


func supply(id: String) -> WeaponLabSupply:
	for s in supplies:
		if s.name == id:
			return s
	return WeaponLabSupply.new()
