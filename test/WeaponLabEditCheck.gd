extends Node

## Headless check of the Projectiles tab of the weapon lab (system-weapon_lab.md §12): presses its controls.

const Lab := preload("res://test/WeaponLab.tscn")
const Projectile := preload("res://test/WeaponLabProjectile.gd")
const Files := preload("res://test/WeaponLabFiles.gd")
const COPY := "user://weapon_lab_edit_check.tres"

var _failed := 0
var _lab: Node3D
var _p: ProjectileDefinition


func _ready() -> void:
	_lab = Lab.instantiate()
	add_child(_lab)
	_lab._scripted = true
	await get_tree().create_timer(1.0).timeout
	_p = ContentRegistry.get_projectile(_lab._projectile)
	# Its own slots: the file belongs to the user.
	var in_file := _text(_p)
	_p.muzzle_flash = EffectSlot.of("muzzle_autocannon")
	_p.body = EffectSlot.of("body_shell")
	_p.trail = EffectSlot.of("trail_ballistic")
	await _lab._rebuild()
	var count := _p.triggers.size()

	# Slots: the drawer sets and clears the composite.
	await _pick("muzzle_autocannon", "muzzle_plasma_burst")
	_expect(_p.muzzle_flash.id == "muzzle_plasma_burst", "muzzle flash from the drawer")
	await _pick("muzzle_plasma_burst", "")
	_expect(_p.muzzle_flash.id == "", "muzzle flash none")
	await _pick("trail_ballistic", "")
	_expect(_p.trail.id == "" and EffectsService.trail_look(_p.trail).is_empty(), "no trail: no streak")
	await _pick("body_shell", "body_plasma")
	_expect(_p.body.id == "body_plasma" and EffectsService.body_look(_p.body)[&"length"] == 12.0, "body from the drawer")
	_drawn()

	# Triggers and results. The panel stays where it is.
	_lab._show_tab("projectiles")
	for i in 3:
		await get_tree().process_frame
	_lab._scroll().scroll_vertical = 500
	await _press("ADD TRIGGER")
	_expect(_lab._scroll().scroll_vertical == 500, "scroll kept: %d" % _lab._scroll().scroll_vertical)
	_expect(_p.triggers.size() == count + 1, "trigger added")
	var t: ProjectileTrigger = _p.triggers[-1]
	await _press("ADD RESULT", -1)
	var r: ProjectileResult = t.results[0]
	var kinds := _options(r, "kind")
	_expect(kinds.size() == ProjectileResult.FIELDS.size(), "kinds from the resource")
	for kind in kinds:
		await _choose(_last_option(kinds), kind)
		_expect(r.kind == kind, "kind " + kind)
		for f: String in ProjectileResult.FIELDS[kind]:   # a value to see it go away
			if r.get(f) is float:
				r.set(f, 7.0)
	_expect(r.amount == 0.0 and r.mine_rate == 0.0, "values of other kinds are cleaned")
	await _choose(_last_option(_options(t, "condition")), "interval")
	_expect(t.condition == "interval" and t.value > 0.0 and _p.errors().is_empty(), "interval has a value: %s" % [_p.errors()])
	await _choose(_last_option(kinds), "effect")
	await _pick(Projectile.DEFAULT, "explosion_heat_small", -1)
	_expect(r.effect != null and r.effect.id == "explosion_heat_small", "effect of the result")
	r.effect.set(&"scale", 0.5)
	_expect(ResourceSaver.save(_p, COPY) == OK, "save")
	var back: ProjectileDefinition = ResourceLoader.load(COPY, "", ResourceLoader.CACHE_MODE_IGNORE)
	var got: ProjectileTrigger = back.triggers[-1]
	_expect(back.triggers.size() == count + 1 and got.condition == "interval" and got.value == t.value
			and got.results[0].effect.id == "explosion_heat_small" and got.results[0].effect.value(&"scale", 0.0) == 0.5, "read back")

	# In flight: shots run the new trigger, and its removal does not break them.
	t.value = 0.05
	_lab._apply_edits(_p)
	await _settle()   # an earlier edit can wait still
	var played := [0]
	LocationEventBus.of(_lab._rig.shooter).projectile_hit.connect(func(_a: Variant, _b: Variant, id: String, _c: Variant, _d: Variant) -> void:
				played[0] += 1 if id == "explosion_heat_small" else 0)
	_lab._rig.trigger = true
	for i in 40:
		await get_tree().physics_frame
	_expect(played[0] > 0, "the new trigger plays its effect")
	await _press("REMOVE RESULT", -1)
	_expect(t.results.is_empty(), "result removed")
	await _press("REMOVE TRIGGER", -1)
	_expect(_p.triggers.size() == count, "trigger removed")
	for i in 40:
		await get_tree().physics_frame

	# Reset brings back removed and added ones.
	await _press("REMOVE TRIGGER")
	await _press("ADD TRIGGER")
	await _press("ADD TRIGGER")
	_lab._reset()
	await get_tree().create_timer(0.6).timeout
	_expect(_text(_p) == in_file, "Reset gives the file back")
	DirAccess.remove_absolute(COPY)
	await _library()
	_expect(not _lab._files.unsaved() and _lab._files._stamps.size() > 100, "nothing is unsaved, and the lab watches the files")
	_expect(_lab._shape.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.tooltip_text == "OPEN IN EFFECTS LAB"), "open in effects lab")
	print("[WeaponLabEditCheck] %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	get_tree().quit(mini(_failed, 1))


## Body and streak (system-effects.md §6): the merge order, `scale`, no node, and what the content uses.
func _drawn() -> void:
	var slot := EffectSlot.of({"id": "body_plasma", "width": 2.0, "scale": 2.0, "rim_color": Color.RED})
	var look := EffectsService.body_look(slot)
	_expect(look[&"length"] == 24.0 and look[&"width"] == 4.0 and look[&"rim_color"] == Color.RED
			and look[&"core_color"] == EffectsService.body_look(EffectSlot.of("body_plasma"))[&"core_color"], "atom, layer, slot: %s" % look)
	_expect(EffectsService.body_look(null).is_empty() and EffectsService.body_look(EffectSlot.of("trail_ballistic")).is_empty()
			and EffectsService.trail_look(EffectSlot.of("trail_missile_exhaust")).is_empty(), "another kind of atom: nothing")
	EffectsService.spawn("body_shell", Vector3.ZERO)
	_expect(EffectsService.spawn_attached("trail_ballistic", _lab).nodes.is_empty(), "no node")
	for id: String in ["body", "streak"]:
		var atom := ContentRegistry.get_atom(id)
		var shown := atom.get_property_list().filter(func(p: Dictionary) -> bool:
			return p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_EDITOR and not p.name in ["atom_id", "description"])
		_expect(shown.size() == atom.values().size(), "%s: only its own fields" % id)
	for p: ProjectileDefinition in ContentRegistry.projectiles.values():
		if p.body != null and p.body.id != "":
			_expect(not EffectsService.body_look(p.body).is_empty(), "%s: %s has no body" % [p.id, p.body.id])
		if p.movement == "coast" and p.trail != null and p.trail.id != "":
			_expect(not EffectsService.trail_look(p.trail).is_empty(), "%s: %s has no streak" % [p.id, p.trail.id])


## The library (§13): pick, new, copy, delete, Reset. Nothing is saved to the content folders.
func _library() -> void:
	var weapons := ContentRegistry.weapons.keys()
	var shots := ContentRegistry.projectiles.keys()
	for id: String in shots:   # each one can be picked
		_lab._load_projectile(id)
		var w := ContentRegistry.get_weapon(_lab._weapon)
		_expect(w.accepts(id) and _lab._projectile == id, "pick " + id)
	await _settle()
	var orphans: Array = shots.filter(func(id: String) -> bool: return Files.takers(id).is_empty())
	_expect(not orphans.is_empty(), "a projectile that no weapon takes")
	_lab._load_projectile(orphans[0])
	await _settle()
	_expect(_lab._shape._projectile.id == orphans[0] and _lab._rig != null and _lab._weapon == Files.TEST_WEAPON, "no weapon: the test weapon fires it")
	_lab._rig.trigger = true
	for i in 90:
		await get_tree().physics_frame
	_expect(_lab._rig.shots > 0, "the test weapon fires")

	# A new weapon fires at once and no loadout draws it.
	_lab._load_weapon("autocannon-small")
	await _settle()
	await _manage("weapons", "zz-gun", "NEW")
	var gun := ContentRegistry.get_weapon("zz-gun")
	_expect(_lab._weapon == "zz-gun" and Files.weapon_errors(gun).is_empty() and gun.test_data and gun.price == 0, "new weapon")
	_lab._rig.trigger = true
	for i in 90:
		await get_tree().physics_frame
	_expect(_lab._rig.shots > 0, "the new weapon fires")
	for i in 50:
		_expect(Fit.draw_weapons({"default": {"gun": 1.0}}, [] as Array[StringName], {"a": gun.size}, i)["a"] != "zz-gun", "no loadout draws it")
	gun.model = ""
	_lab._apply_edits(gun)
	await _settle()
	_expect(_lab._rig == null and "no model" in Files.weapon_errors(gun), "without a model: no rig, no crash")

	# A copy of each projectile has the same data in own objects.
	var files := Files.new()
	for id: String in shots:
		var a := ContentRegistry.get_projectile(id)
		var b: ProjectileDefinition = files.make(Files.PROJECTILE, "zz-copy", a, true)
		_expect(_text(a) == _text(b) and b.errors() == a.errors() and b != a, "copy of %s: %s, not %s" % [id, _text(b), _text(a)])
		for i in a.triggers.size():
			_expect(a.triggers[i] != b.triggers[i], "own trigger")
			for n in a.triggers[i].results.size():
				var r := a.triggers[i].results[n]
				_expect(r != b.triggers[i].results[n] and (r.effect == null or r.effect != b.triggers[i].results[n].effect), "own result")
		files.delete("zz-copy", Files.PROJECTILE)
		_expect((files.make(Files.PROJECTILE, "zz-new", a, false) as ProjectileDefinition).errors().is_empty(), "new one from " + id)
		files.delete("zz-new", Files.PROJECTILE)

	# A changed ammo_type takes the loaded projectile away; the tabs keep it.
	_lab._load_weapon("autocannon-small")
	await _settle()
	await _manage("projectiles", "zz-shot", "DUPLICATE")
	var shot := ContentRegistry.get_projectile("zz-shot")
	_expect(_lab._projectile == "zz-shot" and _lab._weapon == "autocannon-small", "the copy is loaded")
	shot.ammo_type = "zz"
	_lab._apply_edits(shot)
	await _settle()
	_expect(_lab._weapon == Files.TEST_WEAPON and _lab._projectile == "zz-shot", "ammo_type changed: still in the tabs")

	# Delete: users by name; the loaded projectile and the loaded weapon can go.
	_expect("autocannon-small" in _lab._files.users("autocannon_shell-small", Files.PROJECTILE), "users of a projectile")
	var users: PackedStringArray = _lab._files.users("autocannon-small", Files.WEAPON)
	_expect("ships/corvette_patrol" in users and Array(users).any(func(u: String) -> bool: return u.begins_with("random loadouts")), "users of a weapon: %s" % [users])
	_lab._load_weapon("autocannon-small")
	await _settle()
	await _manage("projectiles", "", "DELETE")
	_expect(not ContentRegistry.projectiles.has("autocannon_shell-small") and _lab._rig == null, "default projectile deleted: no rig")
	await _manage("weapons", "", "DELETE")
	_expect(not ContentRegistry.weapons.has("autocannon-small") and ContentRegistry.weapons.has(_lab._weapon), "loaded weapon deleted: another one")
	_lab._reset()
	await _settle()
	weapons.sort()
	shots.sort()
	var now := ContentRegistry.weapons.keys()
	var now_shots := ContentRegistry.projectiles.keys()
	now.sort()
	now_shots.sort()
	_expect(now == weapons and now_shots == shots, "Reset: the same library")
	_expect(not DirAccess.dir_exists_absolute("res://content/weapons/zz-gun"), "no file without Save")


func _settle() -> void:
	await get_tree().create_timer(0.7).timeout


## New, Duplicate or Delete (with its second question) in a tab.
func _manage(tab: String, id: String, caption: String) -> void:
	_lab._show_tab(tab)
	var box: Control = _lab._boxes[tab].find_child("Manage", true, false)
	for step: String in [caption, "DELETE "] if caption == "DELETE" else [caption]:
		for i in 3:
			await get_tree().process_frame
		if id != "":
			(box.find_child("NewId", true, false) as LineEdit).text = id
		for b: Button in box.find_children("*", "Button", true, false):
			if b.text == step or (step.ends_with(" ") and b.text.begins_with(step)):
				b.pressed.emit()
				break
	await _settle()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		print("[WeaponLabEditCheck] FAIL: ", what)


## All that a save of the slots and triggers would hold.
func _text(p: ProjectileDefinition) -> String:
	var out: Array = []
	for s: EffectSlot in [p.muzzle_flash, p.body, p.trail, p.beam]:
		var values: Dictionary = {}
		if s != null:
			values.merge(s.values())
		values.sort()   # a copy sets them in another order
		out.append([s.id, values] if s != null else null)
	for t in p.triggers:
		out.append([t.condition, t.surface, t.value])
		for r in t.results:
			out.append([r.kind, r.amount, r.damage_type, r.effect.id if r.effect != null else ""])
	return str(out)


func _options(obj: Resource, key: String) -> PackedStringArray:
	for p: Dictionary in obj.get_property_list():
		if p.name == key:
			return p.hint_string.split(",")
	return []


func _buttons(caption: String) -> Array:
	return _lab._shape.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == caption or b.tooltip_text == caption)


