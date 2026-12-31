extends RefCounted

## New, copied and deleted composites, weapons and projectiles of the weapon lab, and who uses them (system-weapon_lab.md
## §11, §13). The registry changes at once, the files at save().

const COMPOSITE := "composite"
const WEAPON := "weapon"
const PROJECTILE := "projectile"
## kind -> [folder, file name, form of an id, its rule in words].
const KINDS := {
	COMPOSITE: ["res://content/effects/composites/", "effect.tres", "^[a-z][a-z0-9_]*$", "a-z, 0-9 and _"],
	WEAPON: ["res://content/weapons/", "weapon.tres", "^[a-z][a-z0-9_-]*$", "a-z, 0-9, _ and -"],
	PROJECTILE: ["res://content/projectiles/", "projectile.tres", "^[a-z][a-z0-9_-]*$", "a-z, 0-9, _ and -"],
}
## Places whose code or data names a composite as text.
const TEXT_FOLDERS: Array[String] = ["res://gameplay", "res://data", "res://content/sites"]
## The same for a weapon and a projectile: also the other content, without the folders that users() reads as data.
const ITEM_FOLDERS: Array[String] = ["res://gameplay", "res://data", "res://test", "res://content"]
const DATA_FOLDERS: Array[String] = ["res://content/effects", "res://content/weapons", "res://content/projectiles"]
## What a new item takes from the loaded one, to be valid at once.
const WEAPON_BASE: Array[String] = ["type", "size", "tier", "fire_mode", "default_projectile", "ammo_type", "model"]
const PROJECTILE_BASE: Array[String] = ["tier", "ammo_type", "uses_ammo", "movement", "launch_speed", "range", "beam_width", "mass", "thrust",
		"burn_time", "turn_torque", "max_speed", "arc_end_speed", "arc_degrees", "arc_drag", "arc_thickness", "arc_thickness_end"]

var _new := {COMPOSITE: {}, WEAPON: {}, PROJECTILE: {}}       # kind -> id -> resource without a file
var _deleted := {COMPOSITE: {}, WEAPON: {}, PROJECTILE: {}}   # kind -> id -> resource whose file goes at save()
var _texts: Dictionary = {}     # folder -> path -> text, read one time


static func path_of(id: String, kind := COMPOSITE) -> String:
	return KINDS[kind][0] + id + "/" + KINDS[kind][1]


static func registry(kind: String) -> Dictionary:
	match kind:
		WEAPON: return ContentRegistry.weapons
		PROJECTILE: return ContentRegistry.projectiles
	return ContentRegistry.effect_composites


## "" or why `id` can not be the id of a new item.
static func refusal(id: String, kind := COMPOSITE) -> String:
	if RegEx.create_from_string(KINDS[kind][2]).search(id) == null:
		return "The id needs %s only, and starts with a letter." % KINDS[kind][3]
	return "%s exists already." % id if registry(kind).has(id) else ""


## A new item of any kind. `copy`: all values of the item `from`; else only what a new one needs.
func make(kind: String, id: String, from: Resource, copy: bool) -> Resource:
	if kind == COMPOSITE:
		return create(id, from if copy else null)
	var out: Resource
	if copy:
		out = from.duplicate_deep()
		out.display_name += " copy"
	else:
		out = from.get_script().new()
		for f in WEAPON_BASE if kind == WEAPON else PROJECTILE_BASE:
			out.set(f, from.get(f))
		if from is ProjectileDefinition and from.body != null:
			out.body = from.body.duplicate()   # else nobody sees the shot
		out.display_name = id
		if from is ProjectileDefinition and from.life() != INF:
			var last := ProjectileTrigger.new()
			last.condition = "time"
			last.value = from.life()
			last.results.append(ProjectileResult.new())   # `end`
			out.triggers.append(last)
	out.id = id
	out.test_data = true   # else the loadout tables draw it for ships
	out.price = 0
	_add(kind, id, out)
	return out


## A new composite; with `from`, a copy of its layers.
func create(id: String, from: EffectResource = null) -> EffectResource:
	var effect := EffectResource.new()
	effect.effect_id = id
	for layer in from.layers if from != null else []:
		effect.layers.append(copy_layer(layer))
	_add(COMPOSITE, id, effect)
	return effect


