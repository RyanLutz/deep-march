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

@export_group("Population density")
## Population density map (§7, S8): cellular noise frequency per galaxy unit.
@export var density_noise_frequency: float = 0.00005
## Width of the dense band along the cell edges, in noise distance units.
@export var density_band_width: float = 0.3
## population_density inside a cell (min) and on a cell edge (max).
@export_range(0.0, 1.0) var density_min: float = 0.1
@export_range(0.0, 1.0) var density_max: float = 1.0

@export_group("Start search")
## Reachable systems the start system must have (§8, user: 3 to 6).
@export var start_reach_min: int = 3
@export var start_reach_max: int = 6
## Start systems of a server (start_systems.md): how many, the least distance between two
## (galaxy units) and the player count at which a start is crowded.
@export var start_count: int = 4
@export var start_min_spacing: float = 30000.0
@export var start_crowded_limit: int = 4
## Weight of the seeded tie-break in the start score.
@export var start_score_jitter: float = 0.05
## Site the search start system gets when generation gave it no hub (§8, rule 9).
@export var start_hub_site: StringName = &"hub_station"

@export_group("Richness")
## belt_density that gives richness 1 (system-sites_natural.md §4). Generated belts: 1.5 to 4.
@export var richness_belt_density_ref: float = 4.0

@export_group("Placement")
## Generated sites sit at a random point within radius x this fraction of the location (§5 step 4).
@export_range(0.0, 1.0) var site_area_fraction: float = 0.5

@export_group("Arrival")
## Location owners (faction ids) that make a location hostile: never picked as the arrival (rule 10).
@export var hostile_owners: Array[StringName] = []

@export_group("Discovery")
## Placeholder discovery by approach (§6, S4): a site within this distance (m) of a player's controlled ship is discovered.
@export var discover_radius_m: float = 5000.0
## Seconds between the server discovery checks.
@export var discover_check_interval_sec: float = 1.0
## Owners whose sites every player sees (neutral counts as friendly, friendly.md). Placeholder until faction relations exist.
@export var visible_owners: Array[StringName] = []
## Build 10 (system-discovery.md), placeholders: contact tier range on the local map (m, from the controlled ship).
@export var contact_range_m: float = 25000.0
## Short scan range (m) and duration (s). One scan at a time per player.
@export var scan_range_m: float = 40000.0
@export var scan_time_sec: float = 4.0
## Long scan range in system map units: locations of the system within it become pips.
@export var long_scan_range: float = 40000.0

@export_group("Gates")
## Gate settings (S9, system-sites_gate.md): data/gates_config.tres.
@export var gates: GatesConfig

@export_group("Cruise")
## Cruise speed limit as a factor of normal (§9).
@export var cruise_speed_scale: float = 12.0
@export var cruise_thrust_scale: float = 12.0
## Cruise turn rate: max_torque is multiplied by this while cruising (system-cruise.md, turn rate).
@export var cruise_torque_scale: float = 0.25
## Manual cruise countdown (s) before cruise starts (system-cruise.md).
@export var cruise_spool_s: float = 3.0
## A Tactical move order whose path is at least this long (m) turns cruise on (system-cruise.md, auto cruise).
@export var cruise_auto_distance_m: float = 10000.0
## Distance (m) before a site where cruise ends and the ship brakes.
@export var cruise_brake_margin_m: float = 2000.0
## Placeholder (system-cruise.md interrupt hook): damage to a cruising ship ends cruise. The rule is open (§12 point 2).
@export var cruise_interrupt_on_damage: bool = false

@export_group("Flotsam")
## Flotsam sits at a random point within radius x this fraction of the location (system-sites_flotsam.md §4).
@export_range(0.0, 1.0) var flotsam_area_fraction: float = 0.8
## Random points tried per flotsam object to keep clear of sites and asteroid areas.
@export var flotsam_place_tries: int = 8
## Every generated location has at least this many field sites (system-sites.md §5 "Never empty").
@export var min_field_sites: int = 1
@export var field_sites: Array[StringName] = [&"asteroid_field", &"debris_field"]
@export var filler_site: StringName = &"debris_field"
## Distance range (m) of a companion field from its wreck.
@export var companion_range_m: Vector2 = Vector2(600.0, 1400.0)
