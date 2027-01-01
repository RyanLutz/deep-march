extends Resource
class_name FactionData

## Typed resource for faction definitions. Replaces raw JSON factions.

@export var id: String = ""
@export var name: String = ""
## Ship colours: {"primary": "#rrggbb", "secondary": "#rrggbb"} (system-ship.md §Faction colour scheme).
@export var color_scheme: Dictionary = {}
@export var primary_surface: ShipSurface
@export var secondary_surface: ShipSurface
## True: these colours also replace the colour scheme of a ship class (arena teams).
@export var overrides_class_colors: bool = false
## R+G vertex code.
@export var glow_color: Color = Color(1.0, 1.0, 1.0)
@export_range(0.0, 16.0) var glow_strength: float = 2.0
## B vertex code. Strength is GameplayBalance.engine_glow_strength (not per faction).
@export var engine_color: Color = Color(0.5, 0.75, 1.0)
@export var culture: String = ""
@export var name_vocabulary: Dictionary = {}
## Its stations trade as a black market and take no contracts (system-pirates.md).
@export var black_market: bool = false
## Station ids of this faction's hideout layouts, one picked per location; empty = generated from
## its kit (system-pirates.md).
@export var hideout_stations: Array[StringName] = []
## Weapons of its AI ships: "default" or a ship role -> {weapon type: weight} (system-weapon_data.md
## "Faction loadout tables"). Empty: the default loadout of the class.
@export var loadout_table: Dictionary = {}


static func has_black_market(faction_id: String) -> bool:
	var f := ContentRegistry.get_faction(faction_id)
	return f != null and f.black_market

@export_group("AI")
## Stance to a faction that `stances` does not name: "hostile", "neutral" or "friendly".
@export_enum("hostile", "neutral", "friendly") var default_stance: String = "neutral"
## Faction id → stance (system-ai_commander.md §5).
@export var stances: Dictionary = {}
## Group type (a traffic type id, or "raid") → doctrine id (content/doctrines).
@export var doctrines: Dictionary = {}
## Skill level id -> weight of this faction's pilots; empty = data/pilot_config.tres (system-pilots.md §4).
@export var skill_mix: Dictionary = {}
## Level of its commanders; empty = data/pilot_config.tres.
@export var commander_skill: StringName = &""


func stance_to(other: String) -> String:
	if other == id:
		return "friendly"
	return String(stances.get(other, default_stance))


## Does faction `a` treat faction `b` as an enemy? An unknown faction `a` is neutral.
static func hostile(a: String, b: String) -> bool:
	var f := ContentRegistry.get_faction(a)
	return f != null and f.stance_to(b) == "hostile"
