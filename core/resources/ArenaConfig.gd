class_name ArenaConfig
extends Resource

## Match preset and arena tunables (system-arena.md §4, §14): data/arena_config.tres.

@export var arena: String = "open_space"
@export var mode: String = "team_death_match"
@export var duration_s: float = 600.0
## Countdown before a match, for the loadout choice; 0 = none.
@export var prematch_s: float = 30.0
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
@export var human_ship: String = "civic_shuttle"
@export var human_variant: String = ""
@export_range(0, 1) var human_team: int = 0
@export var bot_doctrine: StringName = &"arena_bot"
@export var bot_ai_profile: String = "arena_bot"
@export var bot_name: String = "BOT %s"
@export var team_factions: Array[FactionData] = []
## Template of the one-pilot factions of a mode without teams.
@export var free_faction: FactionData
## false: the arena opens on the setup screen.
@export var autostart: bool = false
@export var auto_spawn: bool = false   # true: a player spawns at once with the last loadout (tests, --autostart)
## Mode option values that differ from the mode default.
@export var mode_options: Dictionary = {}
var last_choices: Dictionary = {}      # peer -> loadout choice, kept over a rematch
@export var preset_file: String = "user://arena_presets.cfg"
@export var loadout_file: String = "user://arena_loadouts.cfg"   # saved loadouts, by pilot name
@export_group("Limits")
@export var duration_step_s: float = 60.0
@export var min_duration_s: float = 60.0
@export var max_duration_s: float = 3600.0
@export var respawn_step_s: float = 1.0
@export var max_respawn_s: float = 60.0
@export_group("Spawns")
@export var spawn_jitter_m: float = 150.0
@export var spawn_clearance_m: float = 120.0
@export var spawn_tries: int = 4


## Command line after "--" (system-arena.md §14.5).
func apply_args(a: PackedStringArray) -> void:
	autostart = autostart or "--autostart" in a
	auto_spawn = auto_spawn or "--autostart" in a
	if "--autostart" in a:
		prematch_s = 0.0
	for i in a.size() - 1:
		var v := a[i + 1]
		match a[i]:
			"--arena": arena = v
			"--mode": mode = v
			"--duration": duration_s = float(v)
			"--prematch": prematch_s = maxf(float(v), 0.0)
			"--respawn": respawn_s = float(v)
			"--per-team": players_per_team = clampi(int(v), 1, max_per_team)
			"--players": players_total = clampi(int(v), 2, max_per_team * 2)
			"--ff": friendly_fire = v != "off"
			"--skill": bot_skill = StringName(v)


## The fields of a match setup and of a preset (system-arena.md §4).
const SETUP: Array[String] = ["arena", "mode", "duration_s", "respawn_s", "players_per_team", "players_total",
	"bot_skill", "friendly_fire", "allowed_sizes", "allowed_factions", "mode_options"]


func to_setup() -> Dictionary:
	var out := {}
	for key in SETUP:
		var v: Variant = get(key)
		out[key] = v.duplicate() if v is Array else v
	return out


## Takes the setup fields of a client or a preset file: unknown keys and wrong types are dropped, numbers clamped.
func apply_setup(s: Dictionary) -> void:
	for key in SETUP:
		if not s.has(key):
			continue
		var v: Variant = s[key]
		var old: Variant = get(key)
		if old is Array and v is Array:
			(old as Array).assign((v as Array).filter(func(x: Variant) -> bool: return x is String or x is StringName)
					.map(func(x: Variant) -> StringName: return StringName(x)))
		elif (old is String or old is StringName) and (v is String or v is StringName):
			set(key, v)
		elif typeof(old) == typeof(v) or (old is float and v is int):
			set(key, v)
	duration_s = clampf(duration_s, min_duration_s, max_duration_s)
	respawn_s = clampf(respawn_s, 0.0, max_respawn_s)
	players_per_team = clampi(players_per_team, 1, max_per_team)
	players_total = clampi(players_total, 2, max_per_team * 2)