func _add(kind: String, id: String, item: Resource) -> void:
	item.take_over_path(path_of(id, kind))
	_new[kind][id] = item
	registry(kind)[id] = item
	ContentRegistry._mounts.clear()


func delete(id: String, kind := COMPOSITE) -> void:
	var item: Resource = registry(kind)[id]
	registry(kind).erase(id)
	if not _new[kind].erase(id):   # else it has no file. An id that was deleted and made again keeps its first object
		_deleted[kind][id] = _deleted[kind].get(id, item)
	ContentRegistry._mounts.clear()


## True when the item was deleted: its edits are not saved.
static func is_gone(item: Resource) -> bool:
	for kind: String in KINDS:
		if item.resource_path.begins_with(KINDS[kind][0]):
			return registry(kind).get(item.resource_path.get_base_dir().get_file()) != item
	return false


## Own overrides and attractor, the same atom.
static func copy_layer(layer: CompositeLayerResource) -> CompositeLayerResource:
	var out: CompositeLayerResource = layer.duplicate()
	if layer.override != null:
		out.override = EffectOverride.new()
		var values := layer.override.values()
		for f: StringName in values:
			out.override.set(f, values[f])
	if layer.attractor != null:
		out.attractor = layer.attractor.duplicate()
	return out


## Another atom for a layer: what the new one does not have goes away.
static func set_atom(layer: CompositeLayerResource, atom: AtomResource) -> void:
	var other_kind: bool = layer.atom == null or layer.atom.get_script() != atom.get_script()
	layer.atom = atom
	if layer.override != null:
		for f: StringName in layer.override.values():
			if not atom.values().has(f) or (other_kind and f == &"material"):
				layer.override.clear(f)
	if not atom is ParticleAtomResource:
		layer.attractor = null


## Files of the new and the deleted items. Edits of the others: the lab saves them as all data.
func save() -> void:
	for kind: String in KINDS:
		for id: String in _deleted[kind]:
			if not _new[kind].has(id):   # made again: the file is written over
				var dir := ProjectSettings.globalize_path(KINDS[kind][0] + id)
				print("[WeaponLab] trash %s: %s" % [dir, error_string(OS.move_to_trash(dir))])
		for id: String in _new[kind]:
			var path := path_of(id, kind)
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
			print("[WeaponLab] save %s: %s" % [path, error_string(ResourceSaver.save(_new[kind][id], path))])
		_deleted[kind].clear()
		_new[kind].clear()


## Back to the files. Returns the objects that have none.
func reset() -> Array:
	var gone: Array = []
	for kind: String in KINDS:
		gone.append_array(_new[kind].values())
		for id: String in _new[kind]:
			registry(kind).erase(id)
		for id: String in _deleted[kind]:
			_deleted[kind][id].take_over_path(path_of(id, kind))
			registry(kind)[id] = _deleted[kind][id]
		_new[kind].clear()
		_deleted[kind].clear()
	ContentRegistry._mounts.clear()
	return gone


# ─── Users ───────────────────────────────────────────────────────────────────

## Names of all that use this item.
func users(id: String, kind := COMPOSITE) -> PackedStringArray:
	var out: PackedStringArray = []
	if kind != COMPOSITE:
		return _item_users(id, kind)
	for p: ProjectileDefinition in ContentRegistry.projectiles.values():
		if _projectile_plays(p, id):
			out.append(p.id)
	for s: String in ContentRegistry.get_all_ids("surfaces"):
		if ContentRegistry.get_surface(s).default_effect == id:
			out.append("default of surface " + s)
	for ship: String in ContentRegistry.ships:
		if ContentRegistry.get_ship(ship).effects.values().any(func(e: Variant) -> bool: return EffectSlot.of(e).id == id):
			out.append(ship)
	for type: String in ContentRegistry.get_all_ids("damage_types"):
		var sizes: Array = []
		for size: String in EffectsService._BALANCE.death_size_by_class.values():
			if not size in sizes and EffectsService.death_effect(type, size) == id:
				sizes.append(size)
		if not sizes.is_empty():
			out.append("ship death by %s (%s)" % [type, ", ".join(sizes)])
	for path in _paths_with(TEXT_FOLDERS, ["\"%s\"" % id]):
		out.append(path.get_file() if path.get_file() != "site.tres" else "site " + path.get_base_dir().get_file())
	if id in ["explosion_small", "explosion_medium", "explosion_large"]:
		out.append("asteroids")   # Asteroid.gd builds the id from the size
	return out


