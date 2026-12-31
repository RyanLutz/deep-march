extends VBoxContainer

## Effects tab of the weapon lab (system-weapon_lab.md §10): the effects of one projectile, with the values of its slots,
## the layers of the effect and the atoms. A value edit only shows the new values; another slot, effect or attractor
## builds the tab again. It also edits a composite on its own, without a projectile (§11).

## Open the composite drawer for the place `title`. `first`: its row for no composite. `chosen` gets the id.
signal pick_composite(title: String, current: String, first: String, chosen: Callable)

const Panel_ := preload("res://test/WeaponLabPanel.gd")
const Files := preload("res://test/WeaponLabFiles.gd")
const Player := preload("res://test/WeaponLabPlayer.gd")
const Manage := preload("res://test/WeaponLabManage.gd")
## Atom values that show at once; the rest is under "more values".
const MAIN: Array[StringName] = [&"core_color", &"rim_color", &"color", &"length", &"width", &"lifetime", &"start_size", &"end_size", &"brightness", &"particle_count", &"speed_min",
		&"speed_max", &"strength"]
const ATOM_ONLY: Array[StringName] = [&"max_copies", &"face_camera", &"light_type"]
## Values without a job: a sustained atom that is not a particle has no life.
const LIFE_ONLY: Array[StringName] = [&"lifetime", &"end_size", &"size_over_life", &"color_over_life", &"brightness_over_life"]
## What a beam reads (BeamRenderer).
const BEAM: Array[StringName] = [&"color", &"start_size", &"strength", &"ripples", &"ripple_speed"]
const NONE := "none"
const DEFAULT := "default"
const TAG_W := 72.0
const ROW_FIELD_W := 104.0   # a value with its source on the right
const SLOT_FIELD_W := 160.0

var _ui: Panel_
var _projectile: ProjectileDefinition
var _selected := 0
var _files: Files
var _player: Player
var _shown: Array[Callable] = []   # one per value row, bar and mark: shows its present state again


func setup(ui: Panel_, files: Files, player: Player) -> void:
	_ui = ui
	_files = files
	_player = player
	add_theme_constant_override("separation", UITokens.SPACE_SM)
	set_meta(&"path", "effects")


func open(p: ProjectileDefinition, selected: int) -> void:
	_selected = selected
	_projectile = p
	build()


## The places of this projectile that play an effect: {title, holder, field, surface, triggers}. No holder: nothing to edit.
func slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"title": "muzzle flash", "holder": _projectile, "field": "muzzle_flash"}]
	var beam := _projectile.movement == "instant"
	var modelled := _projectile.movement == "thrust" and _projectile.model != ""
	out.append({"title": "body", "holder": null if beam or modelled else _projectile, "field": "body"})
	out.append({"title": "trail", "holder": null if beam else _projectile, "field": "trail"})
	out.append({"title": "beam", "holder": _projectile if beam else null, "field": "beam"})
	for s: String in ContentRegistry.get_all_ids("surfaces"):
		out.append({"title": "impact: " + s, "holder": _projectile.impact_result("effect", s), "field": "effect", "surface": s})
	for t in _projectile.triggers:
		for r in t.results:
			if t.condition != "impact" and r.kind == "effect":
				out.append({"title": Panel_.title_of(t), "holder": r, "field": "effect"})
	return out


static func _slot_of(place: Dictionary) -> EffectSlot:
	return place.holder.get(place.field) if place.holder != null else null


## Composite that plays there now, "" for none.
func _effect_of(place: Dictionary) -> String:
	if place.has("composite"):
		return place.composite
	var slot := _slot_of(place)
	if slot != null and slot.id != "":
		return slot.id
	if place.field != "effect" or place.holder == null:
		return ""
	return ContentRegistry.default_effect(_projectile, _trigger_of(place.holder), place.get("surface", ""))


func _trigger_of(result: ProjectileResult) -> ProjectileTrigger:
	for t in _projectile.triggers:
		if result in t.results:
			return t
	return null


func select(i: int) -> void:
	_selected = i
	build()


