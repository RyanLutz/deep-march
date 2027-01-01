class_name ArenaHangar
extends PanelContainer

## Loadout screen of an arena pilot (system-arena.md §7, §10; Figma Loadout frames 7, 7b, 13, 14): hull, parts,
## core, modules and weapons, all free, with saved loadouts. Client only: the server checks the choice again.

var _info: Dictionary = {}       # match_loadouts_changed
var _choice: Dictionary = {}
var _place := ""                 # open item list: a Fit place, "" = none
var _list := ""                  # "hulls" or "saved" drawer, "" = none
var _search := ""
var _size := &""                 # hull drawer filters, "" = all
var _faction := &""
var _name := ""
var _wait := 0.0
var _title := UITokens.ARENA_TEXT_LOADOUT
var _wait_text := UITokens.ARENA_TEXT_RESPAWN_IN
var _factory: ShipFactory
var _head: Label
var _spawn: Button
var _body: VBoxContainer
var _info_line: Label
var _overlay: Control    # drawer or popup over the screen


func _ready() -> void:
	var sb := UITokens.panel_style()
	sb.bg_color = UITokens.SURFACE_OPAQUE
	sb.set_content_margin_all(UITokens.SPACE_LG)
	add_theme_stylebox_override("panel", sb)
	_factory = ShipFactory.new()
	add_child(_factory)
	_body = _box(null, true)
	_body.add_theme_constant_override("separation", UITokens.SPACE_LG)
	add_child(_body)
	_overlay = Control.new()
	add_child(_overlay)
	get_viewport().size_changed.connect(_fit_screen)
	_fit_screen()


## The screen is laid out in the pixels of the Figma frame and scaled into the window.
func _fit_screen() -> void:
	var view := get_viewport_rect().size
	var factor := minf(view.x / UITokens.ARENA_HANGAR_DESIGN.x, view.y / UITokens.ARENA_HANGAR_DESIGN.y)
	scale = Vector2.ONE * factor
	position = Vector2.ZERO
	size = view / factor


func _process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	if _spawn == null:   # not built yet
		return
	_spawn.disabled = _wait > 0.0 or _choice.is_empty()
	var title := _title
	if title == UITokens.ARENA_TEXT_LOADOUT and not _choice.is_empty():
		title = UITokens.ARENA_TEXT_LOADOUT_OF % ContentRegistry.get_ship(_choice["class_id"]).display_name.to_upper()
	_head.text = title if _wait <= 0.0 else "%s    %s" % [title, _wait_text % ceili(_wait)]


## `title` "" = the first spawn of a match.
func open(title: String, wait: float, wait_text: String = UITokens.ARENA_TEXT_RESPAWN_IN) -> void:
	_wait_text = wait_text
	_title = UITokens.ARENA_TEXT_LOADOUT if title == "" else title
	_wait = wait
	_place = ""
	_list = ""
	visible = true
	_build()


func set_info(info: Dictionary) -> void:
	_info = info
	# the server's choice is the last spawned one: it must not replace the ship on the screen
	var config := ArenaConfig.new()
	config.allowed_sizes.assign(info.get("sizes", []))
	config.allowed_factions.assign(info.get("factions", []))
	if _choice.is_empty() or ArenaLoadout.build(config, _choice)["reason"] != "":
		_choice = (info["choice"] as Dictionary).duplicate(true)
	if is_node_ready() and visible:
		_build()


func choice() -> Dictionary:
	return _choice


# ─── Screen ──────────────────────────────────────────────────────────────────

