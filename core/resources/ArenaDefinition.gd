class_name ArenaDefinition
extends Resource

## One arena (system-arena.md §4): content/arenas/<id>/arena.tres.

@export var display_name: String = ""
## Radius, backdrop, sites. Registered by the arena scene only, so the main game does not list it.
@export var location: LocationDefinition
@export var team_a_spawns := PackedVector3Array()
@export var team_b_spawns := PackedVector3Array()
@export var free_spawns := PackedVector3Array()
## Objective points {id, position, radius}.
@export var points: Array[Dictionary] = []


func point(id: StringName) -> Dictionary:
	for p in points:
		if StringName(p["id"]) == id:
			return p
	return {}
