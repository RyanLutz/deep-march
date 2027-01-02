extends "res://test/WeaponLabEffects.gd"

## Layer panel of the effects lab (system-effects_lab.md §3): the values of one layer. Accent border: set
## here, `x` puts it back. A ± field is a random value per play (system-effects.md §4).

## The layers of the effect changed; `layer` is the one to show now.
signal reshaped(layer: int)

const TIMING: Array[StringName] = [&"lifetime", &"sustained"]
const MOTION: Array[StringName] = [&"particle_count", &"speed_min", &"speed_max", &"spread", &"burst", &"direction", &"gravity",
		&"start_shape", &"start_radius", &"turbulence", &"turbulence_scale", &"follow_source", &"collides", &"bounce", &"ripple_speed"]
## Values that show at once with MAIN; the rest is under "more".
const FIRST: Array[StringName] = [&"color_over_life", &"material", &"spread", &"sustained"]
const TITLES := {&"particle_count": "count", &"lifetime": "life s"}
## Atom value -> the layer value with its ±.
const RANDOM: Dictionary[StringName, StringName] = {&"lifetime": &"lifetime_random", &"particle_count": &"count_random",
		&"speed_max": &"speed_random"}
const ATOM_ONLY: Array[StringName] = [&"max_copies", &"face_camera", &"light_type"]
## Values without a job: a sustained atom that is not a particle has no life.
const LIFE_ONLY: Array[StringName] = [&"lifetime", &"end_size", &"size_over_life", &"color_over_life", &"brightness_over_life"]
## What a beam reads (BeamRenderer).
const BEAM: Array[StringName] = [&"color", &"start_size", &"strength", &"ripples", &"ripple_speed"]
const NO_PLACE := {"field": "", "holder": null}   # a composite on its own: no slot
const SUFFIX_W := 24.0       # the last column of a row: its reset icon
const PAIR_FIELD_W := 80.0   # a value with its ± on the same row
const SIGN_W := 12.0         # the ± between them
const AREA_W := 180.0        # the field column: two pair fields and the ±

var _effect: EffectResource
var _at := 0


func show_layer(effect: EffectResource, i: int) -> void:
	_effect = effect
	_at = clampi(i, 0, maxi(effect.layers.size() - 1, 0))
	build()


func build() -> void:
	for c in get_children():
		c.free()
	_shown.clear()
	set_meta(&"path", "layer")
	if _effect.layers.is_empty():
		_ui.text(self, "No layer yet. ADD ATOM makes one.", UITokens.TEXT_MUTED)
		return
	var layer := _effect.layers[_at]
	var h := HBoxContainer.new()
	add_child(h)
	_ui.text(h, "LAYER %d · %s" % [_at + 1, layer.atom.atom_id], UITokens.TEXT_PRIMARY, UITokens.SIZE_DATA).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui.icon_button(h, UITokens.ICON_COPY, "COPY LAYER", func() -> void:
		_effect.layers.insert(_at + 1, Files.copy_layer(layer))
		_reshape(_at + 1), true)
	_ui.icon_button(h, UITokens.ICON_DELETE, "REMOVE", func() -> void:
		_effect.layers.remove_at(_at)
		_reshape(_at), true)
	_ui.text(self, "green border = set on this layer\nreset icon = back to the default", UITokens.TEXT_MUTED)
	var names := working(_effect, layer)
	var timing := _ui.section(self, "Timing")
	var drawn := is_drawn(_effect, layer)
	if not drawn:
		_line(timing, "chance %", [_own(layer, &"chance")])
		_line(timing, "delay s", [_own(layer, &"delay"), _own(layer, &"delay_random")])
	_line(timing, "scale", [_own(layer, &"scale")] + ([] if drawn else [_own(layer, &"scale_random")]))
	_values(timing, layer, names.filter(func(f: StringName) -> bool: return f == &"lifetime"))
	if not drawn:
		if _is_sustained(layer):
			_line(timing, "stop at s", [_own(layer, &"stop_at")])
		_line(timing, "offset m", [_own(layer, &"offset")])
		_line(timing, "", [_own(layer, &"offset_random")], true)
	_values(timing, layer, names.filter(func(f: StringName) -> bool: return f == &"sustained"))
	if not drawn:
		var mates := _ui.text(timing, "", UITokens.TEXT_PRIMARY)
		mates.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_live(func() -> void:
			mates.text = _burst_text()
			mates.visible = mates.text != "")
	_values(_ui.section(self, "Look"), layer, names.filter(func(f: StringName) -> bool: return not f in TIMING and not f in MOTION))
	var motion := names.filter(func(f: StringName) -> bool: return f in MOTION)
	if not motion.is_empty():
		var box := _ui.section(self, "Motion")
		_values(box, layer, motion.filter(func(f: StringName) -> bool: return f in MAIN))
		if _can_spin(layer):
			_line(box, "spin", [_own(layer, &"spin")])
		_values(box, layer, motion.filter(func(f: StringName) -> bool: return not f in MAIN))
		if layer.atom is ParticleAtomResource:
			_attractor(box, layer)
	if not drawn:
		_ui.text(self, "± = changes on every play\ndashed circle = offset range\nfaded bar = delay range", UITokens.TEXT_MUTED)
	_ui.section(self, "Atom", false, _atom.bind(layer, names))


