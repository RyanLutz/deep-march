extends VBoxContainer
class_name FleetTab

## FLEET tab of the station screen and the loadout screen (system-loadout.md §9). Client UI only.
## Reads the docked info (ships, storage) and economy_result; sends request_outfit_buy and
## request_fit. The server checks every fit again; Fit.check here only fills the lists.

var _key: String = ""
var _ships: Array = []
var _storage: Dictionary = {}
var _open_id: int = 0          # ship of the loadout screen, 0 = fleet list
var _hold_id: int = 0          # ship of the hold view, 0 = fleet list
var _pick: String = ""         # place of the open picker, "" = parts list
var _sale_tab: bool = false
var _buying: Dictionary = {}   # {place, item_id}: fit after the buy result
var _result: String = ""
var _factory: ShipFactory

var _list: ScrollContainer
var _rows: VBoxContainer
var _screen: VBoxContainer
var _head: Label
var _weapons: VBoxContainer
var _preview: ShipPreview
var _side: VBoxContainer
var _status: Label


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_factory = ShipFactory.new()
	add_child(_factory)
	_list = _scroll(self)
	_rows = _list.get_child(0)

	_screen = VBoxContainer.new()
	_screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_screen)
	var top := HBoxContainer.new()
	_screen.add_child(top)
	top.add_child(_button(UITokens.FLEET_TEXT_BACK, _close))
	_head = _label("", UITokens.TEXT_SECONDARY)
	_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_head)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", UITokens.SPACE_LG)
	_screen.add_child(columns)
	var left := _scroll(columns)
	left.size_flags_horizontal = Control.SIZE_FILL
	left.custom_minimum_size.x = UITokens.FLEET_SIDE_W
	_weapons = left.get_child(0)
	_preview = ShipPreview.new()
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.part_clicked.connect(func(position: String) -> void: _open_pick("part:" + position))
	_preview.hardpoint_clicked.connect(func(hp_id: String) -> void: _open_pick("weapon:" + hp_id))
	columns.add_child(_preview)
	var right := _scroll(columns)
	right.size_flags_horizontal = Control.SIZE_FILL
	right.custom_minimum_size.x = UITokens.FLEET_PARTS_W
	_side = right.get_child(0)
	_status = _label("", UITokens.TEXT_PRIMARY)
	_screen.add_child(_status)

	GameEventBus.economy_result.connect(_on_result)
	_rebuild()


## The docked info of the controlled ship, on every change while docked.
func set_info(info: Dictionary) -> void:
	var key := String(info.get("station_key", ""))
	if key != _key:
		_key = key
		_open_id = 0
		_hold_id = 0
		_pick = ""
		_buying = {}
		_result = ""
	var ships: Array = info.get("ships", [])
	var storage: Dictionary = info.get("storage", {})
	if ships == _ships and storage == _storage:
		return
	_ships = ships.duplicate(true)
	_storage = storage.duplicate()
	if is_node_ready():
		_rebuild()


# ─── Read-only getters and actions (tests) ───────────────────────────────────

func ship_count() -> int:
	return _ships.size()


func open_loadout(ship_id: int) -> void:
	_open_id = ship_id
	_pick = ""
	_result = ""
	_rebuild()


func open_hold(ship_id: int) -> void:
	_hold_id = ship_id
	_result = ""
	_rebuild()


func open_pick(place: String) -> void:
	_open_pick(place)


## Item ids the open picker lists.
func pick_items(sale: bool) -> Array[String]:
	var ship := _ship()
	var out: Array[String] = []
	if ship.is_empty() or _pick == "":
		return out
	var def := ContentRegistry.get_ship(ship["class_id"])
	for id: String in _candidates(def, ship["loadout"]):
		var owned := _owned(id) > 0
		if (sale and Fit.price(id) <= 0) or (not sale and not owned):
			continue
		var why: String = Fit.check(def, ship["loadout"], _pick, _fit_id(id))["reason"]
		if why == "":
			out.append(id)
	return out


func status_text() -> String:
	return _status.text


# ─── Build ───────────────────────────────────────────────────────────────────

