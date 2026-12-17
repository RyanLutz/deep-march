extends Resource
class_name FlotsamWeight

## One entry of LocationKind.flotsam_table (system-sites_flotsam.md §3).

@export var flotsam_id: StringName = &""
## The most that a location holds (before modifiers).
@export var cap: int = 1
## Count gained per world tick while nobody is in the location.
@export var repop_per_tick: float = 0.0
## Share of the cap on a first visit.
@export_range(0.0, 1.0) var start_fraction: float = 0.5
## Same stats as sites. Matching modifiers multiply the cap; the product is floored.
@export var modifiers: Array[SiteModifier] = []
