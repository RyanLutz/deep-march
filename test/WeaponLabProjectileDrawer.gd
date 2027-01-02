extends "res://test/WeaponLabDrawer.gd"

## Projectile picker of the weapon lab (system-weapon_lab.md §13): every projectile, with movement, ammunition and tier filters.

const FILTERS: Array[String] = ["movement", "ammo_type", "tier"]

var _filters: Dictionary = {}   # property -> its button
## id -> true when the loaded weapon takes it.
var allowed: Callable


func _hint() -> String:
	return "search name or id"


func _build_filters(filters: HBoxContainer) -> void:
	for f in FILTERS:
		var values := {}
		for p: ProjectileDefinition in ContentRegistry.projectiles.values():
			values[p.get(f)] = true
		var ob := _filter(filters, f.trim_suffix("_type"), values.keys())
		_filters[f] = ob
		for i in ob.item_count:
			if ob.get_item_metadata(i) == "":
				ob.set_item_text(i, "ammo: none")


func _rows(needle: String) -> Array:
	var out: Array = []
	for id: String in ContentRegistry.projectiles:
		var p := ContentRegistry.get_projectile(id)
		if allowed.call(id) and FILTERS.all(func(f: String) -> bool: return _filters[f].get_selected_metadata() in [ALL, str(p.get(f))]) \
				and (needle == "" or (id + " " + p.display_name).to_lower().contains(needle)):
			out.append([id, id, "T%d" % p.tier, String(p.movement)])
	out.sort()
	return out
