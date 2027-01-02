extends RefCounted

## The content files of the weapon lab and the effects lab: new, copied, deleted and edited items, who uses them, and files that
## something else changed (system-weapon_lab.md §13, system-effects_lab.md §6). The registry changes at once, the files at save().

const TEST_WEAPON := "lab_test"   # the lab's own weapon, with no file (system-weapon_lab.md §9)
const COMPOSITE := "composite"
const WEAPON := "weapon"
const PROJECTILE := "projectile"
## kind -> [folder, file name, form of an id, its rule in words].
const KINDS := {
	COMPOSITE: ["res://content/effects/composites/", "effect.tres", "^[a-z][a-z0-9_]*$", "a-z, 0-9 and _"],
	WEAPON: ["res://content/weapons/", "weapon.tres", "^[a-z][a-z0-9_-]*$", "a-z, 0-9, _ and -"],
	PROJECTILE: ["res://content/projectiles/", "projectile.tres", "^[a-z][a-z0-9_-]*$", "a-z, 0-9, _ and -"],
}
## Folder -> [file name, registry]: files that look() reads again when they change on disk.
const WATCHED := {
	"res://content/effects/atoms/": ["atom.tres", "effect_atoms"],
	"res://content/effects/composites/": ["effect.tres", "effect_composites"],
	"res://content/weapons/": ["weapon.tres", "weapons"],
	"res://content/projectiles/": ["projectile.tres", "projectiles"],
	"res://content/modules/": ["module.tres", "modules"],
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
var _stamps: Dictionary = {}    # path -> [time, md5] of the file that the object here has the values of
## Files with an edit since the last save or reset -> true.
var dirty: Dictionary = {}
## Path -> true: the file changed on disk and has an edit here. save() leaves it alone until keep() or take().
var conflicts: Dictionary = {}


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
	effect.description = from.description if from != null else ""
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


func unsaved() -> bool:
	return not dirty.is_empty() or KINDS.keys().any(func(kind: String) -> bool: return not _new[kind].is_empty() or not _deleted[kind].is_empty())


## True when Save has something to do for this item.
func waits(r: Resource) -> bool:
	return dirty.has(r) or KINDS.keys().any(func(kind: String) -> bool: return r in _new[kind].values())


## Writes all edits, or only the item `only` (and the deletes of the kind `deletes`). A file in `conflicts` stays as it is, and its edit stays here.
func save(only: Resource = null, deletes := "") -> void:
	look(true)
	var done: Array = []   # paths
	for kind: String in KINDS:
		for id: String in _deleted[kind].keys():
			var path := path_of(id, kind)
			if (only != null and deletes != kind) or conflicts.has(path):
				continue
			if not _new[kind].has(id):   # made again: the file is written over
				var dir := ProjectSettings.globalize_path(path.get_base_dir())
				print("[Lab] trash %s: %s" % [dir, error_string(OS.move_to_trash(dir))])
				done.append(path)
			_deleted[kind].erase(id)
		for id: String in _new[kind].keys():
			var path := path_of(id, kind)
			if (only == null or only == _new[kind][id]) and not conflicts.has(path) and _write(_new[kind][id], path):
				done.append(path)
				_new[kind].erase(id)
	for r: Resource in dirty.keys():
		if (only != null and only != r) or conflicts.has(r.resource_path):
			continue
		if is_gone(r) or r.resource_path in done or _write(r, r.resource_path):
			done.append(r.resource_path)
			dirty.erase(r)
	if not _stamps.is_empty():
		for path: String in done:
			_stamp(path)


static func _write(r: Resource, path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var error := ResourceSaver.save(r, path)
	print("[Lab] save %s: %s" % [path, error_string(error)])
	return error == OK


## Back to the files. Returns the objects that have none.
func reset() -> Array:
	var gone: Array = []
	for kind: String in KINDS:
		gone.append_array(_new[kind].values())
		for id: String in _new[kind]:
			registry(kind).erase(id)
		for id: String in _deleted[kind]:
			_restore(kind, id)
		_new[kind].clear()
		_deleted[kind].clear()
	for r: Resource in dirty:
		if not r in gone:
			_read_again(r)
	dirty.clear()
	for path: String in conflicts:
		_stamps[path] = [-1, "-"]   # look() takes it
	conflicts.clear()
	look(true)
	ContentRegistry._mounts.clear()
	return gone


func _restore(kind: String, id: String) -> void:
	_deleted[kind][id].take_over_path(path_of(id, kind))
	registry(kind)[id] = _deleted[kind][id]


## One item back to its file, and the deletes of its kind back. An item with no file goes away.
func reset_one(r: Resource, kind: String) -> void:
	for id: String in _deleted[kind]:
		_new[kind].erase(id)   # made again
		_restore(kind, id)
	_deleted[kind].clear()
	for id: String in _new[kind].keys():
		if _new[kind][id] == r:
			_new[kind].erase(id)
			registry(kind).erase(id)
			dirty.erase(r)
	revert(r)
	ContentRegistry._mounts.clear()


## One item back to its file.
func revert(r: Resource) -> void:
	if dirty.erase(r):
		_read_again(r)


## Values from disk, into the object that the game code holds. References to other files stay the shared objects.
static func _read_again(r: Resource) -> bool:
	if not FileAccess.file_exists(r.resource_path):
		return false   # new and deleted again
	var fresh := ResourceLoader.load(r.resource_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if fresh == null:
		return false
	for p: Dictionary in fresh.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_STORAGE:
			r.set(p.name, fresh.get(p.name))
	r.emit_changed()
	return true


# ─── Files that something else changes ───────────────────────────────────────

## Remember the files as they are now. Call at the start, before the first look().
func watch() -> void:
	for path: String in _paths():
		_stamp(path)


func _stamp(path: String) -> void:
	if not WATCHED.has(path.get_base_dir().get_base_dir() + "/"):
		return   # the settings of a lab
	if FileAccess.file_exists(path):
		_stamps[path] = [FileAccess.get_modified_time(path), FileAccess.get_md5(path)]
	else:
		_stamps.erase(path)


static func _paths() -> Array:
	var out: Array = []
	for folder: String in WATCHED:
		for d in DirAccess.get_directories_at(folder):
			var path: String = folder + d + "/" + WATCHED[folder][0]
			if FileAccess.file_exists(path):
				out.append(path)
	return out


## Takes over what changed on disk since the last look; an item with an edit here goes to `conflicts`. True: something is new.
## `sure`: compare the contents too (before a save), else only files with a new time.
func look(sure := false) -> bool:
	if _stamps.is_empty():
		return false   # watch() was not called
	var changed := false
	var found := _paths()
	for path: String in found + _stamps.keys().filter(func(p: String) -> bool: return not p in found):
		var there: bool = path in found
		var old: Array = _stamps.get(path, [0, ""])
		var time := FileAccess.get_modified_time(path) if there else 0
		if not sure and there and (time == old[0] or time + 1 >= Time.get_unix_time_from_system()):
			continue   # the same, or perhaps written now: the next look
		var md5 := FileAccess.get_md5(path) if there else ""
		if md5 == old[1]:
			_stamps[path] = [time, md5]
			conflicts.erase(path)
		elif _edited_here(path):
			changed = changed or not conflicts.has(path)
			conflicts[path] = true
		elif _take(path, there):
			changed = true
			if there:
				_stamps[path] = [time, md5]
			else:
				_stamps.erase(path)
	if changed:
		ContentRegistry._mounts.clear()
		_texts.clear()
	return changed


## The registry of a watched file.
static func _registry_at(path: String) -> Dictionary:
	return ContentRegistry.get(WATCHED[path.get_base_dir().get_base_dir() + "/"][1])


static func _id_at(path: String) -> String:
	return path.get_base_dir().get_file()


static func _kind_at(path: String) -> String:
	for kind: String in KINDS:
		if path.begins_with(KINDS[kind][0]):
			return kind
	return ""


func _edited_here(path: String) -> bool:
	var kind := _kind_at(path)
	var id := _id_at(path)
	return dirty.has(_registry_at(path).get(id)) or (kind != "" and (_new[kind].has(id) or _deleted[kind].has(id)))


static func _take(path: String, there: bool) -> bool:
	var items := _registry_at(path)
	var id := _id_at(path)
	if not there:
		items.erase(id)
		return true
	if items.has(id):
		return _read_again(items[id])
	var fresh := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if fresh == null:
		return false
	fresh.take_over_path(path)
	items[id] = fresh
	return true


## A conflict: the edit here wins, the next save() writes it.
func keep(path: String) -> void:
	conflicts.erase(path)
	_stamp(path)


## A conflict: the file wins, the edit here is lost.
func take(path: String) -> void:
	var kind := _kind_at(path)
	var id := _id_at(path)
	if kind != "":
		_new[kind].erase(id)
		if _deleted[kind].has(id):
			_restore(kind, id)
			_deleted[kind].erase(id)
	dirty.erase(_registry_at(path).get(id))
	conflicts.erase(path)
	_stamps[path] = [-1, "-"]
	look(true)


## A warning with both choices for each conflict, in `box`. `changed` runs after a choice.
func show_conflicts(box: Container, ui: Control, changed: Callable) -> void:
	for c in box.get_children():
		c.queue_free()
	for path: String in conflicts:
		var h := HBoxContainer.new()
		box.add_child(h)
		ui.warning(h, "%s: the file changed, and it has an edit here. SAVE does not write it." % _id_at(path))
		(h.get_child(-1) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for choice: Array in [["KEEP MINE", keep], ["LOAD THE FILE", take]]:
			ui.button(h, choice[0], func() -> void:
				(choice[1] as Callable).call(path)
				changed.call(), true)


# ─── Users ───────────────────────────────────────────────────────────────────

## Names of all that use this item.
func users(id: String, kind := COMPOSITE) -> PackedStringArray:
	var out: PackedStringArray = []
	if kind != COMPOSITE:
		return _item_users(id, kind)
	for p: ProjectileDefinition in ContentRegistry.projectiles.values():
		if p.resource_path != "" and _projectile_plays(p, id):   # no path: the shot of the effects lab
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
		if w.id != TEST_WEAPON and w.accepts(projectile):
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
