@tool
extends Resource
class_name ProjectileResult

## One result of a trigger (system-projectile_data.md §5). `kind` sets which values count (FIELDS).

const FIELDS := {
	"damage": ["amount", "damage_type"],
	"explode": ["amount", "damage_type", "radius"],
	"spawn": ["projectile", "count", "spread"],
	"attach": ["cable"],
	"mine": ["mine_rate", "mine_tier"],
	"effect": ["effect", "effect_scale", "sound"],
	"reflect": [], "pierce": [], "end": [],
}

@export_enum("damage", "explode", "spawn", "attach", "mine", "effect", "reflect", "pierce", "end") var kind: String = "end":
	set(v):
		kind = v
		notify_property_list_changed()
## Damage points. A `continuous` weapon: per second.
@export var amount: float = 0.0
## data/damage_types/<id>. Empty: all multipliers 1.
@export var damage_type: String = ""
## Metres. Every object inside takes the full amount.
@export var radius: float = 0.0
@export var projectile: String = ""
@export var count: int = 1
## Full angle (degrees) over which the spawned projectiles are spaced, around the flight direction.
@export var spread: float = 0.0
## Ore units per hit. A `continuous` weapon: per second.
@export var mine_rate: float = 0.0
## Ore only from a rock whose hardness is not higher.
@export var mine_tier: int = 1
## Composite id. Empty: the default effect of the surface that was hit.
@export var effect: String = ""
@export var effect_scale: float = 1.0
@export var sound: AudioStream = null
## Set: a cable to the launcher (TetherService). Empty: the projectile stays on the object.
@export var cable: CableData = null


func _validate_property(p: Dictionary) -> void:
	for fields: Array in FIELDS.values():
		if p.name in fields and not p.name in FIELDS.get(kind, []):
			p.usage = PROPERTY_USAGE_STORAGE
