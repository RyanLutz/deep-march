extends RefCounted
class_name Fit

## Fit rules of a ship loadout (system-loadout.md §6). Server and UI use the same functions.
## loadout: { parts: {position: part id}, core: id, modules: {slot id: module id}, weapons: {hardpoint id: weapon id},
##   weapon_modules: {"<hardpoint id>/<slot id>": module id}, off: [slot id or "<hardpoint id>/<slot id>"] }
## place: "core", "part:<position>", "module:<slot id>", "weapon:<hardpoint id>" or
## "wmod:<hardpoint id>/<slot id>". Empty item id = remove.
## A position is one kit slot, named by its first category (wing_l covers both wings).

const CORE_SIZES: Array[String] = ["small", "medium", "large"]
const HARDPOINT_SIZES: HardpointSizeConfig = preload("res://data/hardpoint_sizes.tres")


## The weapon a default loadout puts on a mount of `mount_size`: `weapon_id` itself, or a weapon of that size
## of its type, one that needs no ammunition first. "" = none.
static func sized_weapon(weapon_id: String, mount_size: StringName) -> String:
	var weapon := ContentRegistry.get_weapon(weapon_id)
	if weapon == null or weapon.size == mount_size:
		return weapon_id
	var found := ""
	for other: WeaponDefinition in ContentRegistry.weapons.values():
		if other.type != weapon.type or other.size != mount_size or other.test_data:
			continue
		var shot := ContentRegistry.get_projectile(other.default_projectile)
		if shot != null and not shot.uses_ammo:
			return other.id
		if found == "":
			found = other.id
	return found


## hardpoint id -> weapon id from a faction loadout table (system-weapon_data.md "Faction loadout tables").
## `sizes`: hardpoint id -> size of every mount. One draw per size. "" = the mount stays empty.
static func draw_weapons(table: Dictionary, roles: Array[StringName], sizes: Dictionary, seed_value: int) -> Dictionary:
	var row: Dictionary = table.get("default", {})
	for role in roles:
		if table.has(String(role)):
			row = table[String(role)]
			break
	var by_size := {}
	var out := {}
	var rng := RandomNumberGenerator.new()
	for hp_id: String in sizes:
		var size: StringName = sizes[hp_id]
		if not by_size.has(size):
			rng.seed = hash([seed_value, size])
			var id := _pick_weapon(row, size, rng)
			by_size[size] = id if id != "" else _pick_weapon(table.get("default", {}), size, rng)
		out[hp_id] = by_size[size]
	return out


## One weighted draw over the types of `row` that have a weapon of `size`. "" = none.
static func _pick_weapon(row: Dictionary, size: StringName, rng: RandomNumberGenerator) -> String:
	var types := row.keys()
	types.sort()
	var found := {}   # type -> weapon ids of the size
	var total := 0.0
	for type: String in types:
		var ids := ContentRegistry.weapons.values().filter(func(w: WeaponDefinition) -> bool:
			return w.type == StringName(type) and w.size == size and not w.test_data) \
			.map(func(w: WeaponDefinition) -> String: return w.id)
		if not ids.is_empty() and float(row[type]) > 0.0:
			ids.sort()
			found[type] = ids
			total += float(row[type])
	var at := rng.randf() * total
	for type: String in found:
		at -= float(row[type])
		if at <= 0.0:
			return found[type][rng.randi_range(0, found[type].size() - 1)]
	return ""


## Keys of a part_stats entry that are not ship stats.
const PART_KEYS: Array[String] = ["kind", "tier", "price", "module_slots", "hardpoints", "armor", "systems"]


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
	var item := _item(item_id)
	return int(item.price) if item != null else 0


## Display name of an item id, upper case.
static func item_name(item_id: String) -> String:
	if item_id.count("/") == 2:
		var bits := item_id.split("/")
		var def := ContentRegistry.get_ship(bits[0])
		return part_name(def, bits[1], bits[2]) if def != null else item_id.to_upper()
	var item := _item(item_id)
	if item == null:
		return item_id.to_upper()
	var text := String(item.display_name).to_upper()
	return "%s %s" % [text, item.size] if item is WeaponDefinition else text


static func item_icon(item_id: String) -> Texture2D:
	var item := _item(item_id)
	var path := ""
	if item != null:
		path = String(item.icon) if "icon" in item else ContentRegistry.get_asset_path(item, "icon")
	return load(path) if path != "" and ResourceLoader.exists(path) else null


static func item_text(item_id: String) -> String:
	var item := _item(item_id)
	return String(item.description) if item != null and "description" in item else ""


## "ENERGY / S" line of resolved ship stats: what the ship makes, what is on draws, the balance.
static func energy_text(stats: Dictionary) -> String:
	var made := float(stats.get("power_regen", 0.0))
	var used := float(stats.get("power_draw", 0.0))
	return UITokens.FLEET_TEXT_ENERGY % [str(made), str(used), ("+" if made >= used else "") + str(made - used)]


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
	for found: Resource in [ContentRegistry.modules.get(item_id), ContentRegistry.weapons.get(item_id),
			ContentRegistry.projectiles.get(item_id), ContentRegistry.cores.get(item_id)]:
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