func build() -> void:
	for c in get_children():
		c.free()
	_shown.clear()
	if not ContentRegistry.effect_composites.has(_player.composite):
		_player.composite = ""
	_ui.button(self, "ALL COMPOSITES  >", func() -> void: pick_composite.emit("", _player.composite, "", open_composite))
	if _player.composite != "":
		_ui.button(self, "<  BACK TO PROJECTILE", open_composite.bind(""), true)
		_composite(ContentRegistry.get_composite(_player.composite))
		return
	if _projectile == null:
		return
	var places := slots()
	_selected = mini(_selected, places.size() - 1)
	var list := _ui.section(self, "Effects of this projectile")
	for i in places.size():
		_slot_row(list, places[i], i)
	var place := places[_selected]
	if place.holder == null:
		return
	_slot_fields(_ui.section(self, "Override on this projectile"), place)
	var effect := ContentRegistry.get_composite(_effect_of(place))
	if effect == null:
		return
	_timeline(effect, place)


func _timeline(effect: EffectResource, place: Dictionary) -> void:
	var box := _ui.section(self, "Timeline of " + effect.effect_id)
	var users := _files.users(effect.effect_id)
	if not users.is_empty():
		_ui.warning(box, "Used by %d: %s" % [users.size(), _names(users)])
	for i in effect.layers.size():
		_layer(box, effect, i, place)
	var atoms := _atom_ids()
	var first := maxi(atoms.find("glow"), 0)   # a sustained atom first (beam) would make the effect run on
	var chosen := [atoms[first]]
	_ui.option(box, "new layer", atoms, first, func(i: int) -> void: chosen[0] = atoms[i])
	_ui.button(box, "ADD LAYER", func() -> void:
		var layer := CompositeLayerResource.new()
		layer.atom = ContentRegistry.get_atom(chosen[0])
		effect.layers.append(layer)
		_rebuilt(effect))


static func _atom_ids() -> Array:
	var ids: Array = ContentRegistry.effect_atoms.keys()
	ids.sort()
	return ids


static func _names(users: PackedStringArray) -> String:
	return ", ".join(users.slice(0, 6)) + (" and %d more" % (users.size() - 6) if users.size() > 6 else "")


## The layers changed: other rows must show.
func _rebuilt(effect: EffectResource) -> void:
	_edited(effect)
	build.call_deferred()


# ─── One composite without a projectile (§11) ────────────────────────────────

## "": back to the projectile.
func open_composite(id: String) -> void:
	_player.stop()
	_player.loop = false
	_player.composite = id
	build()


func _composite(effect: EffectResource) -> void:
	if effect.layers.any(func(l: CompositeLayerResource) -> bool: return not l.atom.has_node()):
		_ui.warning(self, "PLAY does not show a body or a streak: a shot draws them. Pick this composite for a projectile and fire.")
	var box := _ui.section(self, "Play")
	var h := HBoxContainer.new()
	box.add_child(h)
	for caption: String in ["PLAY", "STOP"]:
		_ui.button(h, caption, _player.play if caption == "PLAY" else func() -> void:
			_player.stop()
			if _player.loop:
				_player.loop = false
				build.call_deferred()).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui.value(box, "loop", _player.loop, func(on: bool) -> void: _player.loop = on)
	_ui.option(box, "at", Player.PLACES, Player.PLACES.find(_player.place), func(i: int) -> void: _player.place = Player.PLACES[i])
	_ui.option(box, "direction", Player.DIRECTIONS, Player.DIRECTIONS.find(_player.direction), func(i: int) -> void:
		_player.direction = Player.DIRECTIONS[i])
	_manage(_ui.section(self, "New, duplicate, delete", false), effect)
	_timeline(effect, {"title": effect.effect_id, "holder": null, "field": "", "composite": effect.effect_id})


func _manage(box: VBoxContainer, effect: EffectResource) -> void:
	var manage := Manage.new()
	box.add_child(manage)
	manage.setup(_ui, _files, Files.COMPOSITE, effect.effect_id)
	manage.changed.connect(func(id: String, made: Resource) -> void:
		if made != null:
			_player.composite = id
			_rebuilt(made)
		else:
			open_composite.call_deferred("")
			_edited(null))


