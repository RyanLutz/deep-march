extends Resource
class_name SiteDefinition

## A site (system-sites.md §4.1): content/sites/<id>/site.tres. The folder name is the site id.

## Name once discovered.
@export var display_name: String = ""
@export var id: StringName = &""
@export_enum("station", "natural", "derelict", "prop", "traffic", "hazard", "gate") var category: String = "natural"
## A large station is a hub (rule 3). Other categories: none.
@export_enum("none", "small", "large") var size_class: String = "none"
## Visual and physics scene. Empty = none.
@export var scene: PackedScene
## Category data (station id, path waypoints, harvest amount).
@export var params: Dictionary = {}
## Experience for finding it. 0 = none.
@export var discover_xp: int = 0
## True: the count follows the local population. False: natural sites ignore it.
@export var population_driven: bool = false
## Large natural object: the local map always shows it (system-discovery.md). Discovery and XP do not change.
@export var always_visible: bool = false
## True: needs an owner faction (stations, checkpoints).
@export var owner_required: bool = false
