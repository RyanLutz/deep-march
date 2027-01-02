extends Node

## Headless check of the effects lab (system-effects_lab.md): presses its controls. It writes only composites with the ids below,
## and removes them again.

const Lab := preload("res://test/EffectsLab.tscn")
const Files := preload("res://test/WeaponLabFiles.gd")
const Stage := preload("res://test/EffectsLabStage.gd")
const ColorField := preload("res://test/WeaponLabColor.gd")
const ID := "zz_check"
const COPY := "zz_check_two"
const HDR := Color(2.5, 1.25, 0.5, 1.0)

var _failed := 0
var _told := {}
var _lab: Node3D
var _files: Files


func _ready() -> void:
	_clean()
	var before := _contents()
	_lab = Lab.instantiate()
	add_child(_lab)
	_files = _lab._files
	await _settle()
	await _library()
	var effect := await _make()
	await _layers(effect)
	await _save_and_look(effect)
	await _copies(effect)
	await _delete()
	await _random()
	await _random_ui()
	FileAccess.open(_lab.ASK, FileAccess.WRITE).store_string("impact_hull")
	_lab._look()
	_expect(_lab._open == "impact_hull" and not FileAccess.file_exists(_lab.ASK), "the weapon lab opens a composite")
	await _shots()
	_lab.free()
	_clean()
	_expect(_contents() == before, "the content files are as before")
	print("[EffectsLabCheck] %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	get_tree().quit(mini(_failed, 1))


func _library() -> void:
	var all := ContentRegistry.effect_composites.size()
	_expect(_lab._rows.get_child_count() == all, "one row per composite")
	_lab._needle = "sparks"
	_expect(_lab._shown_ids().has("impact_hull") and not _lab._shown_ids().has("beam_laser"), "search in the atoms")
	_lab._needle = ""
	await _press("DEATH 6")
	_expect(_lab._shown_ids().all(func(id: String) -> bool: return id.begins_with("death_")), "type filter")
	_lab._type = ""
	_lab._show("")
	for id: String in ContentRegistry.effect_composites:
		_expect(ContentRegistry.get_composite(id).description != "", "%s has a description" % id)


func _make() -> EffectResource:
	await _press("+ NEW COMPOSITE")
	_field("NewId").text = "explosion"
	await _press("CREATE")
	_expect(_lab._dialog != null and _lab._open == "", "a name in use is refused")
	_field("NewId").text = ID
	_field("Description").text = "a check"
	await _press("CREATE")
	var effect := ContentRegistry.get_composite(ID)
	_expect(_lab._open == ID and effect.layers.is_empty() and effect.description == "a check", "blank new composite")
	_expect(not FileAccess.file_exists(Files.path_of(ID)), "no file before SAVE")
	return effect


func _layers(effect: EffectResource) -> void:
	var ids: Array = _lab.Editor.atom_ids()
	for id: String in ids:   # each atom can be added; its values show
		await _press("+ ADD ATOM")
		await _press(id)
		await _press("ADD")
		_expect(effect.layers[-1].atom.atom_id == id and _lab._layer == effect.layers.size() - 1, "add " + id)
	while effect.layers.size() > 0:
		await _press("REMOVE")
	for id: String in ["glow", "sparks", "ring"]:
		_lab._ask_atom(effect, id)
		await _press("ADD")
	var names := func() -> Array: return effect.layers.map(func(l: CompositeLayerResource) -> String: return l.atom.atom_id)

	# The timeline: a bar changes the delay, a row changes the order.
	var bar: Rect2 = _lab._timeline._bar(1)
	await _drag(bar.get_center(), bar.get_center() + Vector2(100.0, 0.0))
	_expect(effect.layers[1].delay > 0.0 and names.call() == ["glow", "sparks", "ring"], "drag of a bar: delay %.2f" % effect.layers[1].delay)
	_expect(is_equal_approx(_lab._timeline.rows[1].delay, effect.layers[1].delay) and _lab._layer == 1, "the timeline shows it")
	await _drag(Vector2(10.0, 27.0), Vector2(10.0, 62.0))
	_expect(names.call() == ["sparks", "ring", "glow"] and _lab._layer == 2, "drag of a row: %s" % [names.call()])

	await _press("COPY LAYER")
	_expect(names.call() == ["sparks", "ring", "glow", "glow"] and _lab._layer == 3, "copy")
	await _press("REMOVE")
	_expect(names.call() == ["sparks", "ring", "glow"], "remove")

	# A color above 1 from the sliders, and its reset.
	var layer := effect.layers[2]
	var swatch: ColorField = _lab._editor.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b is ColorField)[0]
	var alpha := swatch.color.a
	swatch.pressed.emit()
	for i in 3:
		swatch._sliders[i].value = HDR[i]
	_expect(layer.override.value(&"color", null) == Color(HDR, alpha), "sliders: %s" % layer.override.value(&"color", null))
	swatch._sliders[3].value = HDR.a
	swatch.get_popup().hide()
	_expect(not is_equal_approx(layer.atom.get(&"color").r, HDR.r), "the atom keeps its color")
	await _settle()


