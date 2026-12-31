extends Resource
class_name WreckConfig

## Wrecks (system-sites_derelict.md): war rate, technology ids, traps. data/wreck_config.tres.
## Every value is a placeholder, tuned in play.

@export_group("War rate")
## Wrecks per tick of a system with no lawlessness and no hideout.
@export var war_base: float = 0.0
## Wrecks per tick per point of lawlessness (0-1).
@export var war_lawlessness_gain: float = 2.0
## Wrecks per tick added when a pirate hideout location is in the system.
@export var war_hideout_bonus: float = 1.0
## Seeded per-system noise added to the rate (0 to this value).
@export var war_noise: float = 0.1
## Location kind that counts as a pirate hideout.
@export var hideout_kind: StringName = &"pirate_hideout"
## Chance that a war husk is a pirate ship; else it belongs to the local faction.
@export_range(0.0, 1.0) var war_pirate_share: float = 0.5
## Faction of those pirate husks.
@export var war_pirate_faction: StringName = &""

@export_group("Technology")
## Owner faction of site derelicts (old Sol wrecks).
@export var site_wreck_faction: StringName = &"sol"
## Chance that a wreck holds a technology id, plus `size_bonus` per hull part (a nudge, no gate).
@export_range(0.0, 1.0) var tech_chance: float = 0.15
@export_range(0.0, 1.0) var size_bonus: float = 0.05
## Technology list: owner faction id -> technology ids. The id is only stored; no tech system yet.
@export var technologies: Dictionary = {}

@export_group("Trap")
## Chance that a wreck is trapped (an unstable reactor).
@export_range(0.0, 1.0) var trap_chance: float = 0.1
## Blast of the trap: blast_radius_m, damage, effect (as a mine, without trigger radius).
@export var trap: Dictionary = {}