func _slot_row(parent: VBoxContainer, place: Dictionary, i: int) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	UITokens.style_button(b, i == _selected)
	if i != _selected:
		b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	b.disabled = place.holder == null
	if b.disabled:
		b.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	b.pressed.connect(select.bind(i), CONNECT_DEFERRED)
	b.custom_minimum_size.y = UITokens.SPACE_XL
	parent.add_child(b)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = UITokens.SPACE_XS
	h.offset_right = -UITokens.SPACE_XS
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var effect := _effect_of(place)
	var slot := _slot_of(place)
	var key := UITokens.ACCENT if i == _selected else UITokens.TEXT_SECONDARY if effect != "" else UITokens.TEXT_MUTED
	_ui.text(h, place.title, key).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui.text(h, effect if effect != "" else NONE, UITokens.TEXT_PRIMARY if effect != "" else UITokens.TEXT_MUTED)
	if effect != "" and (slot == null or slot.id == ""):
		_ui.text(h, "default", UITokens.TEXT_SECONDARY)


# ─── Slot ────────────────────────────────────────────────────────────────────

func _slot_fields(box: VBoxContainer, place: Dictionary) -> void:
	if place.has("surface"):
		var shared := ContentRegistry.get_all_ids("surfaces").filter(func(s: String) -> bool: return _projectile.impact_result("effect", s) == place.holder)
		if shared.size() > 1:
			_ui.warning(box, "One trigger: these values are for %s." % ", ".join(shared))
	var first := DEFAULT if place.field == "effect" else NONE
	var slot := _slot_of(place)
	var id := slot.id if slot != null else ""
	var pick := _ui.button(_ui.row(box, "effect"), (id if id != "" else first) + "  >", func() -> void:
		pick_composite.emit(place.title, id, first, func(chosen: String) -> void:
			_own_slot(place).id = chosen
			_ui.edited.emit(_projectile)
			build.call_deferred()))
	pick.custom_minimum_size.x = SLOT_FIELD_W
	pick.clip_text = true
	pick.tooltip_text = id
	UITokens.apply_font_data(pick, UITokens.SIZE_DATA)
	var effect := ContentRegistry.get_composite(_effect_of(place))
	if effect != null and not effect.layers.any(func(l: CompositeLayerResource) -> bool: return _shows(effect, l, place)):
		var kind := _drawn_kind(place)
		_ui.warning(box, "%s shows nothing here: it has no %s layer." % [effect.effect_id,
				"working" if kind == null else "body" if kind == BodyAtomResource else "streak"])
	for f in _slot_names(place):
		var base := func() -> Array: return _below_slot(place, f)
		_row(box, f, base.call()[0], func() -> Array:
			var s := _slot_of(place)
			return [s.value(f, null), "projectile"] if s != null and s.has(f) else base.call(),
			func(v: Variant) -> void:
				_own_slot(place).set(f, v)
				_ui.edited.emit(_projectile),
			"projectile", func() -> void:
				_slot_of(place).clear(f)
				_ui.edited.emit(_projectile))


## The values of a slot that do something in this place.
func _slot_names(place: Dictionary) -> Array[StringName]:
	if place.field == "beam":
		return BeamSlot.BEAM_FIELDS.keys()
	var kind := _drawn_kind(place)
	if kind == null:
		return [&"color", &"scale", &"brightness", &"sustained"] if place.field == "muzzle_flash" else [&"color", &"scale"]
	var out := _drawn_names(kind.new(), place)
	if &"length" in out:
		out.append(&"scale")
	return out


## Values of a body or a streak that show, in the order of MAIN. The band of an arc has its size from the arc data.
func _drawn_names(atom: AtomResource, place: Dictionary) -> Array[StringName]:
	var arc: bool = place.field == "body" and _projectile.movement == "arc"
	return MAIN.filter(func(f: StringName) -> bool: return atom.values().has(f) and not (arc and f in [&"length", &"width"]))


## The kind of atom that the projectile code draws in this place, or null: atom nodes play there.
func _drawn_kind(place: Dictionary) -> GDScript:
	if place.field == "body":
		return BodyAtomResource
	return StreakAtomResource if place.field == "trail" and _projectile.movement == "coast" else null


func _shows(effect: EffectResource, layer: CompositeLayerResource, place: Dictionary) -> bool:
	var kind := _drawn_kind(place)
	if kind != null:
		return layer == EffectsService.drawn_layer(effect, kind)
	return place.has("composite") or layer.atom.has_node()


