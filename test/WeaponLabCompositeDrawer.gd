extends "res://test/WeaponLabDrawer.gd"

## Composite picker of the weapon lab (system-weapon_lab.md §11): search, and a filter for the first word of the id.

var _kind: OptionButton
var _title := ""
var _first := ""        # text of the row for no composite, "" for no such row
var _chosen: Callable


func _ready() -> void:
	super()
	picked.connect(func(id: String) -> void:
		if _chosen.is_valid():   # else its panel was built again
			_chosen.call(id))


## Ask for a composite for the place `title`. False: the drawer was open for it, and closes.
func ask(title: String, first: String, chosen: Callable) -> bool:
	if visible and title == _title:
		hide()
		return false
	_title = title
	_first = first
	_chosen = chosen
	_search.placeholder_text = "search composite for " + title if title != "" else _hint()
	return true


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
	var rows := ids.map(func(id: String) -> Array: return [id, id])
	if _first != "" and needle == "":
		rows.push_front(["", _first])
	return rows