## slot id -> {id, categories} of the fitted parts.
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


## "<hardpoint id>/<slot id>" -> {id, type} of the fitted weapons.
static func weapon_module_slots(loadout: Dictionary) -> Dictionary:
	var out := {}
	for hp_id: String in loadout.get("weapons", {}):
		var weapon := ContentRegistry.get_weapon(loadout["weapons"][hp_id])
		for slot: Dictionary in (weapon.module_slots if weapon != null else []):
			out["%s/%s" % [hp_id, slot["id"]]] = slot
	return out


## `weapon` with the changes of the modules that are on at `hp_id`: all `set`, then all `add`, then all
## `percent` (system-weapon_data.md §3). The same resource when nothing changes it.
static func modded(weapon: WeaponDefinition, hp_id: String, loadout: Dictionary) -> WeaponDefinition:
	var changes: Array = []
	var fitted: Dictionary = loadout.get("weapon_modules", {})
	for slot: Dictionary in weapon.module_slots:
		var place := "%s/%s" % [hp_id, slot["id"]]
		var module := ContentRegistry.get_module(fitted.get(place, ""))
		if module != null and module.category == slot["type"] and not loadout.get("off", []).has(place):
			changes.append_array(module.changes)
	if changes.is_empty():
		return weapon
	var out: WeaponDefinition = weapon.duplicate()
	for operation: String in ["set", "add", "percent"]:
		for c: Dictionary in changes:
			if c["operation"] != operation:
				continue
			var key: String = c["value"]
			var old: Variant = out.get(key)
			var number := old is int or old is float
			if old == null or (operation != "set" and not number):
				push_warning("Fit: cannot %s weapon value '%s'" % [operation, key])
				continue
			var value: Variant = c["amount"]
			if operation == "add":
				value = old + value
			elif operation == "percent":
				value = old * (1.0 + float(value) / 100.0)
			out.set(key, roundi(value) if old is int else value)
	return out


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
			if CORE_SIZES.find(core.size) > CORE_SIZES.find(def.core_size):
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
				if not slots.has(slot_id) or module == null or not slots[slot_id]["categories"].has(module.category):
					removed["module:" + slot_id] = next["modules"][slot_id]
					next["modules"].erase(slot_id)
			var mounts := hardpoints(def, next)
			for hp_id: String in next.get("weapons", {}).keys():
				var weapon := ContentRegistry.get_weapon(next["weapons"][hp_id])
				if not mounts.has(hp_id) or weapon == null or weapon.size != StringName(mounts[hp_id]):
					_take_weapon_modules(next, hp_id, removed)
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
				_put(next["modules"], at, item_id, removed, place)
		"weapon":
			var mounts := hardpoints(def, next)
			if not mounts.has(at):
				return _no("unknown_place")
			if not next.has("weapons"):
				next["weapons"] = {}
			if item_id.is_empty():
				_take_weapon_modules(next, at, removed)
				_take(next["weapons"], at, removed, place)
			else:
				var weapon := ContentRegistry.get_weapon(item_id)
				if weapon == null:
					return _no("unknown_item")
				if weapon.size != StringName(mounts[at]):
					return _no("wrong_size")
				_take_weapon_modules(next, at, removed)
				_put(next["weapons"], at, item_id, removed, place)
		"wmod":
			var slots := weapon_module_slots(next)
			if not slots.has(at):
				return _no("unknown_place")
			if not next.has("weapon_modules"):
				next["weapon_modules"] = {}
			if next.has("off"):   # a new module starts switched on
				next["off"].erase(at)
			if item_id.is_empty():
				_take(next["weapon_modules"], at, removed, place)
			else:
				var module := ContentRegistry.get_module(item_id)
				if module == null:
					return _no("unknown_item")
				if module.category != slots[at]["type"]:
					return _no("wrong_category")
				_put(next["weapon_modules"], at, item_id, removed, place)
		_:
			return _no("unknown_place")

	if ContentRegistry.get_core(next.get("core", "")) == null:
		return _no("no_core")
	return {"ok": true, "reason": "", "loadout": next, "removed": removed}


## The modules of the weapon at `hp_id` leave with it.
static func _take_weapon_modules(next: Dictionary, hp_id: String, removed: Dictionary) -> void:
	for place: String in next.get("weapon_modules", {}).keys():
		if place.get_slice("/", 0) == hp_id:
			_take(next["weapon_modules"], place, removed, "wmod:" + place)
			if next.has("off"):
				next["off"].erase(place)


static func _put(into: Dictionary, key: String, item_id: String, removed: Dictionary, place: String) -> void:
	_take(into, key, removed, place)
	into[key] = item_id


static func _take(from: Dictionary, key: String, removed: Dictionary, place: String) -> void:
	if from.has(key):
		removed[place] = from[key]
		from.erase(key)


static func _no(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "loadout": {}, "removed": {}}