func _save_and_look(effect: EffectResource) -> void:
	var path := Files.path_of(ID)
	var layer := effect.layers[2]
	await _press("SAVE")
	_expect(not _files.unsaved() and FileAccess.file_exists(path), "saved")
	var file: EffectResource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	_expect(file.layers[2].override.value(&"color", null) == HDR and file.description == "a check", "a color above 1 is in the file")

	# Another program writes the file. No edit here: it comes in, into the same object.
	_write(path, "a check", "from outside")
	_files.look(true)
	_expect(effect.description == "from outside" and ContentRegistry.get_composite(ID) == effect and _files.conflicts.is_empty(), "changed file is read")
	# With an edit here: SAVE leaves the file alone.
	effect.description = "mine"
	_lab._apply(effect)
	_write(path, "from outside", "again outside")
	await _press("SAVE")
	_expect(_files.conflicts.has(path) and FileAccess.get_file_as_string(path).contains("again outside") and _files.unsaved(), "conflict: not written")
	await _press("KEEP MINE")
	await _press("SAVE")
	_expect(FileAccess.get_file_as_string(path).contains("\"mine\"") and not _files.unsaved(), "KEEP MINE, then SAVE")
	effect.description = "lost"
	_lab._apply(effect)
	_write(path, "\"mine\"", "\"theirs\"")
	_lab._save()
	await get_tree().process_frame
	await _press("LOAD THE FILE")
	_expect(effect.description == "theirs" and not _files.unsaved() and _files.conflicts.is_empty(), "LOAD THE FILE")

	layer = effect.layers[2]
	layer.delay = 9.0
	_lab._apply(effect)
	await _press("RESET")
	_expect(effect.layers[2].delay == 0.0 and not _files.unsaved(), "RESET")


func _copies(effect: EffectResource) -> void:
	effect.layers[0].delay = 3.0
	_lab._apply(effect)
	await _press("SAVE AS COPY")
	_field("NewId").text = COPY
	await _press("SAVE", true)
	var copy := ContentRegistry.get_composite(COPY)
	_expect(_lab._open == COPY and copy.layers[0].delay == 3.0 and FileAccess.file_exists(Files.path_of(COPY)), "the copy has the edits")
	_expect(effect.layers[0].delay != 3.0 and not _files.unsaved(), "the first one is as its file")
	copy.layers[2].override.set(&"color", Color.RED)
	_expect(effect.layers[2].override.value(&"color", null) == HDR, "own overrides")
	# A new file from another program, and one that goes away.
	_lab._show("")
	_remove(COPY)
	_files.look(true)
	_expect(not ContentRegistry.effect_composites.has(COPY), "a removed file leaves the list")


