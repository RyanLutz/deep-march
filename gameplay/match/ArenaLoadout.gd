class_name ArenaLoadout
extends RefCounted

## A free loadout of an arena pilot (system-arena.md §7, system-loadout.md §13).
## choice: {class_id, variant, loadout}. The server and the screen use the same functions.


## True when the player can change items (a kit class with a core); other hulls fly their default loadout.
static func editable(def: ShipDefinition) -> bool:
	return not def.kit.is_empty() and def.default_loadout.has("core")


static func default_choice(def: ShipDefinition, variant: String = "") -> Dictionary:
	if def.get_variant(variant).is_empty():
		variant = def.kit_variant_id(0) if def.variants.is_empty() else String(def.variants.keys()[0])
	var loadout := ShipFactory.resolve_loadout(def, {}, variant)
	var parts := {}
	for slot: Dictionary in def.kit.get("slots", []):
		var position: String = slot["parts"].keys()[0]
		parts[position] = loadout.get("parts", {}).get(position, slot["ids"][0])
	if not parts.is_empty():
		loadout["parts"] = parts
	loadout["fitted"] = true
	return {"class_id": def.ship_class, "variant": variant, "loadout": loadout}


## The choice as far as it fits: {choice, dropped: [item id that does not fit], reason}. `reason` is not
## empty when the hull cannot be flown here.
static func build(config: ArenaConfig, wanted: Dictionary) -> Dictionary:
	var def := ContentRegistry.get_ship(String(wanted.get("class_id", "")))
	if def == null or not def in MatchService.bot_hulls(config):
		return {"choice": {}, "dropped": [], "reason": "this hull is not allowed here"}
	var out := default_choice(def, String(wanted.get("variant", "")))
	var want: Dictionary = wanted.get("loadout", {})
	if not editable(def) or want.is_empty():
		return {"choice": out, "dropped": [], "reason": ""}
	var loadout: Dictionary = out["loadout"]
	loadout.merge({"modules": {}, "weapons": {}, "weapon_modules": {}}, true)
	loadout.erase("off")
	var dropped: Array = []
	for position: String in want.get("parts", {}):
		loadout = _apply(def, loadout, "part:" + position, String(want["parts"][position]), dropped)
	loadout = _apply(def, loadout, "core", String(want.get("core", loadout["core"])), dropped)
	for kind: Array in [["modules", "module:"], ["weapons", "weapon:"], ["weapon_modules", "wmod:"]]:
		for at: String in want.get(kind[0], {}):
			loadout = _apply(def, loadout, kind[1] + at, String(want[kind[0]][at]), dropped)
	var groups: Dictionary = loadout.get("fire_groups", {}).duplicate()
	for hp_id: String in loadout["weapons"]:   # a new mount fires with group 1, a hook with group 2
		if not groups.has(hp_id):
			var shot := ContentRegistry.get_projectile(ContentRegistry.get_weapon(loadout["weapons"][hp_id]).default_projectile)
			groups[hp_id] = [2] if shot != null and shot.cable() != null else [1]
	loadout["fire_groups"] = groups
	out["loadout"] = loadout
	return {"choice": out, "dropped": dropped, "reason": ""}


static func _apply(def: ShipDefinition, loadout: Dictionary, place: String, item: String, dropped: Array) -> Dictionary:
	var result := Fit.check(def, loadout, place, item)
	if result["ok"]:
		return result["loadout"]
	dropped.append(item)
	return loadout
