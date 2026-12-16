extends Resource
class_name SitesConfig

## Sites settings (system-sites.md §4.3): data/sites_config.tres.

@export_group("Population")
## Chance that a system is populated (§7).
@export_range(0.0, 1.0) var populated_chance_min: float = 0.02
@export_range(0.0, 1.0) var populated_chance_max: float = 0.05
## Star type to scale on the chance.
@export var star_population_curve: Dictionary = {}
## Planet type to population factor.
@export var planet_type_population: Dictionary = {}

@export_group("Placement")
## Generated sites sit at a random point within radius x this fraction of the location (§5 step 4).
@export_range(0.0, 1.0) var site_area_fraction: float = 0.5

@export_group("Arrival")
## Location owners (faction ids) that make a location hostile: never picked as the arrival (rule 10).
@export var hostile_owners: Array[StringName] = []

@export_group("Cruise")
## Cruise speed limit as a factor of normal (§9).
@export var cruise_speed_scale: float = 4.0
@export var cruise_thrust_scale: float = 3.0
## Distance (m) before a site where cruise ends and the ship brakes.
@export var cruise_brake_margin_m: float = 2000.0
