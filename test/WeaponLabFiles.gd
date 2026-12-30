extends RefCounted

## New, copied and deleted composites of the weapon lab, and who uses a composite (system-weapon_lab.md §11). The
## registry changes at once, the files at save().

const FOLDER := "res://content/effects/composites/"
## Places whose code or data names a composite as text.
const TEXT_FOLDERS: Array[String] = ["res://gameplay", "res://data", "res://content/sites"]

var _new: Dictionary = {}       # id -> EffectResource without a file
var _deleted: Dictionary = {}   # id -> EffectResource whose file goes at save()
var _texts: Dictionary = {}     # path -> text, read one time


static func path_of(id: String) -> String:
	return FOLDER + id + "/effect.tres"


## "" or why `id` can not be the id of a new composite.
static func refusal(id: String) -> String:
	if RegEx.create_from_string("^[a-z][a-z0-9_]*$").search(id) == null:
		return "The id needs a-z, 0-9 and _ only, and starts with a letter."
	return "%s exists already." % id if ContentRegistry.effect_composites.has(id) else ""


## A new composite; with `from`, a copy of its layers.
func create(id: String, from: EffectResource = null) -> EffectResource:
	var effect := EffectResource.new()
	effect.effect_id = id
	for layer in from.layers if from != null else []:
		effect.layers.append(copy_layer(layer))
	effect.take_over_path(path_of(id))
	_new[id] = effect
	ContentRegistry.effect_composites[id] = effect
	return effect


func delete(id: String) -> void:
	var effect: EffectResource = ContentRegistry.effect_composites[id]
	ContentRegistry.effect_composites.erase(id)
	if not _new.erase(id):   # else it has no file. An id that was deleted and made again keeps its first object
		_deleted[id] = _deleted.get(id, effect)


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
			if not f in atom or (other_kind and f == &"material"):
				layer.override.clear(f)
	if not atom is ParticleAtomResource:
		layer.attractor = null


## Files of the new and the deleted composites. Edits of the others: the lab saves them as all data.
func save() -> void:
	for id: String in _deleted:
		if not _new.has(id):   # made again: the file is written over
			var dir := ProjectSettings.globalize_path(FOLDER + id)
			print("[WeaponLab] trash %s: %s" % [dir, error_string(OS.move_to_trash(dir))])
	for id: String in _new:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER + id))
		print("[WeaponLab] save %s: %s" % [path_of(id), error_string(ResourceSaver.save(_new[id], path_of(id)))])
	_deleted.clear()
	_new.clear()


## Back to the files. Returns the objects that have none.
func reset() -> Array:
	var gone: Array = _new.values()
	for id: String in _new:
		ContentRegistry.effect_composites.erase(id)
	for id: String in _deleted:
		_deleted[id].take_over_path(path_of(id))
		ContentRegistry.effect_composites[id] = _deleted[id]
	_new.clear()
	_deleted.clear()
	return gone


# ─── Users ───────────────────────────────────────────────────────────────────

## Names of all that play this composite.
func users(id: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for p: ProjectileDefinition in ContentRegistry.projectiles.values():
		if _projectile_plays(p, id):
			out.append(p.id)
	for s: String in ["shield", "hull", "rock", "projectile"]:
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
	if _texts.is_empty():
		for folder in TEXT_FOLDERS:
			_read(folder)
	for path: String in _texts:
		if _texts[path].contains("\"%s\"" % id):
			out.append(path.get_file() if path.get_file() != "site.tres" else "site " + path.get_base_dir().get_file())
	if id in ["explosion_small", "explosion_medium", "explosion_large"]:
		out.append("asteroids")   # Asteroid.gd builds the id from the size
	return out


static func _projectile_plays(p: ProjectileDefinition, id: String) -> bool:
	if [p.muzzle_flash, p.trail, p.beam].any(func(s: EffectSlot) -> bool: return s != null and s.id == id):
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


func _read(folder: String) -> void:
	for d in DirAccess.get_directories_at(folder):
		_read(folder.path_join(d))
	for f in DirAccess.get_files_at(folder):
		if f.get_extension() in ["gd", "tres"]:
			_texts[folder.path_join(f)] = FileAccess.get_file_as_string(folder.path_join(f))
