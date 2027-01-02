extends VBoxContainer

## Rows for effect values, shared by the Projectiles tab of the weapon lab (WeaponLabProjectile.gd, system-weapon_lab.md §10) and
## the layer panel of the effects lab (EffectsLabEditor.gd). It has the slots of a projectile; a value edit only shows the new values.

## Open the composite drawer for the place `title`. `first`: its row for no composite. `chosen` gets the id.
signal pick_composite(title: String, current: String, first: String, chosen: Callable)
## Open this composite in the effects lab.
signal open_effect(id: String)

const Panel_ := preload("res://test/WeaponLabPanel.gd")
const Files := preload("res://test/WeaponLabFiles.gd")
## The order of the most used atom values.
const MAIN: Array[StringName] = [&"core_color", &"rim_color", &"color", &"length", &"width", &"lifetime", &"start_size", &"end_size", &"brightness", &"particle_count", &"speed_min",
		&"speed_max", &"strength"]
const NONE := "none"
const DEFAULT := "default"

var _ui: Panel_
var _projectile: ProjectileDefinition
var _files: Files
var _shown: Array[Callable] = []   # one per value row: shows its present state again


func setup(ui: Panel_, files: Files) -> void:
	_ui = ui
	_files = files
	add_theme_constant_override("separation", UITokens.SPACE_SM)


func open(p: ProjectileDefinition) -> void:
	_projectile = p
	build()


## Makes all rows; for the scripts that extend this one.
func build() -> void:
	pass


## The effect slots of this projectile itself: {title, holder, field}. No holder: it has no such slot.
func slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"title": "muzzle flash", "holder": _projectile, "field": "muzzle_flash"}]
	var beam := _projectile.movement == "instant"
	var modelled := _projectile.movement == "thrust" and _projectile.model != ""
	out.append({"title": "body", "holder": null if beam or modelled else _projectile, "field": "body"})
	out.append({"title": "trail", "holder": null if beam else _projectile, "field": "trail"})
	out.append({"title": "beam", "holder": _projectile if beam else null, "field": "beam"})
	return out


static func _slot_of(place: Dictionary) -> EffectSlot:
	return place.holder.get(place.field) if place.holder != null else null


## Composite that plays there now, "" for none.
func _effect_of(place: Dictionary) -> String:
	var slot := _slot_of(place)
	if slot != null and slot.id != "":
		return slot.id
	if place.field != "effect" or place.holder == null:
		return ""
	return ContentRegistry.default_effect(_projectile, _trigger_of(place.holder), "")


func _trigger_of(result: ProjectileResult) -> ProjectileTrigger:
	for t in _projectile.triggers:
		if result in t.results:
			return t
	return null


static func _names(users: PackedStringArray) -> String:
	return ", ".join(users.slice(0, 6)) + (" and %d more" % (users.size() - 6) if users.size() > 6 else "")


# ─── Slot ────────────────────────────────────────────────────────────────────

func _slot_fields(box: VBoxContainer, place: Dictionary) -> void:
	var first := DEFAULT if place.field == "effect" else NONE
	var slot := _slot_of(place)
	var id := slot.id if slot != null else ""
	var line := _ui.row(box, "effect")
	var pick := _ui.button(line, (id if id != "" else first) + "  >", func() -> void:
		pick_composite.emit(place.title, id, first, func(chosen: String) -> void:
			_own_slot(place).id = chosen
			_ui.edited.emit(_projectile)
			build.call_deferred()))
	pick.custom_minimum_size.x = _ui.field_w
	pick.clip_text = true
	pick.tooltip_text = id
	UITokens.apply_font_data(pick, UITokens.SIZE_DATA)
	var suffix := HBoxContainer.new()
	suffix.custom_minimum_size.x = Panel_.SUFFIX_W
	line.add_child(suffix)
	# Off: no options. A beam is still drawn with no composite, so it keeps them.
	if _effect_of(place) == "" and place.field != "beam":
		return
	if ContentRegistry.effect_composites.has(_effect_of(place)):
		_ui.icon_button(suffix, UITokens.ICON_OPEN, "OPEN IN EFFECTS LAB", func() -> void: open_effect.emit(_effect_of(place)))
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
	return layer.atom.has_node()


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


# ─── Rows ────────────────────────────────────────────────────────

static func _below(layer: CompositeLayerResource, f: StringName) -> Array:
	return [layer.override.value(f, null), "effect"] if layer.override != null and layer.override.has(f) else [layer.atom.get(f), "atom"]


static func _info(atom: Resource, f: StringName) -> Dictionary:
	for p: Dictionary in atom.get_property_list():
		if p.name == f:
			return p
	return {}


func _edited(file: Resource) -> void:
	EffectsService.forget_values()   # the rows and the timeline read them now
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
	var set_value := _ui.value_in(line, v, func(n: Variant) -> void:
		apply.call(n)
		after.call(), info)
	var field: Control = line.get_child(-1)
	var tag: Button = null
	if own != "":
		tag = _ui.button(line, "", func() -> void:
			reset.call()
			after.call())
		tag.custom_minimum_size.x = Panel_.SUFFIX_W
		tag.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tag.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag.add_theme_constant_override("icon_max_width", UITokens.ICON_PX)
		UITokens.apply_font_data(tag, UITokens.SIZE_DATA_SMALL)
		for state: String in ["normal", "disabled"]:
			tag.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var show_it := func() -> void:
		var at: Array = now.call()
		set_value.call(at[0])
		if tag == null:
			return
		var mine: bool = at[1] == own
		tag.text = String(at[1])
		tag.icon = UITokens.ICON_RESET if mine else null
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