func _build() -> void:
	for parent: Control in [_body, _overlay]:
		for c in parent.get_children():
			parent.remove_child(c)
			c.queue_free()
	_overlay.visible = false
	var head := _box(_body, false)
	_head = _label(head, "", UITokens.TEXT_PRIMARY, UITokens.SIZE_TITLE)
	_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var names: Array = _info.get("team_names", [])
	if int(_info.get("team", -1)) >= 0:   # frame 10: the team of the player
		for t in names.size():
			_button(head, "TEAM " + String(names[t]).to_upper(),
					func() -> void: GameEventBus.request_match_team.emit(t), _info["team"] == t)
	_info_line = _label(head, UITokens.ARENA_TEXT_SIZES % ", ".join(PackedStringArray(_info.get("sizes", []))), UITokens.TEXT_SECONDARY)
	_info_line.autowrap_mode = TextServer.AUTOWRAP_OFF
	_spawn = _button(head, UITokens.ARENA_TEXT_SPAWN,
			func() -> void: GameEventBus.request_match_spawn.emit(_choice), true)
	_spawn.disabled = _wait > 0.0 or _choice.is_empty()
	if _choice.is_empty():
		return
	var def := ContentRegistry.get_ship(_choice["class_id"])
	var loadout: Dictionary = _choice["loadout"]

	var bar := _box(_panel(_body), false)
	_label(bar, "LOADOUT", UITokens.TEXT_MUTED)
	_field(bar, _name, "Loadout name", func(t: String) -> void: _name = t)
	_button(bar, "SAVE", func() -> void: GameEventBus.request_match_loadout_save.emit(_name, _choice))
	_button(bar, "LOAD", _show_list.bind("saved"), _list == "saved")
	_button(bar, "DELETE", func() -> void: GameEventBus.request_match_loadout_delete.emit(_name))
	var hull := _box(_panel(_body), false)
	_label(hull, "HULL", UITokens.TEXT_MUTED)
	_button(hull, "%s  %s ▾" % [def.display_name.to_upper(), def.size_class], _show_list.bind("hulls"), _list == "hulls")
	if _info.get("reason", "") != "":
		_label(_body, String(_info["reason"]).to_upper(), UITokens.STATUS_DANGER)

	var columns := _box(_body, false)
	columns.add_theme_constant_override("separation", UITokens.SPACE_LG)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := _column(columns, "WEAPONS", UITokens.ARENA_HANGAR_SIDE_W)
	var middle := _panel(columns)
	middle.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var preview := ShipPreview.new()
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.part_clicked.connect(func(at: String) -> void: _open("part:" + at))
	preview.hardpoint_clicked.connect(func(hp_id: String) -> void: _open("weapon:" + hp_id))
	if _place.begins_with("weapon:") or _place.begins_with("wmod:"):
		preview.selected_hardpoint = _place.get_slice(":", 1).get_slice("/", 0)
	middle.add_child(preview)
	preview.show_ship(def.ship_class, _choice["variant"], _colours(def), loadout)
	var stats := _factory.stats_of(def.ship_class, _choice["variant"], loadout)
	var energy := float(stats.get("power_regen", 0.0)) - float(stats.get("power_draw", 0.0))
	_label(middle, UITokens.ARENA_TEXT_HULL_STATS % [("+" if energy >= 0.0 else "") + str(energy), str(roundi(stats.get("mass", 0)))],
			UITokens.TEXT_SECONDARY).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var right := _column(columns, "PARTS", UITokens.ARENA_HANGAR_PARTS_W)
	var editable := ArenaLoadout.editable(def)
	if not editable:
		_label(right, UITokens.ARENA_TEXT_DEFAULT_HULL, UITokens.TEXT_MUTED)
	_build_weapons(left, def, loadout, editable, preview)
	if editable:
		_build_parts(right, def, loadout, preview)

	match _list:
		"hulls":
			_build_hulls()
		"saved":
			_build_saved()
		_:
			if _place != "":
				_build_items(def, loadout)


