class_name GameModeDefinition
extends Resource

## One game mode (system-arena.md §4): content/game_modes/<id>/mode.tres.

@export var display_name: String = ""
## 0 = each pilot alone.
@export_range(0, 2) var teams: int = 2
## Script of gameplay/match/objectives/.
@export var objective: StringName = &"kills"
## {key, label, default, min, max, step}; the MODE RULES column of setup.
@export var options: Array[Dictionary] = []
## Point ids the arena must have.
@export var required_points: Array[StringName] = []
@export var capital_ship: String = ""                   # objective "capital"
@export var capital_ai_profile: String = "arena_capital"
