extends VBoxContainer

## Settings controls of the weapon lab: one control per exported property, built from get_property_list()
## (the method of test/AsteroidLab.gd), also for sub-resources, lists and dictionaries.

## A value changed by a control. The controls stay; `shape_changed` says that other fields must show.
signal edited
signal shape_changed

const LABEL_W := 130.0
const ARROW_MARGIN := 10.0
const BOX_PAD := 6.0
const SKIP: Array[String] = ["id", "name", "resource_local_to_scene", "resource_name", "resource_path", "script"]


func add_object(parent: VBoxContainer, obj: Object) -> void:
	var box := parent
	for p: Dictionary in obj.get_property_list():
		var usage: int = p.usage
		if usage & PROPERTY_USAGE_GROUP:
			if p.name != "Resource":
				box = section(parent, p.name) if p.name != "" else parent
			continue
		if not (usage & PROPERTY_USAGE_EDITOR) or not (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or p.name in SKIP:
			continue
		var key: String = p.name
		var v: Variant = obj.get(key)
		var set_it := func(value: Variant) -> void:
			obj.set(key, value)
			edited.emit()
		match int(p.type):
			TYPE_OBJECT:
				if v is Resource and v.get_script() != null:
					# A group with the same name already is the box of this resource.
					var same := box.get_parent().get_child(0) is Button \
							and (box.get_parent().get_child(0) as Button).text.to_lower() == key.capitalize().to_lower()
					add_object(box if same else section(box, key), v)
			TYPE_ARRAY:
				var items: Array = v
				for i in items.size():
					if items[i] is Resource:
						add_object(section(box, "%s %d" % [key, i]), items[i])
					elif items[i] is Dictionary and items[i].has("amount"):   # a weapon module change
						var item: Dictionary = items[i]
						_value(box, "%s %s" % [item.get("operation", ""), item.get("value", "")], item["amount"],
								func(value: Variant) -> void:
									item["amount"] = value
									shape_changed.emit())
			TYPE_DICTIONARY:
				var dict: Dictionary = v
				for k: Variant in dict:
					if dict[k] is float or dict[k] is int:
						_value(box, "%s %s" % [key, k], dict[k], func(value: Variant) -> void:
							dict[k] = value
							edited.emit())
			_:
				if p.hint == PROPERTY_HINT_ENUM and int(p.type) == TYPE_STRING:
					var names: PackedStringArray = String(p.hint_string).split(",")
					option(box, key, Array(names), maxi(names.find(v), 0), func(i: int) -> void:
						set_it.call(names[i])
						if key in ["kind", "condition"]:   # other fields show
							edited.emit())
				else:
					_value(box, key, v, set_it, p.hint_string if p.hint == PROPERTY_HINT_RANGE else "")


## A boxed, foldable block. The arrow on the right shows what a click does: down opens, up closes.
func section(parent: VBoxContainer, title: String, open := true) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UITokens.panel_style()
	style.set_content_margin_all(BOX_PAD)
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	var head := Button.new()
	head.text = title.capitalize()
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.focus_mode = Control.FOCUS_NONE
	UITokens.style_button(head)
	var arrow := Label.new()
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	arrow.offset_right = -ARROW_MARGIN
	UITokens.apply_font_data(arrow, UITokens.SIZE_DATA_SMALL)
	head.add_child(arrow)
	var body := VBoxContainer.new()
	body.visible = open
	var label := func() -> void: arrow.text = "▲" if body.visible else "▼"
	label.call()
	head.pressed.connect(func() -> void:
		body.visible = not body.visible
		label.call())
	box.add_child(head)
	box.add_child(body)
	panel.add_child(box)
	parent.add_child(panel)
	return body


func button(parent: Control, text: String, pressed: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	UITokens.style_button(b)
	b.pressed.connect(pressed)
	parent.add_child(b)


func option(parent: VBoxContainer, title: String, items: Array, selected: int, chosen: Callable) -> void:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.clip_text = true
	UITokens.style_button(ob)
	UITokens.style_menu(ob.get_popup())
	for item: String in items:
		ob.add_item(item)
	ob.select(selected)
	ob.item_selected.connect(chosen)
	_row(parent, title).add_child(ob)


func _value(parent: VBoxContainer, title: String, v: Variant, apply: Callable, range_hint := "") -> void:
	match typeof(v):
		TYPE_BOOL:
			var cb := CheckBox.new()
			cb.button_pressed = v
			cb.focus_mode = Control.FOCUS_NONE
			cb.toggled.connect(apply)
			_row(parent, title).add_child(cb)
		TYPE_COLOR:
			var cp := ColorPickerButton.new()
			cp.color = v
			cp.custom_minimum_size.x = 80.0
			cp.focus_mode = Control.FOCUS_NONE
			cp.color_changed.connect(apply)
			_row(parent, title).add_child(cp)
		TYPE_INT, TYPE_FLOAT:
			var is_int := typeof(v) == TYPE_INT
			var sb := SpinBox.new()
			var parts := range_hint.split(",")
			sb.step = 1.0 if is_int else 0.01
			sb.min_value = float(parts[0]) if parts.size() >= 2 else -1.0e6
			sb.max_value = float(parts[1]) if parts.size() >= 2 else 1.0e6
			sb.value = v
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			UITokens.style_field(sb.get_line_edit())
			sb.value_changed.connect(func(n: float) -> void: apply.call(int(n) if is_int else n))
			_row(parent, title).add_child(sb)
		TYPE_STRING:
			var edit := LineEdit.new()
			edit.text = v
			edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			UITokens.style_field(edit)
			edit.text_submitted.connect(apply)
			_row(parent, title).add_child(edit)


func _row(parent: VBoxContainer, title: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = title
	l.tooltip_text = title
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.custom_minimum_size.x = LABEL_W
	l.clip_text = true
	UITokens.apply_font_data(l, UITokens.SIZE_DATA_SMALL)
	h.add_child(l)
	parent.add_child(h)
	return h