## One card per hardpoint: mount, weapon, numbers, swap, weapon module slots.
func _build_weapons(parent: Control, def: ShipDefinition, loadout: Dictionary, editable: bool, preview: ShipPreview) -> void:
	var mounts := Fit.hardpoints(def, loadout)
	for hp_id: String in mounts:
		var id: String = loadout.get("weapons", {}).get(hp_id, "")
		var card := _panel(parent, _place == "weapon:" + hp_id)
		card.get_parent().mouse_entered.connect(preview.highlight_hardpoint.bind(hp_id))
		card.get_parent().mouse_exited.connect(preview.highlight_hardpoint.bind(""))
		_title_label(card, "%s  %s" % [hp_id.replace("_", " ").to_upper(), mounts[hp_id]])
		_label(card, UITokens.FLEET_TEXT_EMPTY if id == "" else Fit.item_name(id), UITokens.ACCENT, UITokens.SIZE_DATA)
		var weapon := ContentRegistry.get_weapon(id)
		if weapon != null:
			var groups: Array = loadout.get("fire_groups", {}).get(hp_id, [])
			_label(card, "%s  |  Group %s" % [_weapon_text(weapon), ", ".join(PackedStringArray(groups.map(str)))], UITokens.TEXT_SECONDARY)
		if not editable:
			continue
		var row := _box(card, false)
		_button(row, UITokens.FLEET_TEXT_SWAP, _open.bind("weapon:" + hp_id))
		for slot: Dictionary in (weapon.module_slots if weapon != null else []):
			var place := "%s/%s" % [hp_id, slot["id"]]
			_slot_tile(row, "wmod:" + place, String(slot["type"]), loadout.get("weapon_modules", {}).get(place, ""))


