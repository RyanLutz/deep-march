class_name ArenaSetup
extends PanelContainer

## Match setup, advanced options and preset load (system-arena.md §10; Figma Loadout frames 8, 8b, 16).
## Client only: it edits a copy of the setup and sends requests. Only the admin can change it.

var _info: Dictionary = {}
var _setup: Dictionary = {}
var _advanced := false
var _loading := false        # the preset list is open
var _preset_name := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb := UITokens.panel_style()
	sb.bg_color = UITokens.SURFACE_OPAQUE
	sb.set_content_margin_all(UITokens.SPACE_LG)
	add_theme_stylebox_override("panel", sb)


func open(info: Dictionary) -> void:
	_info = info
	if _setup.is_empty() or info["error"] == "":   # a refused start keeps the edits
		_setup = (info["setup"] as Dictionary).duplicate(true)
	_build()


# ─── Screen ──────────────────────────────────────────────────────────────────

func _build() -> void:
	for c in get_children():
		c.queue_free()
	var page := _box(self, true, UITokens.SPACE_LG)
	var mode := load(ArenaWorld.MODE % _setup["mode"]) as GameModeDefinition

	var head := _box(page, false, UITokens.SPACE_MD)
	_label(head, UITokens.ARENA_TEXT_ADVANCED if _advanced else UITokens.ARENA_TEXT_SETUP,
			UITokens.SIZE_TITLE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _advanced:
		_button(head, "DONE", func() -> void: _show_advanced(false))
	else:
		_button(head, "ADVANCED", func() -> void: _show_advanced(true))
		_button(head, "START MATCH", func() -> void: GameEventBus.request_match_start.emit(_setup), true)
		_button(head, UITokens.ARENA_TEXT_MAIN_MENU, Session.to_menu).disabled = false

	var bar := _box(page, false, UITokens.SPACE_MD)
	_label(bar, "PRESET", UITokens.SIZE_LABEL, UITokens.TEXT_MUTED)
	var field := LineEdit.new()
	field.text = _preset_name
	field.placeholder_text = UITokens.ARENA_TEXT_DEFAULT_PRESET
	field.custom_minimum_size.x = UITokens.ARENA_NAME_W
	UITokens.style_field(field)
	field.text_changed.connect(func(t: String) -> void: _preset_name = t)
	bar.add_child(field)
	if _advanced:
		_button(bar, "SAVE", func() -> void: GameEventBus.request_match_preset_save.emit(_preset_name, _setup))
		_button(bar, "DELETE", func() -> void: GameEventBus.request_match_preset_delete.emit(_preset_name))
	_button(bar, "LOAD", func() -> void:
		_loading = true
		_build())

	if _info["error"] != "":
		_label(page, String(_info["error"]).to_upper(), UITokens.SIZE_DATA, UITokens.STATUS_DANGER)
	if _loading:
		_build_presets(page)
		return

	# The columns wrap and scroll: the UI scale of the screen sets the room.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UITokens.style_scroll(scroll)
	page.add_child(scroll)
	var columns := HFlowContainer.new()
	columns.alignment = FlowContainer.ALIGNMENT_CENTER
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("h_separation", UITokens.SPACE_LG)
	columns.add_theme_constant_override("v_separation", UITokens.SPACE_LG)
	scroll.add_child(columns)
	var width: float = UITokens.ARENA_SETUP_COL_W if _advanced else UITokens.ARENA_SETUP_WIDE_W

	var match_col := _column(columns, "MATCH", width)
	_choice(match_col, "ARENA", "arena", _content("arenas", ArenaWorld.ARENA))
	_choice(match_col, "GAME MODE", "mode", _content("game_modes", ArenaWorld.MODE))
	_stepper(match_col, "MATCH TIMER", "duration_s", _cfg().duration_step_s,
			func(v: float) -> String: return "%02d:%02d" % [int(v) / 60, int(v) % 60])
	if _advanced:
		_stepper(match_col, "RESPAWN DELAY", "respawn_s", _cfg().respawn_step_s,
				func(v: float) -> String: return "%d S" % int(v))
		_toggle(match_col, "FRIENDLY FIRE", "ON" if _setup["friendly_fire"] else "OFF", _setup["friendly_fire"],
				func() -> void: _put("friendly_fire", not _setup["friendly_fire"]))

	var players := _column(columns, "PLAYERS", width)
	var key := "players_per_team" if mode.teams > 0 else "players_total"
	_stepper(players, "PLAYERS PER TEAM" if mode.teams > 0 else "PLAYERS", key, 1,
			func(v: float) -> String: return str(int(v)))
	if _advanced:
		var skills := ContentRegistry.pilot_skills.keys()
		skills.sort_custom(func(a: String, b: String) -> bool:
			return ContentRegistry.pilot_skills[a].rank < ContentRegistry.pilot_skills[b].rank)
		_choice(players, "BOT SKILL", "bot_skill", skills.map(func(id: String) -> Array: return [id, id.to_upper()]))
	_label(players, "Bots fill all empty player slots.", UITokens.SIZE_DATA_SMALL, UITokens.TEXT_MUTED)

	if _advanced and not mode.options.is_empty():
		var rules := _column(columns, "MODE RULES", width)
		for option: Dictionary in mode.options:
			_option(rules, option)

	if _advanced:
		var ships := _column(columns, "SHIPS ALLOWED", width)
		_label(ships, "SIZE", UITokens.SIZE_LABEL)
		for size_name: StringName in (load("res://data/station_config.tres") as StationConfig).ship_size_order:
			_size_box(ships, size_name)
		_label(ships, "FACTION", UITokens.SIZE_LABEL)
		_faction_toggles(ships)


func _build_presets(page: Control) -> void:
	var centre := CenterContainer.new()
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(centre)
	var list := _column(centre, "LOAD PRESET", UITokens.ARENA_PANEL_W)
	var presets: Dictionary = _info["presets"]
	if presets.is_empty():
		_label(list, "No presets saved.", UITokens.SIZE_DATA, UITokens.TEXT_MUTED)
	for preset: String in presets:
		_button(list, preset.to_upper(), func() -> void:
			_setup.merge(presets[preset], true)
			_preset_name = preset
			_loading = false
			_build())
	_button(list, "CANCEL", func() -> void:
		_loading = false
		_build())


# ─── Controls ────────────────────────────────────────────────────────────────

func _show_advanced(on: bool) -> void:
	_advanced = on
	_loading = false
	_build()


func _put(key: String, value: Variant) -> void:
	_setup[key] = value
	_build()


## The data file: step sizes and limits (the server clamps again).
func _cfg() -> ArenaConfig:
	return load(ArenaWorld.CONFIG) as ArenaConfig


## [id, display name] of each content folder.
func _content(folder: String, path: String) -> Array:
	return Array(ResourceLoader.list_directory("res://content/" + folder)).map(func(dir: String) -> Array:
		var id := dir.trim_suffix("/")
		return [id, String(load(path % id).display_name).to_upper()])


func _choice(parent: Node, title: String, key: String, items: Array) -> void:
	_label(parent, title, UITokens.SIZE_LABEL)
	var pick := OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	UITokens.style_button(pick)
	UITokens.style_menu(pick.get_popup())
	for i in items.size():
		pick.add_item(items[i][1], i)
		if String(items[i][0]) == String(_setup[key]):
			pick.selected = i
	pick.item_selected.connect(func(i: int) -> void:
		_put(key, StringName(items[i][0]) if _setup[key] is StringName else String(items[i][0])))
	parent.add_child(pick)


func _stepper(parent: Node, title: String, key: String, step: float, text: Callable) -> void:
	_label(parent, title, UITokens.SIZE_LABEL)
	var row := _box(parent, false, UITokens.SPACE_SM)
	var limits := _cfg()
	var change := func(by: float) -> void:
		var draft := limits.duplicate() as ArenaConfig
		draft.apply_setup({key: _setup[key] + (int(by) if _setup[key] is int else by)})
		_put(key, draft.get(key))
	_button(row, "-", change.bind(-step))
	var value := _label(row, text.call(float(_setup[key])), UITokens.SIZE_DATA)
	value.custom_minimum_size.x = UITokens.ARENA_VALUE_W
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(row, "+", change.bind(step))


## One value of the MODE RULES column.
func _option(parent: Node, option: Dictionary) -> void:
	_label(parent, option["label"], UITokens.SIZE_LABEL)
	var row := _box(parent, false, UITokens.SPACE_SM)
	var values: Dictionary = _setup.get("mode_options", {})
	var now := float(values.get(option["key"], option["default"]))
	var change := func(by: float) -> void:
		var next := values.duplicate()
		next[option["key"]] = clampf(now + by, option["min"], option["max"])
		_put("mode_options", next)
	_button(row, "-", change.bind(-float(option["step"])))
	var value := _label(row, str(now).trim_suffix(".0"), UITokens.SIZE_DATA)
	value.custom_minimum_size.x = UITokens.ARENA_VALUE_W
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(row, "+", change.bind(float(option["step"])))


func _toggle(parent: Node, title: String, text: String, on: bool, action: Callable) -> void:
	_label(parent, title, UITokens.SIZE_LABEL)
	_button(parent, text, action, on).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func _size_box(parent: Node, size_name: StringName) -> void:
	var box := CheckBox.new()
	box.text = "S0 (DRONES)" if size_name == &"S0" else String(size_name)
	box.focus_mode = Control.FOCUS_NONE
	UITokens.style_check(box)
	box.button_pressed = size_name in _setup["allowed_sizes"]
	box.disabled = not _is_admin()
	box.toggled.connect(func(on: bool) -> void:
		var sizes: Array = _setup["allowed_sizes"].duplicate()
		sizes.erase(size_name)
		if on:
			sizes.append(size_name)
		_put("allowed_sizes", sizes))
	parent.add_child(box)


## An empty list in the setup means every faction.
func _faction_toggles(parent: Node) -> void:
	var all: Array[StringName] = []
	for d: ShipDefinition in ContentRegistry.ships.values():
		if d.faction != "" and not d.default_loadout.get("weapons", {}).is_empty() and not StringName(d.faction) in all:
			all.append(StringName(d.faction))
	all.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	var flow := HFlowContainer.new()
	parent.add_child(flow)
	var chosen: Array = _setup["allowed_factions"]
	for id in all:
		var faction := ContentRegistry.get_faction(String(id))
		_button(flow, String(id if faction == null else faction.name).to_upper(), func() -> void:
			var next: Array = all.duplicate() if chosen.is_empty() else chosen.duplicate()
			if id in next:
				next.erase(id)
			else:
				next.append(id)
			if not next.is_empty():   # at least one faction
				_put("allowed_factions", [] if next.size() == all.size() else next), chosen.is_empty() or id in chosen)


func _is_admin() -> bool:
	return int(_info["admin"]) == Session.local_peer


func _box(parent: Node, vertical: bool, gap: int) -> BoxContainer:
	var box: BoxContainer = VBoxContainer.new() if vertical else HBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	parent.add_child(box)
	return box


func _column(parent: Node, title: String, width: float) -> BoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var sb := UITokens.panel_style()
	sb.set_content_margin_all(UITokens.SPACE_MD)
	panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(panel)
	var box := _box(panel, true, UITokens.SPACE_MD)
	_label(box, title, UITokens.SIZE_LABEL, UITokens.TEXT_MUTED)
	return box


func _label(parent: Node, text: String, size_px: int, color: Color = UITokens.TEXT_PRIMARY) -> Label:
	var l := Label.new()
	l.text = text
	if size_px >= UITokens.SIZE_TITLE or size_px == UITokens.SIZE_LABEL:
		UITokens.apply_font_label(l, size_px)
	else:
		UITokens.apply_font_data(l, size_px)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


## Every button is off for a player who is not the admin.
func _button(parent: Node, text: String, action: Callable, active: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not _is_admin()
	UITokens.style_button(b, active)
	b.pressed.connect(action)
	parent.add_child(b)
	return b
