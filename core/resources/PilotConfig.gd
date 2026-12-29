extends Resource
class_name PilotConfig

## Pilot tunables (system-ai/system-pilots.md §4): data/pilot_config.tres.

## Skill level id -> weight, for a faction or group with no mix of its own.
@export var skill_mix: Dictionary = {}
@export var commander_skill: StringName = &""
## Level of the pilots of the player's starting escorts.
@export var fleet_skill: StringName = &""
## Level of the pilot that a prize crew gives a captured ship.
@export var prize_skill: StringName = &""
## Used by a ship with no pilot (the player's own ship under an attack order).
@export var unpiloted: PilotSkill
## A hit counts as "under fire" for this long; each jink lasts between the two times.
@export var under_fire_s: float = 2.0
@export var jink_min_s: float = 0.4
@export var jink_max_s: float = 1.2
## Jammed level that stops orders from a commander (system-jamming.md §7).
@export var jam_block_level: int = 3
## Pilot names of a faction with no name_vocabulary["pilot"].
@export var names: PackedStringArray = PackedStringArray()