## One card per part with its module slots, then the core.
func _build_parts(parent: Control, def: ShipDefinition, loadout: Dictionary, preview: ShipPreview) -> void:
	var slots := Fit.module_slots(def, loadout)
	var parts := Fit.parts(def, loadout)
	for at: String in parts:
		var card := _panel(parent, _place == "part:" + at)
		card.get_parent().mouse_entered.connect(preview.highlight.bind(at))
		var head := _box(card, false)
		_title_label(head, Fit.item_name("%s/%s/%s" % [def.ship_class, at, loadout["parts"][at]])).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button(head, UITokens.FLEET_TEXT_SWAP, _open.bind("part:" + at))
		var row := _box(card, false)
		for node_name: String in parts[at].values():
			for slot: Dictionary in def.part_stats.get(node_name, {}).get("module_slots", []):
				if slots.has(slot["id"]):
					_slot_tile(row, "module:" + slot["id"], String(slot["categories"][0]), loadout.get("modules", {}).get(slot["id"], ""))
	var core := _box(_panel(parent, _place == "core"), false)
	var core_id: String = loadout.get("core", "")
	_title_label(core, UITokens.FLEET_TEXT_EMPTY if core_id == "" else Fit.item_name(core_id)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(core, UITokens.FLEET_TEXT_SWAP, _open.bind("core"))


func _slot_tile(parent: Control, place: String, kind: String, item: String) -> void:
	var icon := Fit.item_icon(item) if item != "" else null
	var b := _button(parent, ("" if icon != null else "+\n") + kind.to_upper(), _open.bind(place), item != "")
	b.custom_minimum_size = UITokens.ARENA_SLOT_PX
	b.clip_text = true
	UITokens.apply_font_data(b, UITokens.SIZE_DATA_SMALL)
	b.tooltip_text = UITokens.FLEET_TEXT_EMPTY if item == "" else Fit.item_name(item)
	if icon != null:
		b.icon = icon
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP


func _weapon_text(weapon: WeaponDefinition) -> String:
	return "Rate %s /s  |  Power %s" % [str(weapon.fire_rate), str(weapon.shot_power)]


## Frame 14: every free item that fits the open place, with what it changes.
func _build_items(def: ShipDefinition, loadout: Dictionary) -> void:
	var kind := _place.get_slice(":", 0)
	var at := _place.get_slice(":", 1)
	var ids: Array = []
	match kind:
		"core":
			ids = ContentRegistry.cores.keys()
		"module", "wmod":
			ids = ContentRegistry.modules.keys()
		"weapon":
			ids = ContentRegistry.weapons.values().filter(func(w: WeaponDefinition) -> bool: return not w.test_data) \
					.map(func(w: WeaponDefinition) -> String: return w.id)
		"part":
			for slot: Dictionary in def.kit.get("slots", []):
				if slot["parts"].keys()[0] == at:
					ids = slot["ids"]
	ids.sort()
	if not kind in ["core", "part"]:
		ids.push_front("")   # remove
	var what: String = {"wmod": "MODULE"}.get(kind, kind.to_upper())
	var fitted := ""
	match kind:
		"core":
			fitted = loadout.get("core", "")
		"part":
			fitted = loadout["parts"].get(at, "")
		_:
			fitted = loadout.get({"module": "modules", "weapon": "weapons", "wmod": "weapon_modules"}[kind], {}).get(at, "")
	var list := _drawer("SELECT " + what)
	var rows := _box(null, true)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fill := func() -> void:
		for c in rows.get_children():
			c.queue_free()
		for id: String in ids:
			var result := Fit.check(def, loadout, _place, id)
			if not result["ok"]:
				continue
			var item := "%s/%s/%s" % [def.ship_class, at, id] if kind == "part" else id
			var title := UITokens.FLEET_TEXT_REMOVE if id == "" else Fit.item_name(item)
			if _search != "" and not title.to_lower().contains(_search.to_lower()):
				continue
			var detail := _change(def, loadout, result["loadout"]).replace("\n", "  |  ")
			var weapon := ContentRegistry.get_weapon(id) if kind == "weapon" else null
			if weapon != null:
				detail = _weapon_text(weapon)
			_card_button(rows, null, title + ("  (FITTED)" if id == fitted and id != "" else ""), detail,
					_fit.bind(result["loadout"]), id == fitted and id != "")
	_search = ""
	_field(list, _search, "Search", func(t: String) -> void:
		_search = t
		fill.call())
	_scroll(list).add_child(rows)
	fill.call()


func _change(def: ShipDefinition, old: Dictionary, next: Dictionary) -> String:
	var a := _factory.stats_of(def.ship_class, _choice["variant"], old)
	var b := _factory.stats_of(def.ship_class, _choice["variant"], next)
	var lines: Array[String] = []
	for stat: String in b.merged(a):
		var was: Variant = a.get(stat, 0.0)
		var now: Variant = b.get(stat, 0.0)
		if (now is float or now is int) and not is_equal_approx(float(was), float(now)):
			lines.append("%s %s → %s" % [stat.replace("_", " ").to_upper(), str(was), str(now)])
	return "\n".join(lines)


## Frame 7b: the armed hulls that the match allows, with search, size and faction.
func _build_hulls() -> void:
	var config := ArenaConfig.new()
	config.allowed_sizes.assign(_info.get("sizes", []))
	config.allowed_factions.assign(_info.get("factions", []))
	var hulls := MatchService.bot_hulls(config)
	if not hulls.any(func(d: ShipDefinition) -> bool: return d.size_class == _size):
		_size = &""   # a filter of an earlier match
	if not hulls.any(func(d: ShipDefinition) -> bool: return StringName(d.faction) == _faction):
		_faction = &""
	var list := _drawer("SELECT HULL")
	var tools := _box(list, false)
	var rows := _box(null, true)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fill := func() -> void:
		for c in rows.get_children():
			c.queue_free()
		for d: ShipDefinition in hulls:
			if (_size != &"" and d.size_class != _size) or (_faction != &"" and StringName(d.faction) != _faction) \
					or (_search != "" and not d.display_name.to_lower().contains(_search.to_lower())):
				continue
			var picked := ArenaLoadout.default_choice(d)
			var detail := "%s  |  %s" % [d.size_class, d.faction.capitalize()]
			_card_button(rows, picked, d.display_name.to_upper(), detail, _take.bind(picked), d.ship_class == _choice["class_id"])
	_field(tools, _search, "Search hulls...", func(t: String) -> void:
		_search = t
		fill.call()).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter(tools, "SIZE", hulls.map(func(d: ShipDefinition) -> StringName: return d.size_class), _size,
			func(v: StringName) -> void:
				_size = v
				_build.call_deferred())
	_filter(tools, "FACTION", hulls.map(func(d: ShipDefinition) -> StringName: return StringName(d.faction)), _faction,
			func(v: StringName) -> void:
				_faction = v
				_build.call_deferred())
	_scroll(list).add_child(rows)
	fill.call()


## Frame 13.
func _build_saved() -> void:
	var box := _sheet(false)
	_label(box, "LOAD LOADOUT", UITokens.TEXT_PRIMARY, UITokens.SIZE_TITLE)
	var saved: Dictionary = _info.get("saved", {})
	var rows := _box(box, true)
	var config := ArenaConfig.new()
	config.allowed_sizes.assign(_info.get("sizes", []))
	config.allowed_factions.assign(_info.get("factions", []))
	var allowed := MatchService.bot_hulls(config)
	var shown := 0
	for loadout_name: String in saved:
		var def := ContentRegistry.get_ship(String(saved[loadout_name].get("class_id", "")))
		if def == null or not def in allowed:
			continue
		shown += 1
		var row := _box(_panel(rows), false)
		_thumb(row, saved[loadout_name])
		var text := _box(row, true)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_title_label(text, loadout_name.to_upper())
		_label(text, "%s  |  %s" % [def.display_name, def.size_class], UITokens.TEXT_SECONDARY)
		for b: Button in [_button(row, "LOAD", func() -> void:
					_name = loadout_name
					_take(saved[loadout_name])),
				_button(row, "DELETE", func() -> void: GameEventBus.request_match_loadout_delete.emit(loadout_name))]:
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if shown == 0:
		_label(rows, UITokens.FLEET_TEXT_NONE, UITokens.TEXT_MUTED)
	_button(box, "CANCEL", _close).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


# ─── Actions ─────────────────────────────────────────────────────────────────

## A hull or a saved loadout: what does not fit any more stays empty and is named.
func _take(picked: Dictionary) -> void:
	var config := ArenaConfig.new()
	config.allowed_sizes.assign(_info.get("sizes", []))
	config.allowed_factions.assign(_info.get("factions", []))
	var built := ArenaLoadout.build(config, picked)
	_info["reason"] = built["reason"]
	if built["reason"] == "":
		_choice = built["choice"]
		if not built["dropped"].is_empty():
			_info["reason"] = "not fitted: " + ", ".join(built["dropped"])
	_list = ""
	_place = ""
	_build.call_deferred()


func _fit(loadout: Dictionary) -> void:
	_choice["loadout"] = loadout
	_place = ""
	_take(_choice)   # gives new mounts a fire group


func _open(place: String) -> void:
	_place = "" if _place == place else place
	_list = ""
	_build.call_deferred()


func _show_list(list: String) -> void:
	_list = "" if _list == list else list
	_place = ""
	_search = ""
	_build.call_deferred()


func _close() -> void:
	_list = ""
	_place = ""
	_build.call_deferred()


# ─── Widgets ─────────────────────────────────────────────────────────────────

## Dim layer over the screen with a panel on it: a drawer on the left, or a popup in the middle.
func _sheet(drawer: bool) -> VBoxContainer:
	_overlay.visible = true
	var scrim := ColorRect.new()
	scrim.color = UITokens.ARENA_SCRIM
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(scrim)
	var panel := PanelContainer.new()
	var sb := UITokens.panel_style()
	sb.bg_color = UITokens.SURFACE_OPAQUE
	sb.set_content_margin_all(UITokens.SPACE_LG)
	panel.add_theme_stylebox_override("panel", sb)
	if drawer:
		_overlay.add_child(panel)
		panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		panel.offset_left = -UITokens.SPACE_LG   # over the margin of the screen
		panel.offset_top = -UITokens.SPACE_LG
		panel.offset_bottom = UITokens.SPACE_LG
		panel.offset_right = panel.offset_left + UITokens.ARENA_DRAWER_W
	else:
		var centre := CenterContainer.new()
		centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_overlay.add_child(centre)
		panel.custom_minimum_size.x = UITokens.ARENA_POPUP_W
		centre.add_child(panel)
	return _box(panel, true) as VBoxContainer


func _drawer(title: String) -> VBoxContainer:
	var box := _sheet(true)
	var head := _box(box, false)
	_label(head, title, UITokens.TEXT_PRIMARY, UITokens.SIZE_TITLE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(head, "CLOSE", _close)
	return box


## A panel with its content box.
func _panel(parent: Control, active: bool = false) -> VBoxContainer:
	var panel := PanelContainer.new()
	var sb := UITokens.panel_style(true, active)
	sb.set_content_margin_all(UITokens.SPACE_MD)
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(panel)
	return _box(panel, true) as VBoxContainer


func _scroll(parent: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UITokens.style_scroll(scroll)
	parent.add_child(scroll)
	return scroll


## A side column: header and a scrolling list of cards.
func _column(parent: Control, title: String, width: float) -> VBoxContainer:
	var box := _panel(parent)
	box.get_parent().custom_minimum_size.x = width
	_label(box, title, UITokens.TEXT_MUTED)
	var cards := _box(_scroll(box), true) as VBoxContainer
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return cards


func _label(parent: Control, text: String, color: Color, size_px: int = UITokens.SIZE_DATA_SMALL) -> Label:
	var l := Label.new()
	l.text = text
	if size_px >= UITokens.SIZE_TITLE:
		UITokens.apply_font_label(l, size_px)
	else:
		UITokens.apply_font_data(l, size_px)
		if parent is VBoxContainer:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _title_label(parent: Control, text: String) -> Label:
	var l := _label(parent, text, UITokens.TEXT_PRIMARY)
	UITokens.apply_font_label_weight(l, UITokens.SIZE_LABEL, UITokens.WEIGHT_STRONG)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _button(parent: Control, text: String, action: Callable, on: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	UITokens.style_button(b, on)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(action, CONNECT_DEFERRED)   # the press rebuilds the button's own column
	parent.add_child(b)
	return b


## A list row that is one button: picture of `picked` (a choice, or null), title and detail line.
func _card_button(parent: Control, picked: Variant, title: String, detail: String, action: Callable, on: bool) -> Button:
	var b := _button(parent, "", action, on)
	var row := _box(b, false)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, UITokens.SPACE_MD)
	if picked != null:
		_thumb(row, picked)
	var text := _box(row, true)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title_label(text, title)
	_label(text, detail, UITokens.TEXT_SECONDARY).clip_text = true
	(text.get_child(1) as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
	for c: Control in [row, text] + text.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.custom_minimum_size.y = UITokens.FLEET_THUMB_PX + UITokens.SPACE_MD * 2 if picked != null else UITokens.ARENA_ROW_H
	return b


## The faction that colours the pictures: the team of the player, else the maker of the hull.
func _colours(def: ShipDefinition) -> String:
	var team := int(_info.get("team", -1))
	return def.faction if team < 0 else String(_info["team_factions"][team])


func _thumb(parent: Control, picked: Dictionary) -> void:
	var def := ContentRegistry.get_ship(picked["class_id"])
	var thumb := ShipPreview.new()
	thumb.interactive = false
	thumb.custom_minimum_size = Vector2.ONE * UITokens.FLEET_THUMB_PX
	parent.add_child(thumb)
	thumb.show_ship(def.ship_class, picked["variant"], _colours(def), picked["loadout"])


func _field(parent: Control, text: String, hint: String, changed: Callable) -> LineEdit:
	var field := LineEdit.new()
	field.text = text
	field.placeholder_text = hint
	field.custom_minimum_size.x = UITokens.ARENA_NAME_W
	UITokens.style_field(field)
	field.text_changed.connect(changed)
	parent.add_child(field)
	return field


func _filter(parent: Control, all: String, values: Array, current: StringName, picked: Callable) -> void:
	var options: Array = [&""]
	for v: StringName in values:
		if not v in options:
			options.append(v)
	var b := OptionButton.new()
	b.fit_to_longest_item = false
	b.focus_mode = Control.FOCUS_NONE
	UITokens.style_button(b)
	for v: StringName in options:
		b.add_item(all if v == &"" else String(v).replace("_", " ").to_upper())
	b.select(maxi(options.find(current), 0))
	b.item_selected.connect(func(i: int) -> void: picked.call(options[i]))
	parent.add_child(b)


func _box(parent: Control, vertical: bool) -> BoxContainer:
	var box: BoxContainer = VBoxContainer.new() if vertical else HBoxContainer.new()
	box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	if parent != null:
		parent.add_child(box)
	return box