func _delete() -> void:
	_lab._show("")
	_lab._select("muzzle_autocannon")
	await _press("DELETE")
	var text := "".join(_lab._dialog.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
	_expect(text.contains(_files.users("muzzle_autocannon")[0]), "DELETE names the users")
	await _press("DELETE", true)
	_expect(not ContentRegistry.effect_composites.has("muzzle_autocannon") and _files.unsaved(), "deleted")
	await _press("RESET")
	_expect(ContentRegistry.effect_composites.has("muzzle_autocannon") and not _files.unsaved(), "RESET brings it back")


## Rolls: in their range, the same when held, nothing without random values, and a burst stays together (system-effects.md §4).
func _random() -> void:
	var plain := CompositeLayerResource.new()
	plain.atom = ContentRegistry.get_atom("sparks")
	plain.delay = 0.4
	plain.offset = Vector3(1.0, 2.0, 3.0)
	EffectsService.last_roll = 0
	_expect(EffectsService.roll([plain]) == [{}] and EffectsService.last_roll == 0, "no random values: no roll")
	_expect(EffectsService.layer_values(plain, null, {}) == EffectsService.layer_values(plain), "and the same values")
	var l: CompositeLayerResource = plain.duplicate()
	l.scale = 2.0
	l.chance = 80
	l.delay_random = 0.3
	l.scale_random = 0.5
	l.lifetime_random = 0.1
	l.offset_random = 6.0
	l.count_random = 4
	l.speed_random = 5.0
	var glow: CompositeLayerResource = l.duplicate()   # one burst with l, another atom
	glow.atom = ContentRegistry.get_atom("glow")
	var twin: CompositeLayerResource = l.duplicate()   # the same atom: it rolls alone
	var layers := [plain, l, glow, twin]
	_expect(EffectsService.bursts(layers) == PackedInt32Array([0, 1, 1, 3]), "bursts: %s" % EffectsService.bursts(layers))
	var base := EffectsService.layer_values(l)
	var least := {}
	var most := {}
	var skipped := 0
	const N := 2000
	for n in N:
		var rolls := EffectsService.roll(layers)
		var r := rolls[1]
		skipped += int(r.skip)
		_expect_once(rolls[0].is_empty(), "a layer without random values next to one with them")
		_expect_once(r.offset == rolls[2].offset and r.delay == rolls[2].delay and r.scale == rolls[2].scale and r.skip == rolls[2].skip, "a burst rolls together")
		_expect_once(r.offset != rolls[3].offset, "a copy rolls alone")
		_expect_once(r.offset.y == l.offset.y, "Y stays")
		var v := EffectsService.layer_values(l, null, r)
		_expect_once(v[&"particle_max"] == base[&"particle_count"] + 4 and is_equal_approx(v[&"speed_max"] - v[&"speed_min"], base[&"speed_max"] - base[&"speed_min"]), "room, speeds together")
		var got := {"delay": r.delay - l.delay, "scale": v[&"scale"] - 2.0, "life": v[&"lifetime"] - base[&"lifetime"], "count": v[&"particle_count"] - base[&"particle_count"],
				"speed": v[&"speed_max"] - base[&"speed_max"], "away": r.offset.distance_to(l.offset)}
		for k: String in got:
			least[k] = minf(least.get(k, INF), got[k])
			most[k] = maxf(most.get(k, -INF), got[k])
	for want: Array in [["delay", 0.3, -1], ["scale", 0.5, -1], ["life", 0.1, -1], ["count", 4.0, -1], ["speed", 5.0, -1], ["away", 6.0, 0]]:
		var k: String = want[0]
		_expect(most[k] <= want[1] + 0.001 and most[k] > want[1] * 0.9 and least[k] >= want[1] * want[2] - 0.001 and least[k] < want[1] * (0.1 if want[2] == 0 else -0.9),
				"%s: %.3f to %.3f" % [k, least[k], most[k]])
	_expect(absf(float(skipped) / N - 0.2) < 0.05, "chance 80: %d of %d skipped" % [skipped, N])
	# A value that would go below its least one.
	l.delay_random = 5.0
	l.count_random = 1000
	l.lifetime_random = 50.0
	l.speed_random = 1000.0
	l.scale_random = 50.0
	for n in 200:
		var r := EffectsService.roll([l])[0]
		var v := EffectsService.layer_values(l, null, r)
		_expect_once(r.delay >= 0.0 and v[&"particle_count"] >= 1 and v[&"lifetime"] > 0.0 and v[&"speed_min"] >= 0.0 and v[&"scale"] > 0.0, "never below the least value")

	EffectsService.held_roll = EffectsService.last_roll
	var held := EffectsService.roll(layers)
	_expect(held == EffectsService.roll(layers) and held[1].has(&"seed"), "a held roll repeats, with its particles")
	EffectsService.held_roll = 0
	_expect(EffectsService.roll(layers) != held, "then each play differs again")

	# What the nodes get.
	var node: ParticleAtomNode = plain.atom.make_node()
	add_child(node)
	l = layers[3]
	l.spin = true
	EffectsService.forget_values()
	var rolled := EffectsService.roll([l])[0]
	EffectsService.play_layer(node, l, Vector3.ZERO, Vector3.FORWARD, null, false, rolled)
	var values := EffectsService.layer_values(l, null, rolled)
	_expect(node.global_position.is_equal_approx(rolled.offset * Vector3(1, 0, 1)) and node.amount == values[&"particle_max"]
			and roundi(node.amount_ratio * node.amount) == values[&"particle_count"] and is_equal_approx(node.lifetime, values[&"lifetime"])
			and node.process_material.angle_max == 360.0 and not node.use_fixed_seed, "the node plays the roll")
	EffectsService.play_layer(node, plain, Vector3.ZERO, Vector3.FORWARD, null, false)
	_expect(node.amount == base[&"particle_count"] and node.amount_ratio == 1.0 and node.process_material.angle_max == 0.0
			and node.global_position.is_equal_approx(Vector3(1, 0, 3)), "and the next play without one as before")
	node.free()

	# Content: only the secondary bursts of three deaths; glow, flame and light of one burst stay together.
	var with_random: Array = ContentRegistry.effect_composites.keys().filter(func(id: String) -> bool:
		return ContentRegistry.get_composite(id).layers.any(func(c: CompositeLayerResource) -> bool: return c.is_random()))
	with_random.sort()
	print("[EffectsLabCheck] composites with random values: ", with_random)
	for id: String in ["death_explosion_large", "death_explosion_medium", "death_emp"]:
		var own := ContentRegistry.get_composite(id).layers
		var rolls := EffectsService.roll(own)
		for i in own.size():
			for k in i:
				if own[i].delay > 0.1 and own[i].delay == own[k].delay:
					_expect(rolls[i].offset == rolls[k].offset and rolls[i].delay == rolls[k].delay, "%s: layers %d and %d are one burst" % [id, k + 1, i + 1])


## The fields of the layer panel, the timeline, the circle and HOLD ROLL.
func _random_ui() -> void:
	_lab._show("death_explosion_large", 9)
	var layer := ContentRegistry.get_composite("death_explosion_large").layers[9]
	var before := layer.offset_random
	_expect(_lab._stage._ring.visible and _lab._timeline.rows[9].range == layer.delay_random, "circle and delay range")
	_expect(_box("chance %").size() == 1 and _box("delay s").size() == 2 and _box("life s").size() == 2 and _box("count").is_empty() and _box("spin").is_empty(), "± only where the glow has the value")
	var chance: SpinBox = _box("chance %")[0]
	chance.value = 60
	_expect(layer.chance == 60 and _lab._timeline.rows[9].chance == 60 and _border(chance) == UITokens.ACCENT_DIM, "chance: accent border when set")
	_expect(_text_color(chance) == UITokens.TEXT_PRIMARY, "bright text")
	(chance.get_parent().get_parent().get_child(-1).get_child(0) as Button).pressed.emit()
	_expect(layer.chance == 100 and _border(chance) == UITokens.BORDER and chance.value == 100 and _text_color(chance) == UITokens.TEXT_PRIMARY, "x: the default, plain border, bright text")
	(_box("life s")[1] as SpinBox).value = 0.05
	_expect(is_equal_approx(layer.lifetime_random, 0.05), "± of the life")
	await _press("HOLD ROLL")
	var held := EffectsService.held_roll
	_lab._stage.play()
	_lab._stage.play()
	_expect(held != 0 and EffectsService.last_roll == held and _lab._roll_text.text.contains("held"), "HOLD ROLL")
	await _settle()
	_expect(EffectsService.held_roll == held, "an edit keeps it")
	await _press("HOLD ROLL")
	_expect(EffectsService.held_roll == 0, "HOLD ROLL off")
	await _press("RESET")
	_expect(ContentRegistry.get_composite("death_explosion_large").layers[9].offset_random == before and not _files.unsaved(), "RESET")
	_lab._show("explosion_medium", 3)   # debris
	_expect(_box("count").size() == 2 and _box("speed min").size() == 1 and _box("speed max").size() == 2 and _box("spin").size() == 1, "± of particles")
	_lab._show("explosion_medium", 1)   # flame: a round material
	_expect(_box("spin").is_empty() and not _lab._stage._ring.visible, "no spin for a round particle, no circle without a range")
	_lab._show("body_plasma")
	_expect(_box("chance %").is_empty() and _box("scale").size() == 1, "no roll for a drawn layer")


## The fields on the row with this title.
func _box(title: String) -> Array:
	for l: Label in _lab._editor.find_children("*", "Label", true, false):
		if l.text == title and l.get_parent() is HBoxContainer:
			return l.get_parent().find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return c is SpinBox or c is CheckBox)
	return []