func _press(caption: String, at := 0) -> void:
	var found := _buttons(caption)
	_expect(not found.is_empty(), "button " + caption)
	if not found.is_empty():
		found[at].pressed.emit()
	for i in 3:
		await get_tree().process_frame


## The composite button that shows `shown`, then the row of `id` in the drawer.
func _pick(shown: String, id: String, at := 0) -> void:
	await _press(shown + "  >", at)
	var rows: Array = _lab._composites._list.get_children().filter(func(b: Button) -> bool: return b.tooltip_text == id)
	_expect(_lab._composites.visible and rows.size() == 1, "drawer row '%s'" % id)
	if not rows.is_empty():
		rows[0].pressed.emit()
	for i in 3:
		await get_tree().process_frame


## The last pick list with exactly these choices.
func _last_option(items: PackedStringArray) -> OptionButton:
	var out: OptionButton = null
	for ob: OptionButton in _lab._shape.find_children("*", "OptionButton", true, false):
		if ob.item_count == items.size() and ob.get_item_text(0) == items[0]:
			out = ob
	return out


func _choose(ob: OptionButton, item: String) -> void:
	for i in ob.item_count:
		if ob.get_item_text(i) == item:
			ob.select(i)
			ob.item_selected.emit(i)
	for i in 3:
		await get_tree().process_frame