func _reshape(i: int) -> void:
	_edited(_effect)
	reshaped.emit(clampi(i, 0, maxi(_effect.layers.size() - 1, 0)))


# ─── Rows ────────────────────────────────────────────────────────

## A value of the layer (or its attractor) itself, for _line(). Its default is the one of a new layer.
func _own(target: Resource, f: StringName) -> Dictionary:
	var normal: Variant = target.get_script().new().get(f)
	return {"info": _info(target, f), "now": func() -> Variant: return target.get(f),
		"mine": func() -> bool: return target.get(f) != normal,
		"apply": func(v: Variant) -> void: target.set(f, v),
		"clear": func() -> void: target.set(f, normal)}


## An atom value that the layer can replace, for _line().
func _over(layer: CompositeLayerResource, f: StringName) -> Dictionary:
	return {"info": _info(layer.atom, f), "now": func() -> Variant: return _below(layer, f)[0],
		"mine": func() -> bool: return layer.override != null and layer.override.has(f),
		"apply": func(v: Variant) -> void:
			if layer.override == null:
				layer.override = EffectOverride.new()
			layer.override.set(f, v),
		"clear": func() -> void: layer.override.clear(f)}


## One row: title, the value, a second value with ± before it, and the reset icon. `random`: the only value is a ±.
func _line(box: VBoxContainer, title: String, values: Array, random := false, after := _show_all) -> void:
	var line := _ui.row(box, title)
	(line.get_child(0) as Label).add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	var area := _area(line)
	var end := _suffix(line)
	var back := _ui.icon_button(end, UITokens.ICON_RESET, "back to the default", func() -> void:
		for v: Dictionary in values:
			if v.mine.call():
				v.clear.call()
		_edited(_effect)
		after.call())
	_live(func() -> void:
		var any := values.any(func(v: Dictionary) -> bool: return v.mine.call())
		back.disabled = not any
		back.modulate.a = 1.0 if any else 0.0)
	var width := _ui.field_w
	var pair := values.size() > 1 or random
	_ui.field_w = PAIR_FIELD_W if pair else AREA_W
	if random:   # the ± stands in the second place
		var gap := Control.new()
		gap.custom_minimum_size.x = PAIR_FIELD_W
		area.add_child(gap)
	for i in values.size():
		var v: Dictionary = values[i]
		if i > 0 or random:
			var sign := _ui.text(area, "±", UITokens.ACCENT, UITokens.SIZE_DATA)
			sign.custom_minimum_size.x = SIGN_W
			sign.tooltip_text = "changes by up to this on every play"
			sign.mouse_filter = Control.MOUSE_FILTER_PASS
		var fields := area
		if v.now.call() is Vector3:   # three fields: the field column of the next line
			var below := _ui.row(box, "")
			fields = _area(below)
			_suffix(below)
			_ui.field_w = AREA_W
		var from := fields.get_child_count()
		var set_value := _ui.value_in(fields, v.now.call(), func(n: Variant) -> void:
			v.apply.call(n)
			_edited(_effect)
			after.call(), v.info)
		var controls := fields.get_children().slice(from)
		var shown := [null]
		_live(func() -> void:   # a drag in the timeline changes it too
			set_value.call(v.now.call())
			var mine: bool = v.mine.call()
			if shown[0] != mine:
				shown[0] = mine
				for c: Control in controls:
					_mark(c, mine))
	_ui.field_w = width