func _rebuild() -> void:
	var ship := _ship()
	_list.visible = ship.is_empty()
	_screen.visible = not ship.is_empty()
	if ship.is_empty():
		if _entry(_hold_id).is_empty():
			_build_list()
		else:
			_build_hold(_entry(_hold_id))
		return
	var def := ContentRegistry.get_ship(ship["class_id"])
	var loadout: Dictionary = ship["loadout"]
	_head.text = def.display_name.to_upper() + "  ·  " + \
			Fit.energy_text(_factory.stats_of(ship["class_id"], ship["variant_id"], loadout))
	_preview.selected_hardpoint = _pick.get_slice(":", 1).get_slice("/", 0) if _pick.begins_with("w") else ""
	_preview.show_ship(ship["class_id"], ship["variant_id"], ship["faction"], loadout)
	_build_weapons(def, loadout)
	_clear(_side)
	if _pick == "":
		_build_parts(def, loadout)
	else:
		_build_picker(def, loadout)
	_status.text = _result if ship["controlled"] else UITokens.FLEET_TEXT_NOT_FLOWN


func _build_list() -> void:
	_clear(_rows)
	for ship: Dictionary in _ships:
		var def := ContentRegistry.get_ship(ship["class_id"])
		if def == null:
			continue
		var thumb := ShipPreview.new()
		thumb.interactive = false
		thumb.custom_minimum_size = Vector2.ONE * UITokens.FLEET_THUMB_PX
		var s := _factory.stats_of(ship["class_id"], ship["variant_id"], ship["loadout"])
		var b := _button(UITokens.FLEET_TEXT_LOADOUT, open_loadout.bind(int(ship["ship_id"])))
		b.disabled = def.kit.is_empty() or not def.default_loadout.has("core")
		var right: Array[Control] = [b, _button(UITokens.FLEET_TEXT_HOLD, open_hold.bind(int(ship["ship_id"])))]
		_rows.add_child(RowCard.make(thumb, def.display_name.to_upper(), UITokens.FLEET_TEXT_ROW % [String(def.size_class), int(s.get("hp", 0)),
				int(s.get("mass", 0)), int(s.get("cargo_volume", 0)), int(s.get("max_speed", 0))], right, ship["controlled"]))
		thumb.show_ship(ship["class_id"], ship["variant_id"], ship["faction"], ship["loadout"])


## Items of one docked ship and of station storage, with a move button each (system-loadout.md §8).
func _build_hold(ship: Dictionary) -> void:
	_clear(_rows)
	var id := int(ship["ship_id"])
	var back := _button(UITokens.FLEET_TEXT_BACK, open_hold.bind(0))
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_rows.add_child(back)
	var cargo: Dictionary = ship.get("cargo", {})
	var def := ContentRegistry.get_ship(ship["class_id"])
	_rows.add_child(_label(UITokens.FLEET_TEXT_HOLD_HEAD % [def.display_name.to_upper(),
			str(Cargo.volume(cargo, ContentRegistry.goods)), str(ship.get("hold", 0.0))], UITokens.TEXT_MUTED))
	_item_rows(cargo, UITokens.FLEET_TEXT_TO_STORAGE, id, 0)
	_rows.add_child(_label(UITokens.FLEET_TEXT_STORAGE, UITokens.TEXT_MUTED))
	_item_rows(_storage, UITokens.FLEET_TEXT_TO_HOLD, 0, id)
	_rows.add_child(_label(_result, UITokens.TEXT_PRIMARY))


func _item_rows(items: Dictionary, action: String, from: int, to: int) -> void:
	var n := 0
	for item: String in items:
		if not Cargo.is_item(item):
			continue
		n += 1
		var right: Array[Control] = [_button(action, func() -> void: GameEventBus.request_item_move.emit(_key, from, to, item, 1))]
		_rows.add_child(RowCard.make(RowCard.icon(Fit.item_icon(item), UITokens.ECON_CARD_ICON_PX),
				UITokens.MARKET_TEXT_ITEM_ROW % [Fit.item_name(item), int(items[item])], Fit.item_text(item), right))
	if n == 0:
		_rows.add_child(_label(UITokens.FLEET_TEXT_NO_ITEMS, UITokens.TEXT_MUTED))


