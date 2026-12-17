extends Resource
class_name FlotsamDefinition

## A flotsam type (system-sites_flotsam.md §3): content/flotsam/<id>/flotsam.tres. The folder name
## is the id. Flotsam is not a site: placed at random on each instance creation, never discovered.

@export var id: StringName = &""
@export var display_name: String = ""
## The body, as for site bodies (SiteBody look: shape, size, hp, tint). `count` and `radius` are not used.
@export var entity: Dictionary = {}
## What taking it gives (data): goods {goods: [ids], units_min, units_max} or credits {credits_min, credits_max}.
## Rolled on the flotsam stream at spawn.
@export var reward: Dictionary = {}
## True: shown only after a scan finds it (scan not built).
@export var hidden_until_scanned: bool = false
## True: a war husk (system-sites_derelict.md). Count per tick = the system's war rate (WreckRoll), not the
## weight's repop_per_tick. Each gets a seeded owner, parts, technology id and trap.
@export var war_driven: bool = false