func _own_slot(place: Dictionary) -> EffectSlot:
	if _slot_of(place) == null:
		place.holder.set(place.field, BeamSlot.new() if place.field == "beam" else EffectSlot.new())
	return _slot_of(place)


## [value, source] when the slot does not override it: the first layer that has the value.
func _below_slot(place: Dictionary, f: StringName) -> Array:
	if place.field == "beam" and BeamRenderer.DEFAULTS.has(f):
		return [BeamRenderer.DEFAULTS[f], "default"]
	var effect := ContentRegistry.get_composite(_effect_of(place))
	if f == &"sustained":
		return [false, "default"]
	for layer in effect.layers if effect != null else []:
		if _shows(effect, layer, place) and layer.atom.values().has(f) and not layer.atom is DistortionAtomResource:
			return _below(layer, f)
	return [Color.WHITE if EffectSlot.SLOT_FIELDS[f] == TYPE_COLOR else 1.0, "default"]


# ─── Layers and atoms ────────────────────────────────────────────────────────

static func _below(layer: CompositeLayerResource, f: StringName) -> Array:
	return [layer.override.value(f, null), "effect"] if layer.override != null and layer.override.has(f) else [layer.atom.get(f), "atom"]


## The values of the atom that do something in this place.
func _working(layer: CompositeLayerResource, place: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	if not layer.atom.has_node():
		return _drawn_names(layer.atom, place)
	var idle := not layer.atom is ParticleAtomResource and _is_sustained(layer, _slot_of(place))
	for f: StringName in layer.atom.values():
		if not (idle and f in LIFE_ONLY) and (place.field != "beam" or f in BEAM):
			out.append(f)
	return out


static func _is_sustained(layer: CompositeLayerResource, slot: EffectSlot) -> bool:
	return EffectsService.layer_values(layer, slot).get(&"sustained", false)


## One layer: its atom and its timing always show; the other values are in the fold "Tuning".
func _layer(parent: VBoxContainer, effect: EffectResource, i: int, place: Dictionary) -> void:
	var layer := effect.layers[i]
	var atom := layer.atom
	var slot := _slot_of(place)
	var drawn: bool = place.field == "beam" or not atom.has_node()   # not by the atom node: no delay, place or attractor
	var panel := PanelContainer.new()
	var style := UITokens.panel_style()
	style.set_content_margin_all(UITokens.SPACE_SM)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UITokens.SPACE_XS)
	box.set_meta(&"path", "%s/%d %s" % [parent.get_meta(&"path"), i + 1, atom.atom_id])
	panel.add_child(box)
	_bar(box, effect, i, place)
	_layer_tools(box, effect, i)
	if not _shows(effect, layer, place):
		_ui.text(box, "not used here", UITokens.STATUS_WARNING)
		return
	var plain := func(target: Resource, f: StringName, title: String, holder: VBoxContainer) -> void:
		_ui.value(holder, title, target.get(f), func(v: Variant) -> void:
			target.set(f, v)
			_edited(effect)
			_show_all())
	if not drawn:
		plain.call(layer, &"delay", "delay s", box)
		if _is_sustained(layer, slot):
			plain.call(layer, &"stop_at", "stop after s", box)
		plain.call(layer, &"offset", "offset m", box)
	plain.call(layer, &"scale", "scale", box)
	var tuning := _ui.section(box, "Tuning", false, func(body: VBoxContainer) -> void:
		_tuning(body, effect, layer, place, drawn, plain))
	var mark := _ui.text(tuning.get_parent().get_child(0), "", UITokens.ACCENT)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mark.offset_right = -UITokens.SPACE_XL
	_live(func() -> void:
		var n := _changes(layer)
		mark.text = "%d changed" % n if n > 0 else "")


