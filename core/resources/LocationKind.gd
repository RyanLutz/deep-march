extends Resource
class_name LocationKind

## A location kind (system-locations.md §4.6): content/location_kinds/<id>/kind.tres.
## The folder name is the kind id (LocationDefinition.kind). A new kind that uses an
## existing placement needs only a new folder.

## Kind label shown to the player (system map, arrival banner).
@export var display_name: String = ""

@export_group("Generation")
## Kinds generate in ascending order (ties: kind id). Shared RNG draws follow this order, so a
## new kind with a higher order than every existing kind never changes their locations (§5.1).
@export var order: int = 0
## Placement strategy (§5.1): none = never generated (authored only).
@export_enum("none", "near_star", "at_planet", "at_moon", "along_belt", "random") var placement: String = "none"
## Local id of each location. {n} = planet number for at_planet, else the running count of this kind.
@export var id_format: String = ""
## Name on the system map. Same {n}; {planet_type} (capitalized) for at_planet and at_moon.
@export var name_format: String = ""
## Locations per belt (along_belt) or per system (near_star, random). One per planet / moon otherwise.
@export var count_min: int = 1
@export var count_max: int = 1
## Each location is kept with this probability (rolled on the kind's own RNG, only when < 1).
@export_range(0.0, 1.0) var chance: float = 1.0
## near_star / random: distance from the star. at_planet: distance from the planet.
## at_moon: distance beyond the moon, away from its planet.
@export var distance: float = 0.0
## random: locations sit between distance and distance_max from the star.
@export var distance_max: float = 0.0
## Gate kinds (system-sites_gate.md §3, S9): generated only in the systems the galaxy gate pass
## picks for this role (GateNetwork). none = every system, as before.
@export_enum("none", "jump_gate", "ancient_gate") var galaxy_pass: String = "none"
## Radius (m) of the entry-point ring of generated locations of this kind.
## 0 = use the location radius x LocationsConfig.entry_ring_fraction.
@export var entry_ring_m: float = 0.0

@export_group("Spawns")
## Spawn-table entries added to every generated location of this kind (§4.4).
@export var spawn_tables: Array[Dictionary] = []

@export_group("Sites")
## What sites a location of this kind may get (system-sites.md §4.2).
@export var site_table: Array[SiteWeight] = []
## Step 8: site categories this kind may spawn; empty = any. The ancient gate allows gate, natural, prop only.
@export var allowed_site_categories: Array[String] = []
## What flotsam a location of this kind may hold (system-sites_flotsam.md §3). Not sites.
@export var flotsam_table: Array[FlotsamWeight] = []
## Local population factor when the location has no planet type (system-sites.md §5).
@export var population_factor: float = 1.0
## Richness factor of this kind (system-sites_natural.md §4, placeholder): scales the system's belt density.
@export var richness_factor: float = 1.0
## Fixed owner faction of every generated location of this kind, in any system (system-sites.md
## §4.2, S6). Empty = the system owner rule.
@export var owner: StringName = &""
## When not empty, each location picks its owner from this pool (seeded by its id), in place of
## `owner`. Such a kind is a hideout: never the arrival or a start (system-pirates.md).
@export var owner_pool: Array[StringName] = []
## Exploration kind (system-exploration.md): never the arrival and never the search-start hub.
@export var exploration: bool = false

@export_group("Background")
## Background layers for locations of this kind (§4.6). Schema only until Q2 renders them.
@export var background_layers: Array[LocationBackgroundLayer] = []

@export_group("Lighting")
## Replace the global minimum star-light elevation for this kind (Q2), e.g. a corona-skim silhouette.
@export var override_light_elevation: bool = false
@export_range(0.0, 90.0) var light_min_elevation_deg: float = 35.0
## Large natural place: the system map always shows it (system-discovery.md).
@export var always_known: bool = false
