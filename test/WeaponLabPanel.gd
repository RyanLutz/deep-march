extends VBoxContainer

## Controls of the weapon lab and the effects lab (system-weapon_lab.md §9): one per exported property, built from get_property_list()
## (the method of test/AsteroidLab.gd), also for sub-resources, lists and dictionaries.

const LifeField := preload("res://test/WeaponLabLifeField.gd")
const ColorField := preload("res://test/WeaponLabColor.gd")

## A value of `file` (the resource with its own file) changed. The controls stay; `shape_changed`: other fields must show.
signal edited(file: Resource)
signal shape_changed

const EFFECT_MATERIALS := "res://content/effects/materials/"
const SKIP: Array[String] = ["id", "name", "resource_local_to_scene", "resource_name", "resource_path", "script"]
## Export groups that start closed.
const CLOSED: Array[String] = ["Identity", "Ship Fit", "Supply", "Cost", "Output", "Modules", "Kill target", "Automatic run", "Arc", "Guidance",
		"Defense", "Ammunition and Cost", "Effects"]

## The last column of a row in an effect slot: the source of a value, or an icon button.
const SUFFIX_W := 96.0

## Width of the inputs.
var field_w := 136.0
var _fold: Dictionary = {}   # section title -> open, kept when the panel is built again


## `skip`: values that have their own controls elsewhere.
func add_object(parent: VBoxContainer, obj: Object, file: Resource = null, skip: Array[String] = []) -> void:
	if file == null:
		file = obj as Resource
	var box := parent
	for p: Dictionary in obj.get_property_list():
		var usage: int = p.usage
		if usage & PROPERTY_USAGE_GROUP:
			if p.name != "Resource":
				box = section(parent, p.name, not p.name in CLOSED) if p.name != "" else parent
			continue
		if not (usage & PROPERTY_USAGE_EDITOR) or not (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or p.name in SKIP or p.name in skip:
			continue
		var key: String = p.name
		var v: Variant = obj.get(key)
		var set_it := func(value: Variant) -> void:
			obj.set(key, value)
			edited.emit(file)
		var ids := _ids_for(obj, key)
		if not ids.is_empty():
			option(box, key, ids, ids.find(String(v)), func(i: int) -> void:
				set_it.call(ids[i])
				shape_changed.emit())
			continue
		match int(p.type):
			TYPE_OBJECT:
				if v is Resource and v.get_script() != null and not v is EffectOverride:   # effects: WeaponLabProjectile
					# A group with the same name already is the box of this resource.
					var same: bool = box != parent and box.get_meta(&"title", "").to_lower() == key.replace("_", " ")
					add_object(box if same else section(box, key), v, file)
			TYPE_ARRAY:
				var items: Array = v
				for i in items.size():
					if items[i] is Resource:
						add_object(section(box, _name_of(items[i], "%s %d" % [key, i])), items[i], file)
					elif items[i] is Dictionary and items[i].has("amount"):   # a weapon module change
						var item: Dictionary = items[i]
						value(box, "%s %s" % [item.get("operation", ""), item.get("value", "")], item["amount"],
								func(n: Variant) -> void:
									item["amount"] = n
									edited.emit(file)
									shape_changed.emit())
			TYPE_DICTIONARY:
				var dict: Dictionary = v
				for k: Variant in dict:
					if dict[k] is float or dict[k] is int:
						value(box, "%s %s" % [key, k], dict[k], func(n: Variant) -> void:
							dict[k] = n
							edited.emit(file))
			_:
				value(box, key, v, set_it if not key in ["ammo_type", "model", "test_data"] else func(n: Variant) -> void:   # notes and lists read it
					set_it.call(n)
					shape_changed.emit(), p)
	# A group without a field here (an effect slot): no empty box.
	for c in parent.get_children():
		var body: VBoxContainer = c.get_meta(&"body") if c.has_meta(&"body") else null
		if body != null and body.get_child_count() == 0 and not body.has_meta(&"fill"):
			c.queue_free()


## The choices of a weapon value that is an id.
static func _ids_for(obj: Object, key: String) -> Array:
	var out: Array = []
	if obj is WeaponDefinition:
		match key:
			"type": out = ContentRegistry.weapon_types.keys()
			"size": return (load("res://data/hardpoint_sizes.tres") as HardpointSizeConfig).mount_diameters.keys().map(func(n: Variant) -> String: return String(n))
			"default_projectile": out = ContentRegistry.projectiles.keys()
	out.sort()
	return out


static func title_of(t: ProjectileTrigger) -> String:
	match t.condition:
		"impact": return "on impact (%s)" % t.surface
		"time", "distance": return "after %s" % t.condition
		"interval": return "at each interval"
		"proximity": return "near an object"
	return "when " + t.condition


static func _name_of(item: Resource, fallback: String) -> String:
	var own: Variant = item.get("name")
	return own if own is String and own != "" else fallback


## A boxed, foldable block. The icon on the right shows what a click does: expand_more opens, expand_less closes.
## `fill` builds the contents at the first opening.
## `remove`: the entry can be deleted; its delete button is in the header, named `remove_name`.
func section(parent: VBoxContainer, title: String, open := true, fill := Callable(), remove := Callable(), remove_name := "") -> VBoxContainer:
	var path := "%s/%s" % [parent.get_meta(&"path", ""), title]
	open = _fold.get(path, open)
	var panel := PanelContainer.new()
	var style := UITokens.panel_style()
	style.set_content_margin_all(UITokens.SPACE_SM)
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UITokens.SPACE_XS)
	var head := Button.new()
	# A title with an id in it ("1  sparks") shows the id as it is.
	head.text = title if title.contains(" ") else title.left(1).to_upper() + title.substr(1).replace("_", " ")
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.clip_text = true
	head.focus_mode = Control.FOCUS_NONE
	UITokens.style_button(head)
	for state: String in ["normal", "pressed", "hover"]:
		head.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	head.add_theme_color_override("font_color", UITokens.TEXT_MUTED)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", UITokens.SPACE_2XS)
	line.add_child(head)
	if remove.is_valid():
		icon_button(line, UITokens.ICON_DELETE, remove_name, remove, true)
	var arrow := icon_button(line, UITokens.ICON_EXPAND_MORE, "", func() -> void: head.pressed.emit())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", UITokens.SPACE_XS)
	body.set_meta(&"path", path)
	body.set_meta(&"title", title)
	if fill.is_valid():
		body.set_meta(&"fill", fill)
	var show_it := func(on: bool) -> void:
		if on and body.has_meta(&"fill"):
			var build: Callable = body.get_meta(&"fill")
			body.remove_meta(&"fill")
			build.call(body)
		body.visible = on
		arrow.icon = UITokens.ICON_EXPAND_LESS if on else UITokens.ICON_EXPAND_MORE
	head.pressed.connect(func() -> void:
		_fold[path] = not body.visible
		show_it.call(not body.visible))
	box.add_child(line)
	box.add_child(body)
	panel.add_child(box)
	panel.set_meta(&"body", body)
	parent.add_child(panel)
	show_it.call(open)
	return body