## Atom, order, copy and removal of one layer.
func _layer_tools(box: VBoxContainer, effect: EffectResource, i: int) -> void:
	var layer := effect.layers[i]
	var h := HBoxContainer.new()
	box.add_child(h)
	var move := func(to: int) -> void:
		effect.layers.remove_at(i)
		effect.layers.insert(to, layer)
		_rebuilt(effect)
	_ui.button(h, "UP", move.bind(i - 1)).disabled = i == 0
	_ui.button(h, "DOWN", move.bind(i + 1)).disabled = i == effect.layers.size() - 1
	_ui.button(h, "COPY", func() -> void:
		effect.layers.insert(i + 1, Files.copy_layer(layer))
		_rebuilt(effect))
	_ui.button(h, "REMOVE", func() -> void:
		effect.layers.remove_at(i)
		_rebuilt(effect))
	for b: Button in h.get_children():
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UITokens.apply_font_data(b, UITokens.SIZE_DATA_SMALL)
	var atoms := _atom_ids()
	_ui.option(box, "atom", atoms, atoms.find(layer.atom.atom_id), func(n: int) -> void:
		Files.set_atom(layer, ContentRegistry.get_atom(atoms[n]))
		_rebuilt(effect))


## Values that this layer sets: its overrides and its attractor.
static func _changes(layer: CompositeLayerResource) -> int:
	return (layer.override.values().size() if layer.override != null else 0) + (1 if layer.attractor != null else 0)


func _tuning(box: VBoxContainer, effect: EffectResource, layer: CompositeLayerResource, place: Dictionary, drawn: bool, plain: Callable) -> void:
	var atom := layer.atom
	var slot := _slot_of(place)
	var users := ContentRegistry.effect_composites.values().filter(func(e: EffectResource) -> bool:
		return e.layers.any(func(l: CompositeLayerResource) -> bool: return l.atom == atom)).size()
	if users > 1:
		_ui.warning(box, "Shared atom: used by %d effects" % users)
	var names := _working(layer, place)
	for f: StringName in MAIN:
		if f in names:
			_layer_row(box, effect, layer, f, slot)
	if names.any(func(f: StringName) -> bool: return not f in MAIN):
		_ui.section(box, "more values", false, func(more: VBoxContainer) -> void:
			for f: StringName in names:
				if not f in MAIN:
					_layer_row(more, effect, layer, f, slot))
	if atom is ParticleAtomResource and not drawn:
		_ui.value(box, "attractor", layer.attractor != null, func(on: bool) -> void:
			layer.attractor = EffectAttractor.new() if on else null
			_edited(effect)
			build.call_deferred())
		if layer.attractor != null:
			var pull := _ui.section(box, "attractor")
			for f: StringName in [&"strength", &"radius", &"falloff", &"offset"]:
				plain.call(layer.attractor, f, String(f), pull)
	_ui.section(box, "atom values", false, func(body: VBoxContainer) -> void:
		_ui.warning(body, "These values are the base of %s." % ("%d effects" % users if users > 1 else "this effect"))
		for f: StringName in names + ATOM_ONLY:
			if f in atom and (atom.has_node() or f in names) and not (f == &"face_camera" and atom.get(&"material") != null):
				_row(body, f, atom.get(f), func() -> Array: return [atom.get(f), ""], func(v: Variant) -> void:
					atom.set(f, v)
					_edited(atom), "", Callable(), _info(atom, f)))


# ─── Timeline ────────────────────────────────────────────────────────────────

## Seconds from the start of the effect: when the layer starts, and when its last light is gone. INF: until stop.
func _span(layer: CompositeLayerResource, place: Dictionary) -> Vector2:
	var v := EffectsService.layer_values(layer, _slot_of(place))
	if place.field == "beam" or not layer.atom.has_node():
		return Vector2(0.0, INF)
	var tail: float = v[&"lifetime"] if layer.atom is ParticleAtomResource else 0.0
	if v[&"sustained"]:
		return Vector2(layer.delay, layer.delay + layer.stop_at + tail if layer.stop_at > 0.0 else INF)
	return Vector2(layer.delay, layer.delay + float(v[&"lifetime"]) + tail * (1.0 - clampf(v.get(&"burst", 1.0), 0.0, 1.0)))


## Length of the time axis: the last end or start of a layer.
func _length(effect: EffectResource, place: Dictionary) -> float:
	var out := 0.0
	for layer in effect.layers:
		var span := _span(layer, place)
		out = maxf(out, span.y if is_finite(span.y) else span.x)
	return out if out > 0.0 else 1.0


