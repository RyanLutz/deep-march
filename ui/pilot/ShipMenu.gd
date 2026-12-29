extends PanelContainer
class_name ShipMenu

## In-flight ship menu (system-loadout.md §9): parts, modules and weapons of the flown ship, no swaps.
## The player switches powered modules and sets weapon fire groups and the loaded projectile. Client UI only: every change is a
## request_ship_setting, and the screen redraws from the server's ship_setup_received.

var _info: Dictionary = {}
var _weapons: VBoxContainer
var _preview: ShipPreview
var _side: VBoxContainer
var _factory: ShipFactory


func _ready() -> void:
	visible = false
	_factory = ShipFactory.new()
	add_child(_factory)
	custom_minimum_size = UITokens.SHIP_MENU_SIZE
	add_theme_stylebox_override("panel", UITokens.panel_style(true))
	var root := VBoxContainer.new()
	add_child(root)
	root.add_child(_label(UITokens.SHIP_TEXT_TITLE, UITokens.TEXT_MUTED))
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", UITokens.SPACE_LG)
	root.add_child(columns)
	_weapons = _column(columns, UITokens.SHIP_MENU_WEAPONS_W)
	_preview = ShipPreview.new()
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(_preview)
	_side = _column(columns, UITokens.SHIP_MENU_PARTS_W)

	GameEventBus.ship_setup_received.connect(_on_setup)
	GameEventBus.game_mode_changed.connect(func(_old: String, _new: String) -> void: visible = false)
	GameEventBus.system_map_toggled.connect(func(_open: bool) -> void: visible = false)
	GameEventBus.dock_state_changed.connect(func(_id: int, _state: StringName, info: Dictionary) -> void:
		if info.get("controlled", false):
			visible = false)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if visible and (key.keycode == UITokens.SHIP_MENU_KEY or key.keycode == KEY_ESCAPE):
		visible = false
	elif not visible and key.keycode == UITokens.SHIP_MENU_KEY:
		GameEventBus.request_ship_setting.emit("", null)   # opens on the answer
	else:
		return
	get_viewport().set_input_as_handled()


func _on_setup(info: Dictionary) -> void:
	_info = info
	visible = true
	var ship := PlayerState.get_active_ship() as Ship
	if ship != null and ship.replica:   # the client copy needs the same groups and shield size
		ship.shield_max = info["shield_max"]
		for hp: HardpointComponent in ship.get_hardpoints():
			if info["fire_groups"].has(hp.hardpoint_id):
				hp.fire_groups.assign(info["fire_groups"][hp.hardpoint_id].map(func(g: int) -> int: return g - 1))
				hp.get_weapon().apply_def(Fit.modded(ContentRegistry.get_weapon(info["loadout"]["weapons"][hp.hardpoint_id]),
						hp.hardpoint_id, info["loadout"]))
	_rebuild()


func _rebuild() -> void:
	var def := ContentRegistry.get_ship(_info["class_id"])
	var loadout: Dictionary = _info["loadout"]
	_preview.show_ship(_info["class_id"], _info["variant_id"], _info["faction"], loadout)

	_clear(_weapons)
	_weapons.add_child(_label(Fit.energy_text(_factory.stats_of(_info["class_id"], _info["variant_id"], loadout)),
			UITokens.TEXT_SECONDARY))
	_weapons.add_child(_label(UITokens.FLEET_TEXT_WEAPONS, UITokens.TEXT_MUTED))
	for hp_id: String in _info["fire_groups"]:
		var weapon := ContentRegistry.get_weapon(loadout["weapons"][hp_id])
		_weapons.add_child(_label(weapon.display_name.to_upper(), UITokens.TEXT_PRIMARY))
		var row := HBoxContainer.new()
		_weapons.add_child(row)
		var groups: Array = _info["fire_groups"][hp_id]
		for g in [1, 2, 3]:
			var next := groups.duplicate()
			if next.has(g):
				next.erase(g)
			else:
				next.append(g)
			row.add_child(_button(str(g), "weapon:" + hp_id, next, groups.has(g)))
		var modded := Fit.modded(weapon, hp_id, loadout)
		var choices := modded.projectile_choices()
		if choices.size() > 1:   # the loaded one is a manual reload
			var loaded := modded.projectile_for(loadout.get("projectiles", {}).get(hp_id, ""))
			for id in choices:
				_weapons.add_child(_button(ContentRegistry.get_projectile(id).display_name.to_upper(), "projectile:" + hp_id, id, id == loaded))
		for slot: Dictionary in weapon.module_slots:
			var place := "%s/%s" % [hp_id, slot["id"]]
			var module := ContentRegistry.get_module(loadout.get("weapon_modules", {}).get(place, ""))
			if module != null:
				_module_row(_weapons, module, "wmod:" + place, not loadout.get("off", []).has(place))

	_clear(_side)
	_side.add_child(_label(UITokens.FLEET_TEXT_PARTS, UITokens.TEXT_MUTED))
	var parts := Fit.parts(def, loadout)
	for position: String in parts:
		var node_name := String(parts[position].values()[0])
		var part := _label(Fit.part_name(def, position, node_name.get_slice("_", node_name.get_slice_count("_") - 1)),
				UITokens.TEXT_SECONDARY)
		part.mouse_filter = Control.MOUSE_FILTER_PASS
		part.mouse_entered.connect(_preview.highlight.bind(position))
		_side.add_child(part)

	_side.add_child(_label(UITokens.SHIP_TEXT_MODULES, UITokens.TEXT_MUTED))
	var slots := Fit.module_slots(def, loadout)
	for slot_id: String in slots:
		var module := ContentRegistry.get_module(loadout.get("modules", {}).get(slot_id, ""))
		if module == null:
			_side.add_child(_label("%s: %s" % [" / ".join(slots[slot_id]["categories"]).to_upper(), UITokens.FLEET_TEXT_EMPTY],
					UITokens.TEXT_MUTED))
			continue
		_module_row(_side, module, "module:" + slot_id, not loadout.get("off", []).has(slot_id))


## Name and ON / OFF; a module with no draw cannot be switched.
func _module_row(into: Control, module: ModuleDefinition, place: String, on: bool) -> void:
	var row := HBoxContainer.new()
	into.add_child(row)
	row.add_child(_label(module.display_name.to_upper(), UITokens.TEXT_PRIMARY))
	if module.power_draw <= 0.0 and module.changes.is_empty():
		row.add_child(_label(UITokens.SHIP_TEXT_PASSIVE, UITokens.TEXT_MUTED))
		return
	row.add_child(_button(UITokens.SHIP_TEXT_ON if on else UITokens.SHIP_TEXT_OFF, place, not on, on))


func _column(parent: Control, width: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = width
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	return box


func _label(text: String, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITokens.apply_font_data(l, UITokens.SIZE_DATA_SMALL)
	return l


func _button(text: String, place: String, value: Variant, on: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE   # flight keys stay with the ship
	UITokens.style_button(b, on)
	b.pressed.connect(GameEventBus.request_ship_setting.emit.bind(place, value), CONNECT_DEFERRED)
	return b


func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
