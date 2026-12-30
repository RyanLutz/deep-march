extends Resource
class_name ShipDefinition

## Typed resource for ship data. Replaces raw JSON ship definitions.

# ─── Identity ─────────────────────────────────────────────────────────────────
@export var ship_class: String = ""
@export var display_name: String = ""
@export var class_type: String = ""   # "fighter", "corvette", etc.
## Faction that owns the class (data/factions id). Its ships spawn under any faction a spawn list names.
@export var faction: String = ""
## Size class for docking (system-docking.md §3.1). One of StationConfig.ship_size_order.
@export var size_class: StringName = &""
## Commander role tags (system-ai_commander.md §5), for example "screen" or "escorted".
@export var roles: Array[StringName] = []
## Credits. Repair cost is a share of it (system-economy.md §8).
@export var base_value: int = 1000
@export var description: String = ""

# ─── Stats & Configuration ────────────────────────────────────────────────────
@export var base_stats: Dictionary = {}
@export var variants: Dictionary = {}
## Kit classes (system-shipgen.md, Kit assembly in the game): { parts_file, slots: [{ parts: {category: "name_%s"},
## ids }], fixed: {category: name}, joins: [[category, parent, parent mount, own mount]], centre, detail_normals }.
@export var kit: Dictionary = {}
@export var part_stats: Dictionary = {}
@export var hardpoint_types: Dictionary = {}
## Arc in degrees per turret hardpoint id; overrides the type's arc (weapons spec §5, Built-in Turrets).
@export var turret_arcs: Dictionary = {}
## Largest core the ship takes. Module slots come from the parts (part_stats, system-loadout.md §5).
@export_enum("small", "medium", "large") var core_size: String = "small"
@export var module_slots: Array = []
@export var default_loadout: Dictionary = {}
@export var color_scheme: Dictionary = {}
## Default fleet stance (system-fleet_command.md §3): 0 Hold Fire, 1 Defensive, 2 Aggressive.
@export_enum("Hold Fire", "Defensive", "Aggressive") var default_stance: int = 1
## Docking bays (system-carrier_docking.md §2), ship space: [{point: Vector3, out: Vector3 (unit,
## outward), class_max: StringName (a StationConfig.ship_size_order entry), capacity: int (ships)}].
@export var bays: Array = []

# ─── Assets & Effects ─────────────────────────────────────────────────────────
@export var assets: Dictionary = {}
@export var effects: Dictionary = {}

# ─── Internal (set by ContentRegistry at load time) ───────────────────────────
var _id: String = ""
var _base_path: String = ""

func get_id() -> String:
	return _id

func get_base_path() -> String:
	return _base_path

const _KIT_PREFIX := "kit:"


## The data of a variant. A named variant with `kit_id`, or a kit id `kit:<id>-<id>-…` (one id per kit slot),
## is put together from the kit. Empty when unknown.
func get_variant(variant_id: String) -> Dictionary:
	var named: Dictionary = variants.get(variant_id, {})
	var kit_id: String = named.get("kit_id", variant_id)
	if kit.is_empty() or not kit_id.begins_with(_KIT_PREFIX):
		return named
	var slots: Array = kit["slots"]
	var ids := kit_id.trim_prefix(_KIT_PREFIX).split("-")
	if ids.size() != slots.size():
		return {}
	var parts: Dictionary = (kit.get("fixed", {}) as Dictionary).duplicate()
	for i in slots.size():
		if not slots[i]["ids"].has(ids[i]):
			return {}
		for category in slots[i]["parts"]:
			parts[category] = slots[i]["parts"][category] % ids[i]
	var normals := {}
	for category in parts:
		normals[category] = kit.get("detail_normals", {}).get(parts[category], "")
	var data := { "display_name": display_name, "kit": true, "parts_file": kit["parts_file"],
		"parts": parts, "detail_normals": normals, "joins": kit.get("joins", []),
		"centre": kit.get("centre", false) }
	data.merge(named, true)
	return data


## position -> part id of a kit variant (a position is one kit slot, named by its first category). Empty when it is no kit.
func kit_parts(variant_id: String) -> Dictionary:
	var kit_id: String = variants.get(variant_id, {}).get("kit_id", variant_id)
	var slots: Array = kit.get("slots", [])
	var ids := kit_id.trim_prefix(_KIT_PREFIX).split("-")
	var out := {}
	if kit_id.begins_with(_KIT_PREFIX) and ids.size() == slots.size():
		for i in slots.size():
			out[slots[i]["parts"].keys()[0]] = ids[i]
	return out


## The kit variant id the seed picks: the same seed gives the same ship.
func kit_variant_id(seed_value: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var ids := PackedStringArray()
	for slot in kit["slots"]:
		ids.append(slot["ids"][rng.randi_range(0, slot["ids"].size() - 1)])
	return _KIT_PREFIX + "-".join(ids)
