extends Resource
class_name SolarSystemArchetype

## Typed resource for solar system archetype configuration.

@export var archetypes: Dictionary = {}
@export var generation: Dictionary = {}
@export var visual: Dictionary = {}
@export var belt: Dictionary = {}
## Planet type -> location kind id (system-sites.md rule 12, system-exploration.md). A type
## not listed gets every at_planet kind that is not a value here (planet_orbit).
@export var planet_type_kinds: Dictionary = {}