## The field column of a row: its controls end at the same place in each row.
static func _area(line: HBoxContainer) -> HBoxContainer:
	var area := HBoxContainer.new()
	area.add_theme_constant_override("separation", UITokens.SPACE_XS)
	area.custom_minimum_size.x = AREA_W
	area.alignment = BoxContainer.ALIGNMENT_END
	line.add_child(area)
	return area


static func _suffix(line: HBoxContainer) -> HBoxContainer:
	var end := HBoxContainer.new()
	end.custom_minimum_size.x = SUFFIX_W
	line.add_child(end)
	return end


static func _mark(field: Control, mine: bool) -> void:
	if &"own" in field:
		field.set(&"own", mine)
		field.queue_redraw()
		return
	if field is SpinBox:
		field = (field as SpinBox).get_line_edit()
	UITokens.mark_field(field, mine)
	for state: String in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		field.add_theme_color_override(state, UITokens.TEXT_PRIMARY)


## Which layers roll with this one.
func _burst_text() -> String:
	if not _effect.layers[_at].is_random():
		return ""
	var first := EffectsService.bursts(_effect.layers)
	var mates: Array = range(first.size()).filter(func(i: int) -> bool: return i != _at and first[i] == first[_at])
	return "" if mates.is_empty() else "one burst with layer %s: same delay and offset, so they roll together" % ", ".join(
			mates.map(func(i: int) -> String: return "%d %s" % [i + 1, _effect.layers[i].atom.atom_id]))


## The soft materials are round and turn to the camera themselves: an angle shows only on the built-in kind.
func _can_spin(layer: CompositeLayerResource) -> bool:
	if not layer.atom is ParticleAtomResource:
		return false
	var material: Material = _below(layer, &"material")[0]
	if material == null:
		return layer.atom.get(&"face_camera")
	return material is BaseMaterial3D and (material as BaseMaterial3D).billboard_mode == BaseMaterial3D.BILLBOARD_PARTICLES


func _values(box: VBoxContainer, layer: CompositeLayerResource, names: Array) -> void:
	var at_once := func(f: StringName) -> bool:
		return f in MAIN or f in FIRST or (layer.override != null and layer.override.has(f))
	names = MAIN.filter(func(f: StringName) -> bool: return f in names) + names.filter(func(f: StringName) -> bool: return not f in MAIN)
	for f: StringName in names:
		if at_once.call(f):
			_value(box, layer, f)
	var rest: Array = names.filter(func(f: StringName) -> bool: return not at_once.call(f))
	if not rest.is_empty():
		_ui.section(box, "more", false, func(more: VBoxContainer) -> void:
			for f: StringName in rest:
				_value(more, layer, f))


func _value(box: VBoxContainer, layer: CompositeLayerResource, f: StringName) -> void:
	var values := [_over(layer, f)]
	if RANDOM.has(f) and not is_drawn(_effect, layer):
		values.append(_own(layer, RANDOM[f]))
	_line(box, TITLES.get(f, String(f).replace("_", " ")), values, false, _after.bind(f))


func _after(f: StringName) -> void:
	_show_all()
	if f in [&"sustained", &"material"]:   # other values work now
		build.call_deferred()


