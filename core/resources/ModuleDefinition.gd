extends Resource
class_name ModuleDefinition

## Typed resource for module data. Replaces raw JSON module definitions.

@export var display_name: String = ""
@export_multiline var description: String = ""
## Empty: any shop can sell it.
@export var faction: String = ""
@export var tier: int = 1
## The module type. A ship module slot lists the types it takes (system-loadout.md §6); a weapon module slot has
## one type (system-weapon_data.md §2.8).
@export var category: String = ""
## Ship stats it adds (a ship module).
@export var stats: Dictionary = {}
## Weapon value changes (a weapon module, system-weapon_data.md §3): [{value, operation: set|add|percent, amount}].
@export var changes: Array[Dictionary] = []
## Constant energy per second while on.
@export var power_draw: float = 0.0
@export var mass: float = 0.0
## Hold space when the item is in a ship hold.
@export var volume: float = 2.0
@export var price: int = 0
## Active ability, empty = passive (not built yet).
@export var ability: Dictionary = {}
@export var assets: Dictionary = {}
## Content for tests only: placeholder numbers, no shop.
@export var test_data: bool = false

# ─── Internal (set by ContentRegistry at load time) ───────────────────────────
var _id: String = ""
var _base_path: String = ""

func get_id() -> String:
	return _id

func get_base_path() -> String:
	return _base_path