func _build_weapons(def: ShipDefinition, loadout: Dictionary) -> void:
	_clear(_weapons)
	_weapons.add_child(_label(UITokens.FLEET_TEXT_WEAPONS, UITokens.TEXT_MUTED))
	var mounts := Fit.hardpoints(def, loadout)
	var n := 0
	for hp_id: String in mounts:
		n += 1
		var id: String = loadout.get("weapons", {}).get(hp_id, "")
		var text := "%d  %s\n%s" % [n, String(mounts[hp_id]).to_upper(), _name_of(id)]
		_weapons.add_child(_button(text, _open_pick.bind("weapon:" + hp_id), _pick == "weapon:" + hp_id))
		var weapon := ContentRegistry.get_weapon(id)
		for slot: Dictionary in (weapon.module_slots if weapon != null else []):
			var place := "wmod:%s/%s" % [hp_id, slot["id"]]
			var fitted: String = loadout.get("weapon_modules", {}).get(place.get_slice(":", 1), "")
			_weapons.add_child(_button("  %s: %s" % [String(slot["type"]).to_upper(), _name_of(fitted)],
					_open_pick.bind(place), _pick == place))


func _build_parts(def: ShipDefinition, loadout: Dictionary) -> void:
	_side.add_child(_label(UITokens.FLEET_TEXT_PARTS, UITokens.TEXT_MUTED))
	var slots: Dictionary = Fit.module_slots(def, loadout)
	var parts := Fit.parts(def, loadout)
	for position: String in parts:
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_PASS
		box.mouse_entered.connect(_preview.highlight.bind(position))
		_side.add_child(box)
		var head := HBoxContainer.new()
		box.add_child(head)
		var first := String(parts[position].values()[0])
		var label := _part_name(def, position, first.get_slice("_", first.get_slice_count("_") - 1))
		var name_button := _button(label, _open_pick.bind("part:" + position))
		name_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_button.mouse_entered.connect(_preview.highlight.bind(position))
		head.add_child(name_button)
		head.add_child(_button(UITokens.FLEET_TEXT_SWAP, _open_pick.bind("part:" + position)))
		var row := HFlowContainer.new()
		box.add_child(row)
		for node_name: String in parts[position].values():
			for slot: Dictionary in def.part_stats.get(node_name, {}).get("module_slots", []):
				if not slots.has(slot["id"]):
					continue
				var id: String = loadout.get("modules", {}).get(slot["id"], "")
				var b := _button("", _open_pick.bind("module:" + slot["id"]))
				b.custom_minimum_size = Vector2.ONE * UITokens.FLEET_SLOT_PX
				b.tooltip_text = "%s: %s" % [" / ".join(slot["categories"]).to_upper(), _name_of(id)]
				var icon := _icon_of(id)
				if icon != null:
					b.icon = icon
					b.expand_icon = true
				else:   # no picture: the first letters of the category, dim when empty
					b.text = String(slot["categories"][0]).left(3).to_upper()
					b.modulate.a = 1.0 if id != "" else 0.5
				b.mouse_entered.connect(_preview.highlight.bind(position))
				row.add_child(b)