static func _border(field: SpinBox) -> Color:
	return (field.get_line_edit().get_theme_stylebox("normal") as StyleBoxFlat).border_color


static func _text_color(field: SpinBox) -> Color:
	return field.get_line_edit().get_theme_color("font_color")


## Each composite plays still and on a shot. The shot of the lab uses the slot that shows the composite.
func _shots() -> void:
	for want: Array in [["body_shell", "coast", "body"], ["trail_ballistic", "coast", "trail"], ["trail_missile_exhaust", "thrust", "trail"],
			["beam_laser", "instant", "beam"], ["arc_solar_flare", "arc", "trail"], ["body_flare", "arc", "body"], ["explosion", "thrust", "trail"]]:
		_lab._stage.open(want[0])
		var p: ProjectileDefinition = _lab._stage.shot()
		_expect(_lab._stage.moving == (want[0] != "explosion") and p.movement == want[1] and p.get(want[2]).id == want[0]
				and p.get(want[2]).values().is_empty(), "shot of %s: %s" % [want[0], p.movement])
	for id: String in ContentRegistry.effect_composites:
		_lab._stage.open(id)
		for on in [false, true]:
			_lab._stage.moving = on
			_lab._stage.play()
			for i in 5:
				await get_tree().physics_frame
		_expect(not Stage.SHOT in _files.users(id), "the shot is no user")
	_lab._stage.stop()


