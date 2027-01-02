extends Resource
class_name WeaponDefinition

## Weapon data (system-weapon_data.md): how and when a shot starts. The projectile sets everything after that.
## One folder per weapon: content/weapons/<id>/weapon.tres.

@export_group("Identity")
## The only name in code. Equal to the folder name.
@export var id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
## Empty: any shop can sell it.
@export var faction: String = ""
@export var tier: int = 1
## Size name (data/hardpoint_sizes.tres). The weapon fits only a hardpoint of this size.
@export var size: StringName = &"OMF120"
## A weapon type id (content/weapon_types/). A default loadout takes the weapon of this type in the mount size.
@export var type: StringName = &""
@export_file("*.glb") var model: String = ""
@export_file("*.png") var icon: String = ""

@export_group("Ship Fit")
@export var mass: float = 0.0
@export var price: int = 0
## Hold space when the item is in a ship hold.
@export var volume: float = 2.0

@export_group("Firing")
@export_enum("single", "automatic", "burst", "continuous") var fire_mode: String = "automatic"
## Shots per second; in burst mode bursts per second.
@export var fire_rate: float = 1.0
@export var burst_count: int = 1
## Seconds between the shots of a burst.
@export var burst_interval: float = 0.0
## Seconds before the shot. A release before the end cancels it. Automatic: only before the first shot.
@export var charge_time: float = 0.0
## A release before the end of the charge fires a weaker shot: damage, energy and heat times the charge share.
@export var partial_charge: bool = false
## `partial_charge`: a release below this share of the charge cancels the shot.
@export_range(0.0, 1.0) var min_charge: float = 0.25
## `continuous`: seconds that the beam stays on, also after a release. 0: while the trigger is held.
@export var fire_duration: float = 0.0

@export_group("Accuracy")
## Full angle (degrees) of the first shot.
@export var spread: float = 0.0
@export var spread_max: float = 0.0
@export var spread_per_shot: float = 0.0
## Degrees per second back to `spread`.
@export var spread_recovery: float = 0.0

@export_group("Supply")
## 0: no magazine.
@export var magazine_size: int = 0
@export_enum("reload", "recharge") var refill_type: String = "reload"
## Seconds to fill the whole magazine, to change the projectile, and to ready a launcher after its cable ends.
@export var reload_time: float = 2.0
## Shots per second (`recharge` only).
@export var recharge_rate: float = 0.0

@export_group("Cost")
## Capacitor energy per shot; `continuous`: per second.
@export var shot_power: float = 0.0
## Heat per shot; `continuous`: per second.
@export var shot_heat: float = 0.0

@export_group("Output")
@export var default_projectile: String = ""
## Equal to the `ammo_type` of the projectiles it takes. Empty: always the default projectile.
@export var ammo_type: String = ""

@export_group("Modules")
## The slots of the type: every weapon of a type has the same.
var module_slots: Array[Dictionary]:
	get:
		var out: Array[Dictionary] = []
		var t := ContentRegistry.get_weapon_type(type)
		if t != null:
			out = t.module_slots
		return out

@export_group("")
## Content for tests and the weapon lab only: placeholder numbers, no shop.
@export var test_data: bool = false


## The projectile this weapon fires when `loaded` is chosen ("" or not compatible: the default).
func projectile_for(loaded: String) -> String:
	return loaded if accepts(loaded) else default_projectile


## True when the player can load this projectile (system-weapon_data.md §2.7).
func accepts(projectile_id: String) -> bool:
	if projectile_id == default_projectile:
		return projectile_id != ""
	var p := ContentRegistry.get_projectile(projectile_id)
	# "*": every projectile (the test weapon of the weapon lab).
	return p != null and ammo_type != "" and (ammo_type == "*" or p.ammo_type == ammo_type)


## Ids of every projectile this weapon takes, the default first.
func projectile_choices() -> Array[String]:
	var out: Array[String] = [default_projectile]
	for pid: String in ContentRegistry.projectiles:
		if pid != default_projectile and accepts(pid):
			out.append(pid)
	return out
