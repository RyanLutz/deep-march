extends RefCounted
class_name Fit

## Fit rules of a ship loadout (system-loadout.md §6). Server and UI use the same functions.
## loadout: { parts: {position: part id}, core: id, modules: {slot id: module id}, weapons: {hardpoint id: weapon id} }
## place: "core", "part:<position>", "module:<slot id>" or "weapon:<hardpoint id>". Empty item id = remove.
## A position is one kit slot, named by its first category (wing_l covers both wings).

const SIZES: Array[String] = ["small", "medium", "large"]
## Keys of a part_stats entry that are not ship stats.
const PART_KEYS: Array[String] = ["kind", "tier", "power_draw", "price", "module_slots", "hardpoints", "armor", "systems"]


## position -> { category: node name } of the fitted part (a kit class; others have none).
static func parts(def: ShipDefinition, loadout: Dictionary) -> Dictionary:
	var out := {}
	for slot: Dictionary in def.kit.get("slots", []):
		var position: String = slot["parts"].keys()[0]
		var id: String = loadout.get("parts", {}).get(position, slot["ids"][0])
		var nodes := {}
		for category: String in slot["parts"]:
			nodes[category] = String(slot["parts"][category]) % id
		out[position] = nodes
	return out


## Credits to buy one item (module, weapon, core, or part "<class>/<position>/<id>"); 0 = not for sale.
static func price(item_id: String) -> int:
	if item_id.count("/") == 2:
		var bits := item_id.split("/")
		var def := ContentRegistry.get_ship(bits[0])
		if def == null:
			return 0
		for slot: Dictionary in def.kit.get("slots", []):
			if slot["parts"].keys()[0] == bits[1] and slot["ids"].has(bits[2]):
				var total := 0
				for category: String in slot["parts"]:
					total += int(def.part_stats.get(String(slot["parts"][category]) % bits[2], {}).get("price", 0))
				return total
		return 0
	for found: Resource in [ContentRegistry.modules.get(item_id), ContentRegistry.weapons.get(item_id), ContentRegistry.cores.get(item_id)]:
		if found != null:
			return int(found.price)
	return 0


## Display name of an item id, upper case.
static func item_name(item_id: String) -> String:
	if item_id.count("/") == 2:
		var bits := item_id.split("/")
		var def := ContentRegistry.get_ship(bits[0])
		return part_name(def, bits[1], bits[2]) if def != null else item_id.to_upper()
	var item := _item(item_id)
	return String(item.display_name).to_upper() if item != null else item_id.to_upper()


static func item_icon(item_id: String) -> Texture2D:
	var item := _item(item_id)
	var path := ContentRegistry.get_asset_path(item, "icon") if item != null else ""
	return load(path) if path != "" and ResourceLoader.exists(path) else null


static func item_text(item_id: String) -> String:
	var item := _item(item_id)
	return String(item.description) if item != null and "description" in item else ""


## Hold space of one item (system-loadout.md §5).
static func volume(item_id: String) -> float:
	if item_id.count("/") == 2:
		return ContentRegistry.get_economy_config().part_volume
	var item := _item(item_id)
	return float(item.volume) if item != null else 0.0


static func mass(item_id: String) -> float:
	if item_id.count("/") == 2:
		var bits := item_id.split("/")
		var def := ContentRegistry.get_ship(bits[0])
		var total := 0.0
		for slot: Dictionary in (def.kit.get("slots", []) if def != null else []):
			if slot["parts"].keys()[0] == bits[1]:
				for category: String in slot["parts"]:
					total += float(def.part_stats.get(String(slot["parts"][category]) % bits[2], {}).get("mass", 0.0))
		return total
	var item := _item(item_id)
	return float(item.mass) if item != null else 0.0


static func _item(item_id: String) -> Resource:
	for found: Resource in [ContentRegistry.modules.get(item_id), ContentRegistry.weapons.get(item_id), ContentRegistry.cores.get(item_id)]:
		if found != null:
			return found
	return null


## "HULL LIMOUSINE B02": position, kind of the part (when it has one), part id.
static func part_name(def: ShipDefinition, position: String, part_id: String) -> String:
	var nodes: Dictionary = parts(def, {"parts": {position: part_id}}).get(position, {})
	var kind := String(def.part_stats.get(nodes.values()[0], {}).get("kind", "")) if not nodes.is_empty() else ""
	var out := [position.replace("_l", ""), kind, part_id] if kind != "" else [position.replace("_l", ""), part_id]
	return " ".join(out).to_upper()


static func _entries(def: ShipDefinition, loadout: Dictionary) -> Array:
	var out: Array = []
	for nodes: Dictionary in parts(def, loadout).values():
		for node_name: String in nodes.values():
			out.append(def.part_stats.get(node_name, {}))
	return out


## slot id -> {id, categories, size} of the fitted parts.
static func module_slots(def: ShipDefinition, loadout: Dictionary) -> Dictionary:
	var out := {}
	for entry: Dictionary in _entries(def, loadout):
		for slot: Dictionary in entry.get("module_slots", []):
			out[slot["id"]] = slot
	return out


