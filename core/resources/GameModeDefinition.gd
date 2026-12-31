class_name GameModeDefinition
extends Resource

## One game mode (system-arena.md §4): content/game_modes/<id>/mode.tres.

@export var display_name: String = ""
## 0 = each pilot alone.
@export_range(0, 2) var teams: int = 2
## Only "kills" is built; a second kind adds objective scripts.
@export var objective: StringName = &"kills"