## `late`: call `pressed` after the click is done (it frees the button).
func button(parent: Control, caption: String, pressed: Callable, late := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.focus_mode = Control.FOCUS_NONE
	UITokens.style_button(b)
	b.pressed.connect(pressed, CONNECT_DEFERRED if late else 0)
	parent.add_child(b)
	return b


## A small tertiary button with only an icon; `tip` names it.
func icon_button(parent: Control, icon: Texture2D, tip: String, pressed: Callable, late := false) -> Button:
	var b := Button.new()
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UITokens.style_icon_button(b, icon)
	b.pressed.connect(pressed, CONNECT_DEFERRED if late else 0)
	parent.add_child(b)
	return b


func text(parent: Control, caption: String, color: Color, size := UITokens.SIZE_DATA_SMALL) -> Label:
	var l := Label.new()
	l.text = caption
	UITokens.apply_font_data(l, size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


## A boxed note in the warning colour.
func warning(parent: Control, caption: String) -> void:
	var panel := PanelContainer.new()
	var style := UITokens.panel_style()
	style.border_color = UITokens.STATUS_WARNING
	style.set_content_margin_all(UITokens.SPACE_XS)
	panel.add_theme_stylebox_override("panel", style)
	text(panel, caption, UITokens.STATUS_WARNING).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(panel)


func option(parent: VBoxContainer, title: String, items: Array, selected: int, chosen: Callable) -> OptionButton:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.clip_text = true
	ob.fit_to_longest_item = false
	UITokens.style_button(ob)
	UITokens.style_menu(ob.get_popup())
	UITokens.apply_font_data(ob, UITokens.SIZE_DATA)
	ob.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	for item: String in items:
		ob.add_item(item)
	ob.select(selected)
	ob.item_selected.connect(chosen)
	_field(row(parent, title), ob)
	return ob


## One value with its control. Returns a function that shows another value in it (no `apply`), or an empty one.
## `info`: the property entry (hint, hint_string, type); needed for a list, a curve and a gradient.
func value(parent: VBoxContainer, title: String, v: Variant, apply: Callable, info := {}) -> Callable:
	return value_in(row(parent, title), v, apply, info)


func value_in(line: HBoxContainer, v: Variant, apply: Callable, info := {}) -> Callable:
	var hint: String = info.get("hint_string", "")
	if info.get("hint", 0) == PROPERTY_HINT_ENUM and v is String:
		var names := hint.split(",")
		var ob := OptionButton.new()
		ob.focus_mode = Control.FOCUS_NONE
		ob.clip_text = true
		ob.fit_to_longest_item = false
		UITokens.style_button(ob)
		UITokens.style_menu(ob.get_popup())
		UITokens.apply_font_data(ob, UITokens.SIZE_DATA)
		for n in names:
			ob.add_item(n)
		ob.select(maxi(names.find(v), 0))
		ob.item_selected.connect(func(i: int) -> void: apply.call(names[i]))
		_field(line, ob)
		return func(n: Variant) -> void: ob.select(maxi(names.find(n), 0))
	if hint.contains("Material"):
		return _material(line, v, apply)
	if info.get("type", 0) == TYPE_OBJECT:
		var life := LifeField.new()
		life.is_gradient = hint == "Gradient"
		life.show_value(v)
		life.changed.connect(apply)
		_field(line, life)
		return life.show_value
	match typeof(v):
		TYPE_BOOL:
			var cb := CheckBox.new()
			cb.button_pressed = v
			cb.focus_mode = Control.FOCUS_NONE
			UITokens.style_button(cb)   # the box of the other fields: the empty check mark is dark
			cb.add_theme_color_override("checkbox_checked_color", UITokens.ACCENT)
			var show_it := func(on: bool) -> void:   # in words: an empty box reads as disabled
				cb.set_pressed_no_signal(on)
				cb.text = "on" if on else "off"
			show_it.call(v)
			cb.toggled.connect(func(on: bool) -> void:
				show_it.call(on)
				apply.call(on))
			_field(line, cb)
			return show_it
		TYPE_COLOR:
			var cp := ColorField.new()
			cp.color = v
			cp.color_changed.connect(apply)
			_field(line, cp)
			return func(n: Color) -> void: cp.color = n
		TYPE_INT, TYPE_FLOAT:
			var is_int := typeof(v) == TYPE_INT
			var limits := hint.split(",") if info.get("hint", 0) == PROPERTY_HINT_RANGE else PackedStringArray()
			return _number(line, v, is_int, limits, func(n: float) -> void: apply.call(int(n) if is_int else n), field_w)
		TYPE_VECTOR3:
			var now := [v]
			var parts: Array[Callable] = []
			for axis in 3:
				parts.append(_number(line, v[axis], false, [], func(n: float) -> void:
					var out: Vector3 = now[0]
					out[axis] = n
					now[0] = out
					apply.call(out), (field_w - 2.0 * UITokens.SPACE_XS) / 3.0))
			return func(n: Vector3) -> void:
				now[0] = n
				for axis in 3:
					parts[axis].call(n[axis])
		TYPE_STRING:
			var edit := LineEdit.new()
			edit.text = v
			UITokens.style_field(edit)
			edit.text_submitted.connect(apply)
			edit.focus_exited.connect(func() -> void:
				if edit.text != edit.get_meta(&"shown", v):
					apply.call(edit.text)
				edit.set_meta(&"shown", edit.text))
			_field(line, edit)
			return func(n: String) -> void: edit.text = n
	return Callable()


## Pick list of the shared effect materials, and first the present one when it is not a shared file.
func _material(line: HBoxContainer, v: Material, apply: Callable) -> Callable:
	var items: Array[Material] = []
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.clip_text = true
	ob.fit_to_longest_item = false
	UITokens.style_button(ob)
	UITokens.style_menu(ob.get_popup())
	UITokens.apply_font_data(ob, UITokens.SIZE_DATA)
	var add := func(m: Material, title: String) -> void:
		items.append(m)
		ob.add_item(title)
	for file in ResourceLoader.list_directory(EFFECT_MATERIALS):
		add.call(load(EFFECT_MATERIALS + file), file.get_basename())
	var show_it := func(m: Material) -> void:
		if not items.has(m):
			add.call(m, "built-in" if m == null else "own")
		ob.select(items.find(m))
	show_it.call(v)
	ob.item_selected.connect(func(i: int) -> void: apply.call(items[i]))
	_field(line, ob)
	return show_it


func _number(line: HBoxContainer, v: float, is_int: bool, limits: PackedStringArray, apply: Callable, width: float) -> Callable:
	var sb := SpinBox.new()
	sb.step = 1.0 if is_int else 0.001
	sb.custom_arrow_step = 1.0 if is_int else 0.1
	sb.min_value = float(limits[0]) if limits.size() >= 2 else -1.0e6
	sb.max_value = float(limits[1]) if limits.size() >= 2 else 1.0e6
	sb.allow_greater = true   # a value from a file shows as it is
	sb.allow_lesser = true
	sb.value = v
	UITokens.style_number(sb)
	sb.value_changed.connect(apply)
	_field(line, sb, width)
	return func(n: float) -> void: sb.set_value_no_signal(n)


func _field(line: HBoxContainer, c: Control, width := field_w) -> void:
	c.custom_minimum_size.x = width
	c.size_flags_horizontal = Control.SIZE_SHRINK_END
	line.add_child(c)


func row(parent: VBoxContainer, title: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UITokens.SPACE_XS)
	var l := text(h, title, UITokens.TEXT_SECONDARY, UITokens.SIZE_DATA)
	l.tooltip_text = title
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	parent.add_child(h)
	return h
