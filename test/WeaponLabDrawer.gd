extends PanelContainer

## Weapon picker of the weapon lab: search, tier and type filters, one row for each weapon, by size.

signal picked(id: String)

const ALL := "all"

var _search: LineEdit
var _tier: OptionButton
var _type: OptionButton
var _list: VBoxContainer
var _current := ""


func _ready() -> void:
	add_theme_stylebox_override("panel", UITokens.panel_style(true))
	var box := VBoxContainer.new()
	add_child(box)
	_search = LineEdit.new()
	_search.placeholder_text = "search name, id or size"
	UITokens.style_field(_search)
	_search.text_changed.connect(func(_t: String) -> void: _fill())
	box.add_child(_search)
	var tiers := {}
	var types := {}
	for w: WeaponDefinition in ContentRegistry.weapons.values():
		tiers[w.tier] = true
		types[String(w.type)] = true
	_tier = _filter(box, "tier", tiers.keys())
	_type = _filter(box, "type", types.keys())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UITokens.style_scroll(scroll)
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	hide()


func open(current: String) -> void:
	_current = current
	_fill()
	show()
	_search.grab_focus()


func _filter(parent: Control, title: String, values: Array) -> OptionButton:
	values.sort()
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	UITokens.style_button(ob)
	UITokens.style_menu(ob.get_popup())
	ob.add_item("%s: %s" % [title, ALL])
	ob.set_item_metadata(0, ALL)
	for v: Variant in values:
		ob.add_item("%s: %s" % [title, v])
		ob.set_item_metadata(ob.item_count - 1, str(v))
	ob.item_selected.connect(func(_i: int) -> void: _fill())
	parent.add_child(ob)
	return ob


func _fill() -> void:
	for c in _list.get_children():
		c.free()
	var sizes: Array = (load("res://data/hardpoint_sizes.tres") as HardpointSizeConfig).mount_diameters.keys()
	var found: Array = []
	var needle := _search.text.strip_edges().to_lower()
	for id: String in ContentRegistry.weapons:
		var w := ContentRegistry.get_weapon(id)
		if _tier.get_selected_metadata() not in [ALL, str(w.tier)] or _type.get_selected_metadata() not in [ALL, String(w.type)]:
			continue
		if needle != "" and not ("%s %s %s" % [id, w.display_name, w.size]).to_lower().contains(needle):
			continue
		found.append([sizes.find(String(w.size)), String(w.type), id])
	found.sort()
	for f: Array in found:
		var id: String = f[2]
		var w := ContentRegistry.get_weapon(id)
		var b := Button.new()
		b.text = "%s  %s  T%d" % [w.size, w.display_name, w.tier]
		b.tooltip_text = id
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		UITokens.style_button(b, id == _current)
		b.pressed.connect(func() -> void:
			hide()
			picked.emit(id))
		_list.add_child(b)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		hide()