## hardpoint id -> size of the fitted parts.
static func hardpoints(def: ShipDefinition, loadout: Dictionary) -> Dictionary:
	var out := {}
	for entry: Dictionary in _entries(def, loadout):
		out.merge(entry.get("hardpoints", {}))
	return out


static func power_used(def: ShipDefinition, loadout: Dictionary) -> float:
	var used := 0.0
	for entry: Dictionary in _entries(def, loadout):
		used += float(entry.get("power_draw", 0.0))
	for id: String in loadout.get("modules", {}).values():
		var module := ContentRegistry.get_module(id)
		used += module.power_draw if module else 0.0
	for id: String in loadout.get("weapons", {}).values():
		var weapon := ContentRegistry.get_weapon(id)
		used += weapon.power_draw if weapon else 0.0
	return used


## {ok, reason, loadout, removed}: `loadout` is the result when ok, `removed` = {place: item id} that goes to storage.
static func check(def: ShipDefinition, loadout: Dictionary, place: String, item_id: String) -> Dictionary:
	var kind := place.get_slice(":", 0)
	var at := place.get_slice(":", 1)
	var next := loadout.duplicate(true)
	var removed := {}

	if kind == "module" and next.has("off"):   # a new module starts switched on
		next["off"].erase(at)

	match kind:
		"core":
			var core := ContentRegistry.get_core(item_id)
			if core == null:
				return _no("unknown_item")   # a ship always has a core
			if SIZES.find(core.size) > SIZES.find(def.core_size):
				return _no("too_large")
			_put(next, "core", item_id, removed, place)
		"part":
			var found := false
			for slot: Dictionary in def.kit.get("slots", []):
				if slot["parts"].keys()[0] == at:
					found = true
					if not slot["ids"].has(item_id):
						return _no("wrong_part")
			if not found:
				return _no("unknown_place")
			if not next.has("parts"):
				next["parts"] = {}
			next["parts"][at] = item_id
			# Items in slots and mounts that the new part does not have go to storage.
			var slots := module_slots(def, next)
			for slot_id: String in next.get("modules", {}).keys():
				var module := ContentRegistry.get_module(next["modules"][slot_id])
				if not slots.has(slot_id) or module == null or not _takes(slots[slot_id], module):
					removed["module:" + slot_id] = next["modules"][slot_id]
					next["modules"].erase(slot_id)
			var mounts := hardpoints(def, next)
			for hp_id: String in next.get("weapons", {}).keys():
				var weapon := ContentRegistry.get_weapon(next["weapons"][hp_id])
				if not mounts.has(hp_id) or weapon == null or SIZES.find(weapon.size) > SIZES.find(mounts[hp_id]):
					removed["weapon:" + hp_id] = next["weapons"][hp_id]
					next["weapons"].erase(hp_id)
		"module":
			var slots := module_slots(def, next)
			if not slots.has(at):
				return _no("unknown_place")
			if not next.has("modules"):
				next["modules"] = {}
			if item_id.is_empty():
				_take(next["modules"], at, removed, place)
			else:
				var module := ContentRegistry.get_module(item_id)
				if module == null:
					return _no("unknown_item")
				if not slots[at]["categories"].has(module.category):
					return _no("wrong_category")
				if SIZES.find(module.size) > SIZES.find(slots[at]["size"]):
					return _no("too_large")
				_put(next["modules"], at, item_id, removed, place)
		"weapon":
			var mounts := hardpoints(def, next)
			if not mounts.has(at):
				return _no("unknown_place")
			if not next.has("weapons"):
				next["weapons"] = {}
			if item_id.is_empty():
				_take(next["weapons"], at, removed, place)
			else:
				var weapon := ContentRegistry.get_weapon(item_id)
				if weapon == null:
					return _no("unknown_item")
				if SIZES.find(weapon.size) > SIZES.find(mounts[at]):
					return _no("too_large")
				_put(next["weapons"], at, item_id, removed, place)
		_:
			return _no("unknown_place")

	var fitted_core := ContentRegistry.get_core(next.get("core", ""))
	if fitted_core == null:
		return _no("no_core")
	# Removing an item is always allowed, also on a ship that is over budget.
	if not item_id.is_empty() and power_used(def, next) > fitted_core.fit_power:
		return _no("not_enough_power")
	return {"ok": true, "reason": "", "loadout": next, "removed": removed}


static func _takes(slot: Dictionary, module: ModuleDefinition) -> bool:
	return slot["categories"].has(module.category) and SIZES.find(module.size) <= SIZES.find(slot["size"])


static func _put(into: Dictionary, key: String, item_id: String, removed: Dictionary, place: String) -> void:
	_take(into, key, removed, place)
	into[key] = item_id


static func _take(from: Dictionary, key: String, removed: Dictionary, place: String) -> void:
	if from.has(key):
		removed[place] = from[key]
		from.erase(key)


static func _no(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "loadout": {}, "removed": {}}
