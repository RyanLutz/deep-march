extends Resource
class_name ModuleDefinition

## Typed resource for module data. Replaces raw JSON module definitions.

@export var display_name: String = ""
## One category; a module slot lists the categories it takes (system-loadout.md §6).
@export var category: String = ""
@export var size: String = ""
@export var stats: Dictionary = {}
## Fit power it uses.
@export var power_draw: float = 0.0
@export var mass: float = 0.0
## Hold space when the item is in a ship hold.
@export var volume: float = 2.0
@export var price: int = 0
## Active ability, empty = passive (not built yet).
@export var ability: Dictionary = {}
@export var assets: Dictionary = {}

# ─── Internal (set by ContentRegistry at load time) ───────────────────────────
var _id: String = ""
var _base_path: String = ""

func get_id() -> String:
	return _id

func get_base_path() -> String:
	return _base_path