static func _projectile_plays(p: ProjectileDefinition, id: String) -> bool:
	if [p.muzzle_flash, p.body, p.trail, p.beam].any(func(s: EffectSlot) -> bool: return s != null and s.id == id):
		return true
	for t in p.triggers:
		for r in t.results:
			if r.kind == "effect":
				if r.effect != null and r.effect.id != "":
					if r.effect.id == id:
						return true
				elif t.has_result("explode") and ContentRegistry.default_effect(p, t, "") == id:
					return true
	return false


func _item_users(id: String, kind: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var marks: Array[String] = ["\"%s\"" % id]
	if kind == PROJECTILE:
		out = takers(id)
		for p: ProjectileDefinition in ContentRegistry.projectiles.values():
			if p.triggers.any(func(t: ProjectileTrigger) -> bool:
					return t.results.any(func(r: ProjectileResult) -> bool: return r.kind == "spawn" and r.projectile == id)):
				out.append("spawned by " + p.id)
	else:
		var folder: String = KINDS[WEAPON][0] + id + "/"
		marks.append(folder)
		var own := ContentRegistry.get_weapon(id)
		for w: WeaponDefinition in ContentRegistry.weapons.values():
			if w != own and (w.model.begins_with(folder) or w.icon.begins_with(folder)):
				out.append("files for " + w.id)
		var drawn: PackedStringArray = []
		for f: String in ContentRegistry.get_all_ids("factions"):
			if own != null and not own.test_data and ContentRegistry.get_faction(f).loadout_table.values().any(
					func(row: Dictionary) -> bool: return float(row.get(String(own.type), 0.0)) > 0.0):
				drawn.append(f)
		if not drawn.is_empty():
			out.append("random loadouts of " + ", ".join(drawn))
	for path in _paths_with(ITEM_FOLDERS, marks):
		out.append(path.trim_prefix("res://content/").trim_prefix("res://") if path.get_extension() == "gd" or not path.begins_with("res://content/")
				else path.trim_prefix("res://content/").get_base_dir())
	return out


## Ids of the weapons that take this projectile: first the ones with it as their default, test data last.
static func takers(projectile: String) -> PackedStringArray:
	var found: Array = []
	for w: WeaponDefinition in ContentRegistry.weapons.values():
		if w.accepts(projectile):
			found.append([w.test_data, w.default_projectile != projectile, w.id])
	found.sort()
	return PackedStringArray(found.map(func(f: Array) -> String: return f[2]))


## What a weapon needs before it can fire.
static func weapon_errors(w: WeaponDefinition) -> Array[String]:
	var out := ContentRegistry.weapon_errors(w)
	if not ResourceLoader.exists(w.model):
		out.append("no model")
	return out


## What a new weapon does not have yet. Only for test data: the other weapons are in the game as they are.
static func weapon_lacks(w: WeaponDefinition) -> PackedStringArray:
	var out: PackedStringArray = []
	if not w.test_data:
		return out
	if w.model != "" and not w.model.begins_with(KINDS[WEAPON][0] + w.id + "/"):
		out.append("own model (shares %s)" % w.model.get_file())
	for f: String in ["icon", "description", "price", "mass", "shot_power", "shot_heat"]:
		if not w.get(f):
			out.append(f.replace("_", " "))
	return out


## Paths of the files in `folders` that hold one of `marks`.
func _paths_with(folders: Array[String], marks: Array[String]) -> PackedStringArray:
	var out: PackedStringArray = []
	for folder in folders:
		if not _texts.has(folder):
			_texts[folder] = {}
			_read(folder, _texts[folder])
		for path: String in _texts[folder]:
			if marks.any(func(m: String) -> bool: return _texts[folder][path].contains(m)):
				out.append(path)
	return out


func _read(folder: String, into: Dictionary) -> void:
	for d in DirAccess.get_directories_at(folder):
		if not folder.path_join(d) in DATA_FOLDERS:
			_read(folder.path_join(d), into)
	for f in DirAccess.get_files_at(folder):
		if f.get_extension() in ["gd", "tres"]:
			into[folder.path_join(f)] = FileAccess.get_file_as_string(folder.path_join(f))
