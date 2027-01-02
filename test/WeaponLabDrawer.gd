extends PanelContainer

## Weapon picker of the weapon lab: search, tier, type and hardpoint size filters, one row for each weapon, by size.

signal picked(id: String)

const Files := preload("res://test/WeaponLabFiles.gd")

const ALL := "all"

var _search: LineEdit
var _tier: OptionButton
var _type: OptionButton
var _size: OptionButton
var _list: VBoxContainer
var _current := ""


func _ready() -> void:
	var style := UITokens.panel_style(true)
	style.set_content_margin_all(UITokens.SPACE_MD)
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	add_child(box)
	_search = LineEdit.new()
	_search.placeholder_text = _hint()
	UITokens.style_field(_search)
	_search.text_changed.connect(func(_t: String) -> void: _fill())
	box.add_child(_search)
	var filters := HBoxContainer.new()
	box.add_child(filters)
	_build_filters(filters)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UITokens.style_scroll(scroll)
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 0)
	scroll.add_child(_list)
	hide()


func _hint() -> String:
	return "search name, id or size"


func _build_filters(filters: HBoxContainer) -> void:
	var tiers := {}
	var types := {}
	for w: WeaponDefinition in ContentRegistry.weapons.values():
		tiers[w.tier] = true
		types[String(w.type)] = true
	_tier = _filter(filters, "tier", tiers.keys())
	_type = _filter(filters, "type", types.keys())
	_size = _filter(filters, "size", _sizes().filter(func(n: String) -> bool:
			return ContentRegistry.weapons.values().any(func(w: WeaponDefinition) -> bool: return String(w.size) == n)), false)


## Hardpoint size names, smallest first.
func _sizes() -> Array:
	return (load("res://data/hardpoint_sizes.tres") as HardpointSizeConfig).mount_diameters.keys()


func open(current: String) -> void:
	_current = current
	_fill()
	show()
	_search.grab_focus()


func _filter(parent: Control, title: String, values: Array, sorted := true) -> OptionButton:
	if sorted:
		values.sort()
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.clip_text = true
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	for row: Array in _rows(_search.text.strip_edges().to_lower()):
		# [id, title, tag, detail]; the last two are optional.
		var b := RowCard.list_item(row[1], row[2] if row.size() > 2 else "", row[3] if row.size() > 3 else "", row[0] == _current)
		b.tooltip_text = row[0]
		b.clip_contents = true
		b.pressed.connect(func() -> void:
			hide()
			picked.emit(row[0]))
		_list.add_child(b)


## [id, title, tag, detail] of each row that the filters and `needle` let through.
func _rows(needle: String) -> Array:
	var sizes := _sizes()
	var found: Array = []
	for id: String in ContentRegistry.weapons:
		var w := ContentRegistry.get_weapon(id)
		if _tier.get_selected_metadata() not in [ALL, str(w.tier)] or _type.get_selected_metadata() not in [ALL, String(w.type)] \
				or _size.get_selected_metadata() not in [ALL, String(w.size)]:
			continue
		if needle != "" and not ("%s %s %s" % [id, w.display_name, w.size]).to_lower().contains(needle):
			continue
		found.append([-1 if id == Files.TEST_WEAPON else sizes.find(String(w.size)), String(w.type), id])
	found.sort()
	return found.map(func(f: Array) -> Array:
		var w := ContentRegistry.get_weapon(f[2])
		if w.id == Files.TEST_WEAPON:
			return [w.id, w.display_name, "", "lab only, takes each projectile"]
		return [f[2], w.display_name, "T%d" % w.tier, String(w.size)])


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		hide()
