extends "res://test/WeaponLabEffects.gd"

## Effect slots, triggers and results of one projectile in the Projectiles tab of the weapon lab (system-weapon_lab.md §10, §12).
## The conditions, kinds and fields come from ProjectileTrigger and ProjectileResult.

## Text values that are an id of a registry category -> [category, text of the choice without an id, its value].
const LISTS := {
	"surface": ["surfaces", "any", "any"], "damage_type": ["damage_types", "none", ""], "projectile": ["projectiles", "none", ""],
}


func build() -> void:
	for c in get_children():
		c.free()
	_shown.clear()
	if _projectile == null:
		return
	var box := _ui.section(self, "Effects of this projectile")
	for place in slots():
		if place.holder == _projectile:
			_slot_fields(_ui.section(box, place.title), place)
	box = _ui.section(self, "Triggers")
	var note := _ui.text(box, "", UITokens.STATUS_WARNING)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_live(func() -> void:
		note.text = "\n".join(_projectile.errors())
		note.visible = note.text != "")
	_ui.text(box, "A trigger for one surface replaces the ones for any surface there.", UITokens.TEXT_MUTED).autowrap_mode = \
			TextServer.AUTOWRAP_WORD_SMART
	for i in _projectile.triggers.size():
		_trigger(box, i)
	_ui.button(box, "ADD TRIGGER", func() -> void:
		_projectile.triggers.append(ProjectileTrigger.new())
		_reshaped())


func _trigger(parent: VBoxContainer, i: int) -> void:
	var t := _projectile.triggers[i]
	var box := _ui.section(parent, "%d  %s" % [i + 1, Panel_.title_of(t)])
	_fields(box, t, "condition")
	for n in t.results.size():
		var r := t.results[n]
		var body := _ui.section(box, "%d  %s" % [n + 1, r.kind])
		_fields(body, r, "kind")
		if r.kind == "effect":
			_slot_fields(body, {"title": "trigger %d, result %d" % [i + 1, n + 1], "holder": r, "field": "effect"})
		elif r.kind == "attach":
			_cable(body, r)
		_ui.button(body, "REMOVE RESULT", func() -> void:
			t.results.remove_at(n)
			_reshaped())
	var h := HBoxContainer.new()
	box.add_child(h)
	_ui.button(h, "ADD RESULT", func() -> void:
		t.results.append(ProjectileResult.new())
		_reshaped()).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui.button(h, "REMOVE TRIGGER", func() -> void:
		_projectile.triggers.remove_at(i)
		_reshaped()).size_flags_horizontal = Control.SIZE_EXPAND_FILL


## The plain values of a trigger or a result that count for its `shape` (condition or kind).
func _fields(box: VBoxContainer, obj: Resource, shape: String) -> void:
	for p: Dictionary in obj.get_property_list():
		var key: String = p.name
		if not (p.usage & PROPERTY_USAGE_EDITOR and p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or p.type in [TYPE_OBJECT, TYPE_ARRAY]:
			continue
		var title := key.replace("_", " ")
		if LISTS.has(key):
			var ids: Array = ContentRegistry.get_all_ids(LISTS[key][0])
			ids.sort()
			var texts: Array = [LISTS[key][1]] + ids
			ids.push_front(LISTS[key][2])
			if not obj.get(key) in ids:   # an unknown id in the file: show it, errors() names it
				ids.append(obj.get(key))
				texts.append(obj.get(key))
			_ui.option(box, title, texts, ids.find(obj.get(key)), func(i: int) -> void:
				obj.set(key, ids[i])
				_reshaped())
			continue
		_ui.value(box, title, obj.get(key), func(v: Variant) -> void:
			obj.set(key, v)
			if key == shape:
				_clean(obj)
				_reshaped()
			else:
				_edited(_projectile)
				_show_all(), p)


## Values that do not count now go back to their default. A trigger that needs a value gets one.
static func _clean(obj: Resource) -> void:
	var fresh: Resource = obj.get_script().new()
	for p: Dictionary in obj.get_property_list():
		if p.usage == PROPERTY_USAGE_STORAGE:   # _validate_property hides it
			obj.set(p.name, fresh.get(p.name))
		elif p.name == "value" and obj.get("value") <= 0.0:
			obj.set("value", 1.0)


func _cable(box: VBoxContainer, r: ProjectileResult) -> void:
	_ui.value(box, "cable", r.cable != null, func(on: bool) -> void:
		r.cable = CableData.new() if on else null
		_reshaped())
	if r.cable != null:
		_ui.add_object(_ui.section(box, "cable values"), r.cable, _projectile)


## Other controls must show.
func _reshaped() -> void:
	_edited(_projectile)
	build.call_deferred()