# ─── Helpers ─────────────────────────────────────────────────────────────────

func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		print("[EffectsLabCheck] FAIL: ", what)


## For a loop: each text fails one time.
func _expect_once(ok: bool, what: String) -> void:
	if not ok and not _told.has(what):
		_told[what] = true
		_expect(false, what)


func _settle() -> void:
	await get_tree().create_timer(0.7).timeout


## The first button with this text; `last`: the last one (in a dialog over the screen).
func _press(caption: String, last := false) -> void:
	var found: Array = _lab.find_children("*", "Button", true, false).filter(func(b: Button) -> bool:
		return (b.text == caption or b.tooltip_text == caption) and not b.is_queued_for_deletion() and not (_lab._dialog != null and caption == "ADD" and not _lab._dialog.is_ancestor_of(b)))
	_expect(not found.is_empty(), "button " + caption)
	if not found.is_empty():
		(found[-1 if last else 0] as Button).pressed.emit()
	for i in 3:
		await get_tree().process_frame


func _field(title: String) -> LineEdit:
	return _lab._dialog.find_child(title, true, false)


func _drag(from: Vector2, to: Vector2) -> void:
	for at: Array in [[from, true], [to, null], [to, false]]:
		var event: InputEvent = InputEventMouseMotion.new() if at[1] == null else InputEventMouseButton.new()
		event.position = at[0]
		if event is InputEventMouseButton:
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = at[1]
		_lab._timeline._gui_input(event)
	for i in 3:
		await get_tree().process_frame


func _write(path: String, old: String, new: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	_expect(text.contains(old), "text in the file: " + old)
	FileAccess.open(path, FileAccess.WRITE).store_string(text.replace(old, new))


func _remove(id: String) -> void:
	var path := Files.path_of(id)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if DirAccess.dir_exists_absolute(path.get_base_dir()):
		DirAccess.remove_absolute(path.get_base_dir())


func _clean() -> void:
	_remove(ID)
	_remove(COPY)


func _contents() -> Dictionary:
	var out := {}
	for path: String in Files._paths():
		out[path] = FileAccess.get_md5(path)
	return out
