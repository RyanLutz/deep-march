extends Resource
class_name BoardingConfig

## Crew and boarding tunables (system-crew/system-crew_and_boarding.md §6). Data: data/boarding_config.tres.

## Size class -> sailor quarters (the ship stat crew_capacity adds to it). 0 = no crew, cannot be boarded.
@export var crew_by_size: Dictionary = {}
## Share of the quarters needed to fly and fight (crew_required, rounded up, at least 1).
@export_range(0.0, 1.0) var required_share: float = 0.5
## Crew factor at one head below crew_required; it rises linearly to 1 at crew_required.
@export_range(0.0, 1.0) var crew_effect_min: float = 0.25
## Systems that are off on a ship with 0 crew (derelict).
@export var derelict_systems: Array[StringName] = [&"engines", &"steering", &"weapons"]
## Kind ("sailors" / "marines") -> credits per head hired at a habitat.
@export var hire_price: Dictionary = {}
@export var round_sec: float = 2.0
@export var sailor_strength: float = 1.0
@export var marine_strength: float = 2.0
@export var defender_bonus: float = 1.25
## Casualties per round: this share of the smaller side, at least 1.
@export_range(0.0, 1.0) var round_loss_share: float = 0.2
## The defenders surrender at this share of their start count or below.
@export_range(0.0, 1.0) var surrender_share: float = 0.25
## A target with working engines can be boarded below this relative speed.
@export var max_relative_speed_mps: float = 15.0
## Credits per surrendered head that does not join the winner (take crew).
@export var ransom_per_head: int = 250
## content/interactions/<id>: the winner's choices.
@export var interaction_id: StringName = &"boarding"
