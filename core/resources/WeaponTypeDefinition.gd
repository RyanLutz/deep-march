extends Resource
class_name WeaponTypeDefinition

## What a weapon is (system-weapon_data.md "Weapon types"). One folder per type: content/weapon_types/<id>/type.tres.

@export var id: String = ""
@export var display_name: String = ""
## Module slots of every weapon of this type: [{id, type}].
@export var module_slots: Array[Dictionary] = []
## The `ammo_type` of its weapons starts with this word ("shell_30mm"). Empty: no ammunition.
@export var ammo_class: String = ""
## Behaviour depends on the weapon: a default loadout pins it over the faction loadout table.
@export var utility: bool = false
## Placeholders for spawn rules: faction ids and place ids. Empty: no limit. Nothing reads them yet.
@export var spawn_factions: Array[String] = []
@export var spawn_places: Array[String] = []
## Hints for the model.
@export_multiline var visual_notes: String = ""