## Module selection view: the fitted item on top, OWNED / FOR SALE below.
func _build_picker(def: ShipDefinition, loadout: Dictionary) -> void:
	_side.add_child(_button(UITokens.FLEET_TEXT_CANCEL, _open_pick.bind("")))
	var fitted := _fitted(def, loadout)
	_side.add_child(_label(_name_of(fitted), UITokens.TEXT_PRIMARY))
	var about := _about(def, fitted)
	if about != "":
		_side.add_child(_label(about, UITokens.TEXT_SECONDARY))
	var kind := _pick.get_slice(":", 0)
	var flown: bool = _ship()["controlled"]
	if fitted != "" and kind in ["module", "weapon", "wmod"]:
		var remove := _button(UITokens.FLEET_TEXT_REMOVE, _fit.bind(""))
		remove.disabled = not flown
		_side.add_child(remove)
	var tabs := HBoxContainer.new()
	_side.add_child(tabs)
	tabs.add_child(_button(UITokens.FLEET_TEXT_OWNED, _set_sale.bind(false), not _sale_tab))
	tabs.add_child(_button(UITokens.FLEET_TEXT_SALE, _set_sale.bind(true), _sale_tab))
	var ids := pick_items(_sale_tab)
	if ids.is_empty():
		_side.add_child(_label(UITokens.FLEET_TEXT_NONE, UITokens.TEXT_MUTED))
	for id in ids:
		var res := Fit.check(def, loadout, _pick, _fit_id(id))
		var row := HBoxContainer.new()
		_side.add_child(row)
		var icon := _icon_of(id)
		if icon != null:
			var pic := TextureRect.new()
			pic.texture = icon
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.custom_minimum_size = Vector2.ONE * UITokens.FLEET_SLOT_PX
			row.add_child(pic)
		var text := _label(_name_of(id) + ("  x%d" % _owned(id) if not _sale_tab else ""), UITokens.TEXT_PRIMARY)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var change := _change(def, loadout, res["loadout"]) if res["ok"] else _reason(res["reason"])
		_side.add_child(_label(change, UITokens.TEXT_SECONDARY))
		var b := _button(UITokens.FLEET_TEXT_BUY % Fit.price(id), _buy.bind(id)) if _sale_tab \
				else _button(UITokens.FLEET_TEXT_FIT, _fit.bind(id))
		b.disabled = not flown or not res["ok"]
		_side.add_child(b)


# ─── Items ───────────────────────────────────────────────────────────────────

## Item ids that can go to the picker's place, without the fitted one.
func _candidates(def: ShipDefinition, loadout: Dictionary) -> Array:
	var kind := _pick.get_slice(":", 0)
	var at := _pick.get_slice(":", 1)
	var out: Array = []
	match kind:
		"module", "wmod":
			out = ContentRegistry.modules.keys()
		"weapon":
			out = ContentRegistry.weapons.keys()
		"core":
			out = ContentRegistry.cores.keys()
		"part":
			for slot: Dictionary in def.kit.get("slots", []):
				if slot["parts"].keys()[0] == at:
					out = slot["ids"].map(func(id: String) -> String: return "%s/%s/%s" % [_ship()["class_id"], at, id])
	out.erase(_fitted(def, loadout))
	return out


func _fitted(def: ShipDefinition, loadout: Dictionary) -> String:
	var kind := _pick.get_slice(":", 0)
	var at := _pick.get_slice(":", 1)
	match kind:
		"module":
			return loadout.get("modules", {}).get(at, "")
		"weapon":
			return loadout.get("weapons", {}).get(at, "")
		"wmod":
			return loadout.get("weapon_modules", {}).get(at, "")
		"core":
			return loadout.get("core", "")
	var node := String(Fit.parts(def, loadout).get(at, {}).values()[0])
	return "%s/%s/%s" % [_ship()["class_id"], at, node.get_slice("_", node.get_slice_count("_") - 1)]


## Fit.check takes a part id without its "<class>/<position>/" prefix.
func _fit_id(item_id: String) -> String:
	return item_id.get_slice("/", item_id.get_slice_count("/") - 1)


func _item(id: String) -> Resource:
	for found: Resource in [ContentRegistry.modules.get(id), ContentRegistry.weapons.get(id), ContentRegistry.cores.get(id)]:
		if found != null:
			return found
	return null


func _name_of(id: String) -> String:
	if id == "":
		return UITokens.FLEET_TEXT_EMPTY
	if id.count("/") == 2:
		return _part_name(ContentRegistry.get_ship(id.get_slice("/", 0)), id.get_slice("/", 1), id.get_slice("/", 2))
	var item := _item(id)
	return String(item.display_name).to_upper() if item != null else id.to_upper()


func _part_name(def: ShipDefinition, position: String, part_id: String) -> String:
	return Fit.part_name(def, position, part_id)


func _icon_of(id: String) -> Texture2D:
	return Fit.item_icon(id)


