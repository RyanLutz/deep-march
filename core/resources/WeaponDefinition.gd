extends Resource
class_name WeaponDefinition

## Typed resource for weapon data. Replaces raw JSON weapon definitions.

# ─── Identity ─────────────────────────────────────────────────────────────────
@export var weapon_id: String = ""
@export var display_name: String = ""
@export var archetype: String = ""   # ballistic, energy_beam, energy_pulse, missile_dumb, missile_guided
## Damage type id (data/damage_types/); empty = from the archetype.
@export var damage_type: String = ""
@export var description: String = ""

# ─── Stats ────────────────────────────────────────────────────────────────────
## Loadout item fields (system-loadout.md §5).
@export_enum("small", "medium", "large") var size: String = "small"
@export var power_draw: float = 0.0
@export var mass: float = 0.0
## Hold space when the item is in a ship hold.
@export var volume: float = 2.0
@export var price: int = 0
@export var stats: Dictionary = {}

# ─── Assets & Effects ─────────────────────────────────────────────────────────
@export var assets: Dictionary = {}
@export var effects: Dictionary = {}

# ─── Internal (set by ContentRegistry at load time) ───────────────────────────
var _id: String = ""
var _base_path: String = ""

func get_id() -> String:
	return _id

func get_base_path() -> String:
	return _base_path
