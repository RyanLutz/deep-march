extends Resource
class_name DirectorConfig

## Raid director tunables (system-ai_commander.md §7): data/director_config.tres.

@export var think_s: float = 60.0
## Raid groups per target system at one time.
@export var raid_cap_per_system: int = 1
@export var raid_travel_s: float = 90.0
## A system is unsecured when it has no owner or its lawlessness is at least this.
@export var unsecured_lawlessness: float = 0.5
## Nearest systems in jump range that are checked as a raid source.
@export var source_candidates: int = 8
## Ships of an arriving raid appear this far apart.
@export var arrival_spacing_m: float = 120.0