## Description and effects of the fitted item.
func _about(def: ShipDefinition, id: String) -> String:
	var lines: Array[String] = []
	var stats := {}
	var item := _item(id)
	if item != null:
		if "description" in item and item.description != "":
			lines.append(item.description)
		var own: Variant = item.get("stats")
		if own != null:
			stats = own.duplicate()
		if item is ModuleDefinition:
			if item.power_draw > 0.0:
				stats["power_draw"] = item.power_draw
			for c: Dictionary in item.changes:
				lines.append("%s %s %s" % [String(c["value"]).replace("_", " ").to_upper(), String(c["operation"]).to_upper(), str(c["amount"])])
	elif id.count("/") == 2:
		for node_name: String in Fit.parts(def, {"parts": {id.get_slice("/", 1): id.get_slice("/", 2)}})[id.get_slice("/", 1)].values():
			var entry: Dictionary = def.part_stats.get(node_name, {})
			for stat: String in entry:
				if not Fit.PART_KEYS.has(stat):
					stats[stat] = float(stats.get(stat, 0.0)) + float(entry[stat])
	for stat: String in stats:
		lines.append("%s %s" % [stat.replace("_", " ").to_upper(), str(stats[stat])])
	return "\n".join(lines)


## The ship stats that a fit changes, "NAME old → new".
func _change(def: ShipDefinition, old: Dictionary, next: Dictionary) -> String:
	var ship := _ship()
	var a := _factory.stats_of(ship["class_id"], ship["variant_id"], old)
	var b := _factory.stats_of(ship["class_id"], ship["variant_id"], next)
	var lines: Array[String] = []
	for stat: String in b.merged(a):
		var was: Variant = a.get(stat, 0.0)
		var now: Variant = b.get(stat, 0.0)
		if (now is float or now is int) and not is_equal_approx(float(was), float(now)):
			lines.append("%s %s → %s" % [stat.replace("_", " ").to_upper(), str(was), str(now)])
	return "\n".join(lines)


# ─── Actions ─────────────────────────────────────────────────────────────────

func _ship() -> Dictionary:
	return _entry(_open_id)


func _entry(ship_id: int) -> Dictionary:
	for ship: Dictionary in _ships:
		if int(ship["ship_id"]) == ship_id:
			return ship
	return {}


## Items the open ship can fit: station storage plus its own hold.
func _owned(id: String) -> int:
	return int(_storage.get(id, 0)) + int(_ship().get("cargo", {}).get(id, 0))


func _close() -> void:
	_open_id = 0
	_hold_id = 0
	_pick = ""
	_rebuild()


func _open_pick(place: String) -> void:
	_pick = place
	_sale_tab = false
	_result = ""
	_rebuild()


func _set_sale(on: bool) -> void:
	_sale_tab = on
	_rebuild()


func _fit(item_id: String) -> void:
	GameEventBus.request_fit.emit(_key, _open_id, _pick, item_id)


func _buy(item_id: String) -> void:
	_buying = {"place": _pick, "item_id": item_id}
	GameEventBus.request_outfit_buy.emit(_key, item_id, 1)


func _on_result(kind: StringName, ok: bool, reason: String, _info: Dictionary) -> void:
	if kind != &"outfit" and kind != &"fit":
		return
	_result = "" if ok else _reason(reason)
	if kind == &"outfit" and ok and not _buying.is_empty():
		var buy := _buying
		_buying = {}
		GameEventBus.request_fit.emit.call_deferred(_key, _open_id, buy["place"], buy["item_id"])
		return
	_buying = {}
	if ok:
		_pick = ""
	if is_node_ready():
		_rebuild()


func _reason(reason: String) -> String:
	return String(UITokens.FLEET_REASON_TEXT.get(reason,
			UITokens.ECONOMY_REASON_TEXT.get(reason, reason.replace("_", " ").to_upper())))


# ─── Widgets ─────────────────────────────────────────────────────────────────

func _label(text: String, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UITokens.apply_font_data(l, UITokens.SIZE_DATA_SMALL)
	return l


func _button(text: String, pressed: Callable, on: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	UITokens.style_button(b, on)
	b.pressed.connect(pressed, CONNECT_DEFERRED)   # the press rebuilds the button's own column
	return b


func _scroll(parent: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UITokens.style_scroll(scroll)
	parent.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	scroll.add_child(box)
	return scroll


func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
