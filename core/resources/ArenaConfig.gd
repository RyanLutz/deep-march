class_name ArenaConfig
extends Resource

## Match preset and arena tunables (system-arena.md §4, §14): data/arena_config.tres.

@export var arena: String = "open_space"
@export var mode: String = "team_death_match"
@export var duration_s: float = 600.0
@export var respawn_s: float = 5.0
@export var players_per_team: int = 8
## Pilots in a mode without teams.
@export var players_total: int = 8
@export var max_per_team: int = 16
@export var bot_skill: StringName = &"trained"
@export var friendly_fire: bool = true
## Bot hulls. allowed_factions empty = all.
@export var allowed_sizes: Array[StringName] = [&"S2"]
@export var allowed_factions: Array[StringName] = []
@export var human_ship: String = "axum-fighter-1"
@export var human_variant: String = "axum_fighter_patrol"
@export_range(0, 1) var human_team: int = 0
@export var bot_doctrine: StringName = &"arena_bot"
@export var bot_ai_profile: String = "arena_bot"
@export var bot_name: String = "BOT %s"
@export var team_factions: Array[FactionData] = []
## Template of the one-pilot factions of a mode without teams.
@export var free_faction: FactionData
@export_group("Spawns")
@export var spawn_jitter_m: float = 150.0
@export var spawn_clearance_m: float = 120.0
@export var spawn_tries: int = 4


## Command line after "--" (system-arena.md §14.5).
func apply_args(a: PackedStringArray) -> void:
	for i in a.size() - 1:
		var v := a[i + 1]
		match a[i]:
			"--arena": arena = v
			"--mode": mode = v
			"--duration": duration_s = float(v)
			"--respawn": respawn_s = float(v)
			"--per-team": players_per_team = clampi(int(v), 1, max_per_team)
			"--players": players_total = clampi(int(v), 2, max_per_team * 2)
			"--ff": friendly_fire = v != "off"
			"--skill": bot_skill = StringName(v)
