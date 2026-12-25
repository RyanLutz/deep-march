extends Resource
class_name CoreDefinition

## A ship's generator (system-loadout.md §5). Fits every ship up to the ship's core_size.

@export var display_name: String = ""
@export_enum("small", "medium", "large") var size: String = "small"
## Fit power it gives (the budget for parts, modules and weapons). Not the capacitor.
@export var fit_power: float = 0.0
@export var mass: float = 0.0
## Hold space when the item is in a ship hold.
@export var volume: float = 2.0
@export var price: int = 0
@export var stats: Dictionary = {}
@export var assets: Dictionary = {}

# ─── Internal (set by ContentRegistry at load time) ───────────────────────────
var _id: String = ""
var _base_path: String = ""
