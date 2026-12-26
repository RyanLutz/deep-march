extends Resource
class_name StationRoleDefinition

## What a generated station is for (system-stations.md §13.7):
## content/station_roles/<id>/role.tres.

@export var id: StringName = &""
@export var display_name: String = ""
## Base chance that a generated station gets this role.
@export var weight: float = 1.0
## Planet type (String) -> factor on `weight`. A missing type = 1.0.
@export var planet_type_weights: Dictionary = {}
## Each: {"module_id": StringName, "weight": float}. One core is picked by weight.
@export var core_choices: Array[Dictionary] = []
## Module ids placed first, one each (the start station, system-mining.md §9).
@export var modules: Array[StringName] = []
## Each: {"function": StringName, "min": int}. At least `min` working modules with that function.
@export var required: Array[Dictionary] = []
## Each: {"function": StringName, "weight": float} or {"module_id": StringName, "weight": float}.
@export var optional: Array[Dictionary] = []
## Target share (0-1) of the core capacity to use.
@export var fill_min: float = 0.3
@export var fill_max: float = 0.8
## Number range of defense modules.
@export var defense_min: int = 0
@export var defense_max: int = 0
## Most stations of this role in one site.
@export var max_per_site: int = 1
## Background-trade targets (system-economy.md §4.2). Each: {"good": StringName, "target": int}.
## The market lists these goods plus every good that a line of the station makes or uses.
@export var economy: Array[Dictionary] = []