## The name of the atom, its times, and a bar on the time axis that all layers share.
func _bar(box: VBoxContainer, effect: EffectResource, i: int, place: Dictionary) -> void:
	var layer := effect.layers[i]
	var line := HBoxContainer.new()
	box.add_child(line)
	_ui.text(line, "%d  %s" % [i + 1, layer.atom.atom_id], UITokens.TEXT_PRIMARY, UITokens.SIZE_DATA).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var times := _ui.text(line, "", UITokens.TEXT_SECONDARY)
	var bar := Control.new()
	bar.custom_minimum_size.y = UITokens.SPACE_MD
	bar.draw.connect(func() -> void:
		var span := _span(layer, place)
		var length := _length(effect, place)
		var from := span.x / length * bar.size.x
		var to := minf(span.y / length, 1.0) * bar.size.x
		bar.draw_rect(Rect2(Vector2.ZERO, bar.size), UITokens.FILL_SUBTLE)
		bar.draw_rect(Rect2(from, 0.0, maxf(to - from, UITokens.SPACE_2XS), bar.size.y),
				UITokens.ACCENT if is_finite(span.y) else UITokens.ACCENT_DIM))
	box.add_child(bar)
	_live(func() -> void:
		var span := _span(layer, place)
		times.text = "%.2f to %.2f s" % [span.x, span.y] if is_finite(span.y) else "%.2f s until stop" % span.x
		bar.queue_redraw())


func _layer_row(box: VBoxContainer, effect: EffectResource, layer: CompositeLayerResource, f: StringName, slot: EffectSlot) -> void:
	_row(box, f, _below(layer, f)[0], func() -> Array:
		if slot != null and slot.has(f) and not layer.atom is DistortionAtomResource:
			return [slot.value(f, null), "projectile"]
		return _below(layer, f),
		func(v: Variant) -> void:
			if layer.override == null:
				layer.override = EffectOverride.new()
			layer.override.set(f, v)
			_edited(effect),
		"effect", func() -> void:
			layer.override.clear(f)
			_edited(effect), _info(layer.atom, f))


static func _info(atom: AtomResource, f: StringName) -> Dictionary:
	for p: Dictionary in atom.get_property_list():
		if p.name == f:
			return p
	return {}


func _edited(file: Resource) -> void:
	EffectsService.forget_values()   # the timeline reads them now
	_ui.edited.emit(file)


## One value: its control and, on the right, where it comes from. `now` gives [value, source]. A click on the source
## calls `reset` when the source is `own`; a value from a level above is read-only.
func _row(box: VBoxContainer, title: String, v: Variant, now: Callable, apply: Callable, own: String, reset: Callable,
		info := {}) -> void:
	var line := _ui.row(box, title.replace("_", " ").replace("color", "colour"))
	var after := func() -> void:
		_show_all()
		if title == "sustained":   # other values work now
			build.call_deferred()
	var vector := v is Vector3 and own != ""   # three fields: on a line below the title
	if vector:
		line = _ui.row(box, "")
	var width := _ui.field_w
	if own != "":
		_ui.field_w = ROW_FIELD_W
	var set_value := _ui.value_in(line, v, func(n: Variant) -> void:
		apply.call(n)
		after.call(), info)
	_ui.field_w = width
	var field: Control = line.get_child(-1)
	var tag: Button = null
	if own != "":
		tag = _ui.button(line, "", func() -> void:
			reset.call()
			after.call())
		tag.custom_minimum_size.x = TAG_W if not vector else 0.0
		UITokens.apply_font_data(tag, UITokens.SIZE_DATA_SMALL)
		for state: String in ["normal", "disabled"]:
			tag.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var show_it := func() -> void:
		var at: Array = now.call()
		set_value.call(at[0])
		if tag == null:
			return
		var mine: bool = at[1] == own
		tag.text = "%s ×" % at[1] if mine else String(at[1])
		tag.disabled = not mine
		tag.tooltip_text = "remove this override" if mine else ""
		var locked: bool = at[1] == "projectile" and not mine
		if field is SpinBox:
			(field as SpinBox).editable = not locked
		elif &"disabled" in field:
			field.set(&"disabled", locked)
	_live(show_it)


## Call `show_it` now and after each edit.
func _live(show_it: Callable) -> void:
	_shown.append(show_it)
	show_it.call()


func _show_all() -> void:
	for f in _shown:
		f.call()