func _attractor(box: VBoxContainer, layer: CompositeLayerResource) -> void:
	_line(box, "attractor", [{"info": {}, "now": func() -> bool: return layer.attractor != null,
		"mine": func() -> bool: return layer.attractor != null,
		"apply": func(on: bool) -> void: layer.attractor = EffectAttractor.new() if on else null,
		"clear": func() -> void: layer.attractor = null}], false, func() -> void: build.call_deferred())
	if layer.attractor != null:
		var pull := _ui.section(box, "attractor values")
		for f: StringName in [&"strength", &"radius", &"falloff", &"offset"]:
			_line(pull, String(f), [_own(layer.attractor, f)])


## Another atom for the layer, and the base values of the atom.
func _atom(box: VBoxContainer, layer: CompositeLayerResource, names: Array) -> void:
	var atom := layer.atom
	var atoms := atom_ids()
	_ui.option(box, "atom", atoms, atoms.find(atom.atom_id), func(n: int) -> void:
		Files.set_atom(layer, ContentRegistry.get_atom(atoms[n]))
		_reshape(_at))
	_suffix(box.get_child(-1))
	var users := ContentRegistry.effect_composites.values().filter(func(e: EffectResource) -> bool:
		return e.layers.any(func(l: CompositeLayerResource) -> bool: return l.atom == atom)).size()
	_ui.warning(box, "These are the defaults of %s: a change is for %s." % [atom.atom_id, "all %d composites with it" % users if users > 1 else "this composite only"])
	for f: StringName in names + ATOM_ONLY:
		if f in atom and (atom.has_node() or f in names) and not (f == &"face_camera" and atom.get(&"material") != null):
			_row(box, f, atom.get(f), func() -> Array: return [atom.get(f), ""], func(v: Variant) -> void:
				atom.set(f, v)
				_edited(atom), "", Callable(), _info(atom, f))
			_suffix(box.get_child(-1))


static func atom_ids() -> Array:
	var ids: Array = ContentRegistry.effect_atoms.keys()
	ids.sort()
	return ids


# ─── What the layers do ──────────────────────────────────────────────────────

static func _is_beam(effect: EffectResource) -> bool:
	return effect.layers.any(func(l: CompositeLayerResource) -> bool: return l.atom.atom_id == "beam")


## Another code than the atom node draws this layer: it has no delay, stop or place.
static func is_drawn(effect: EffectResource, layer: CompositeLayerResource) -> bool:
	return _is_beam(effect) or not layer.atom.has_node()


## The atom values that do something in this layer.
func working(effect: EffectResource, layer: CompositeLayerResource) -> Array[StringName]:
	if not layer.atom.has_node():
		return _drawn_names(layer.atom, NO_PLACE)
	var beam := _is_beam(effect)
	var idle := not layer.atom is ParticleAtomResource and _is_sustained(layer)
	var out: Array[StringName] = []
	for f: StringName in layer.atom.values():
		if f in BEAM if beam else not (idle and f in LIFE_ONLY):
			out.append(f)
	return out


static func _is_sustained(layer: CompositeLayerResource) -> bool:
	return EffectsService.layer_values(layer).get(&"sustained", false)


## Seconds from the start of the effect: when the layer starts, and when its last light is gone. INF: until stop.
static func span(effect: EffectResource, layer: CompositeLayerResource) -> Vector2:
	if is_drawn(effect, layer):
		return Vector2(0.0, INF)
	var v := EffectsService.layer_values(layer)
	var tail: float = v[&"lifetime"] if layer.atom is ParticleAtomResource else 0.0
	if v[&"sustained"]:
		return Vector2(layer.delay, layer.delay + layer.stop_at + tail if layer.stop_at > 0.0 else INF)
	return Vector2(layer.delay, layer.delay + float(v[&"lifetime"]) + tail * (1.0 - clampf(v.get(&"burst", 1.0), 0.0, 1.0)))
