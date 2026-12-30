extends "res://test/WeaponLabDrawer.gd"

## Composite picker of the weapon lab (system-weapon_lab.md §11): search, and a filter for the first word of the id.

var _kind: OptionButton


func _hint() -> String:
	return "search composites"


func _build_filters(filters: HBoxContainer) -> void:
	var kinds := {}
	for id: String in ContentRegistry.effect_composites:
		kinds[id.get_slice("_", 0)] = true
	_kind = _filter(filters, "kind", kinds.keys())


func _rows(needle: String) -> Array:
	var ids: Array = ContentRegistry.effect_composites.keys().filter(func(id: String) -> bool:
		return _kind.get_selected_metadata() in [ALL, id.get_slice("_", 0)] and (needle == "" or id.contains(needle)))
	ids.sort()
	return ids.map(func(id: String) -> Array: return [id, id])
