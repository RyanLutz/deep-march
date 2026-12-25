extends VBoxContainer
class_name MarketTab

## MARKET tab of the station screen (system-economy.md §10). Client UI only. Lives as long as the
## StationScreen (it is taken out of the tab area, not freed, so rows, selection and a pending
## request survive a tab change). Listens to market_snapshot, wallet_changed, cargo_changed and
## economy_result; sends request_trade. The server price is final: the totals shown are
## estimates (units x the one-unit price of the row).

const EPS := 0.0001

var _key: String = ""
var _waiting: bool = false
var _rows: Array = []
var _credits: int = -1
var _used: float = 0.0
var _capacity: float = 0.0
var _cargo: Dictionary = {}
var _selected: String = ""
var _amount: int = 1
var _max_mode: bool = false
var _pending: bool = false
var _result: String = ""
var _ships: Array = []
var _storage: Dictionary = {}
var _show_items: bool = false

var _goods_box: VBoxContainer
var _items_box: ScrollContainer
var _item_rows: VBoxContainer
var _tabs: Array[Button] = []
var _table: VBoxContainer
var _field: LineEdit
var _buy: Button
var _sell: Button
var _line: Label
var _status: Label


func _ready() -> void:
	add_theme_constant_override("separation", UITokens.SPACE_SM)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var tabs := HBoxContainer.new()
	add_child(tabs)
	for i in 2:
		var t := Button.new()
		t.text = [UITokens.MARKET_TEXT_GOODS, UITokens.MARKET_TEXT_ITEMS][i]
		t.pressed.connect(show_items.bind(i == 1))
		tabs.add_child(t)
		_tabs.append(t)
	_goods_box = VBoxContainer.new()
	_goods_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_goods_box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	add_child(_goods_box)
	_items_box = ScrollContainer.new()
	_items_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_items_box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_items_box)
	_item_rows = VBoxContainer.new()
	_item_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_box.add_child(_item_rows)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 0)
	var pad := Control.new()
	pad.custom_minimum_size.x = UITokens.SPACE_MD + UITokens.ECON_ICON_PX + UITokens.SPACE_SM
	head.add_child(pad)
	for i in UITokens.ECON_COLS.size():
		head.add_child(_cell(UITokens.ECON_COLS[i], i, UITokens.TEXT_MUTED))
	_goods_box.add_child(head)
	_table = VBoxContainer.new()
	_table.add_theme_constant_override("separation", UITokens.SPACE_2XS)
	var scroll := ScrollContainer.new()   # the rows scroll, so BACK / UNDOCK stay on screen
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_goods_box.add_child(scroll)
	_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_table)

	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", UITokens.SPACE_SM)
	_goods_box.add_child(act)
	var lab := _label(UITokens.ECON_TEXT_AMOUNT, UITokens.TEXT_MUTED)
	act.add_child(lab)
	for n in [1, 10]:
		var b := Button.new()
		b.text = str(n)
		UITokens.style_button(b)
		b.pressed.connect(_set_amount.bind(n))
		act.add_child(b)
	var mx := Button.new()
	mx.text = UITokens.ECON_BUTTON_MAX
	UITokens.style_button(mx)
	mx.pressed.connect(_set_max)
	act.add_child(mx)
	_field = LineEdit.new()
	_field.custom_minimum_size.x = UITokens.ECON_FIELD_WIDTH
	_field.placeholder_text = UITokens.ECON_BUTTON_MAX
	UITokens.style_field(_field)
	# No more digits than the largest allowed trade (the server checks the value too).
	_field.max_length = str(ContentRegistry.get_economy_config().max_trade_units).length()
	_field.text_changed.connect(_on_field_changed)
	act.add_child(_field)
	_buy = Button.new()
	_buy.text = UITokens.ECON_BUTTON_BUY
	UITokens.style_button(_buy, true)
	_buy.pressed.connect(_trade.bind(&"buy"))
	act.add_child(_buy)
	_sell = Button.new()
	_sell.text = UITokens.ECON_BUTTON_SELL
	UITokens.style_button(_sell, true)
	_sell.pressed.connect(_trade.bind(&"sell"))
	act.add_child(_sell)

	_line = _label("", UITokens.TEXT_SECONDARY)
	_goods_box.add_child(_line)
	_status = _label("", UITokens.TEXT_PRIMARY)
	add_child(_status)

	GameEventBus.market_snapshot.connect(_on_snapshot)
	GameEventBus.wallet_changed.connect(_on_wallet)
	GameEventBus.cargo_changed.connect(_on_cargo)
	GameEventBus.economy_result.connect(_on_result)
	_field.text = "1"
	show_items(_show_items)
	_rebuild()


func _label(text: String, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", colour)
	UITokens.apply_font_data(l, UITokens.SIZE_DATA_SMALL)
	return l


func _cell(text: String, col: int, colour: Color) -> Label:
	var l := _label(text, colour)
	l.custom_minimum_size.x = UITokens.ECON_COL_WIDTHS[col]
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if col == 0 else HORIZONTAL_ALIGNMENT_RIGHT
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ─── Context from the StationScreen ──────────────────────────────────────────

## Called on every dock_state_changed of the controlled ship while docked.
func set_context(key: String, waiting: bool) -> void:
	if key != _key:
		_key = key
		_rows = []
		_selected = ""
		_pending = false
		_result = ""
	_waiting = waiting
	if is_node_ready():
		_rebuild()


## The docked info: items and goods of all own docked ships, and station storage.
func set_info(info: Dictionary) -> void:
	_ships = (info.get("ships", []) as Array).duplicate(true)
	_storage = (info.get("storage", {}) as Dictionary).duplicate()
	if is_node_ready():
		_rebuild()


func show_items(on: bool) -> void:
	_show_items = on
	_goods_box.visible = not on
	_items_box.visible = on
	for i in _tabs.size():
		UITokens.style_button(_tabs[i], (i == 1) == on)


## {item id: count} over station storage and the holds of all own docked ships.
func owned_items() -> Dictionary:
	var out := _storage.duplicate()
	for ship: Dictionary in _ships:
		var cargo: Dictionary = ship.get("cargo", {})
		for id: String in cargo:
			if not ContentRegistry.goods.has(id):
				out[id] = int(out.get(id, 0)) + int(cargo[id])
	return out


## Sells one, from storage first, then from a hold.
func sell_item(item_id: String) -> void:
	var source := 0
	if int(_storage.get(item_id, 0)) < 1:
		for ship: Dictionary in _ships:
			if int(ship.get("cargo", {}).get(item_id, 0)) > 0:
				source = int(ship["ship_id"])
				break
	GameEventBus.request_outfit_sell.emit(_key, source, item_id, 1)


func _rebuild_items() -> void:
	for c in _item_rows.get_children():
		_item_rows.remove_child(c)
		c.queue_free()
	var items := owned_items()
	var fraction := ContentRegistry.get_economy_config().outfit_sell_fraction
	for id: String in items:
		var row := HBoxContainer.new()
		_item_rows.add_child(row)
		var text := _label(UITokens.MARKET_TEXT_ITEM_ROW % [Fit.item_name(id), int(items[id])], UITokens.TEXT_PRIMARY)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var unit := roundi(Fit.price(id) * fraction)
		var b := Button.new()
		b.text = UITokens.MARKET_TEXT_SELL_ITEM % unit
		UITokens.style_button(b)
		b.disabled = unit <= 0 or _waiting
		b.pressed.connect(sell_item.bind(id), CONNECT_DEFERRED)
		row.add_child(b)
	if items.is_empty():
		_item_rows.add_child(_label(UITokens.FLEET_TEXT_NO_ITEMS, UITokens.TEXT_MUTED))


# ─── Read-only getters (tests) ───────────────────────────────────────────────

func row_goods() -> Array[String]:
	var out: Array[String] = []
	for r in _rows:
		out.append(String(r["good"]))
	return out


func row_text(good: String) -> String:
	for c in _table.get_children():
		if c.has_meta("good") and c.get_meta("good") == good:
			var parts: Array[String] = []
			for l in c.get_child(0).get_children():
				parts.append((l as Label).text)
			return " ".join(parts)
	return ""


func line_text() -> String:
	return _line.text


func status_text() -> String:
	return _status.text


func is_pending() -> bool:
	return _pending


func buy_disabled() -> bool:
	return _buy.disabled


func sell_disabled() -> bool:
	return _sell.disabled


func select_good(good: String) -> void:
	_selected = good
	_rebuild()


func set_amount(n: int) -> void:
	_set_amount(n)


func press_max() -> void:
	_set_max()


## Largest amount that fits for a side (system-economy.md §10) and why it stops there.
func max_units(side: StringName) -> int:
	return int(_limit(side)["max"])


# ─── Rules ───────────────────────────────────────────────────────────────────

func _row() -> Dictionary:
	for r in _rows:
		if String(r["good"]) == _selected:
			return r
	return {}


## Units of a good in the holds of all own docked ships (what SELL can use).
func _held(good: String) -> int:
	if _ships.is_empty():
		return int(_cargo.get(good, 0))
	var n := 0
	for ship: Dictionary in _ships:
		n += int(ship.get("cargo", {}).get(good, 0))
	return n


## {"max": int, "reason": String}: the largest amount and the reason text for the limit that binds.
func _limit(side: StringName) -> Dictionary:
	var r := _row()
	if r.is_empty():
		return {"max": 0, "reason": ""}
	var good := String(r["good"])
	if side == &"sell":
		var held := _held(good)
		var room := maxi(int(r["capacity"]) - int(r["stock"]), 0)
		if held <= 0:
			return {"max": 0, "reason": UITokens.ECONOMY_REASON_TEXT["no_cargo"]}
		if room <= 0:
			return {"max": 0, "reason": UITokens.ECONOMY_REASON_TEXT["station_full"]}
		if held <= room:
			return {"max": held, "reason": UITokens.ECON_TEXT_NOT_ENOUGH_HELD % held}
		return {"max": room, "reason": UITokens.ECONOMY_REASON_TEXT["station_full"]}
	var def: GoodDefinition = ContentRegistry.get_good(StringName(good))
	var vol: float = maxf(def.volume, EPS) if def != null else 1.0
	var by_stock := int(r["stock"])
	var by_hold := maxi(int(floor((_capacity - _used) / vol + EPS)), 0)
	var price := maxi(int(r["buy_price"]), 1)
	var by_cash := maxi(_credits, 0) / price
	var m := mini(by_stock, mini(by_hold, by_cash))
	var why := ""
	if by_stock == m:
		why = UITokens.ECONOMY_REASON_TEXT["no_stock"] if m == 0 else UITokens.ECON_TEXT_NOT_ENOUGH_STOCK % m
	elif by_hold == m:
		why = UITokens.ECONOMY_REASON_TEXT["hold_full"]
	else:
		why = UITokens.ECONOMY_REASON_TEXT["no_credits"]
	return {"max": m, "reason": why}


func _units(side: StringName) -> int:
	return max_units(side) if _max_mode else _amount


## "" when the side can be sent, else the reason text.
func _blocked(side: StringName) -> String:
	if _waiting:
		return UITokens.ECON_TEXT_WAITING
	if _pending:
		return UITokens.ECON_TEXT_PENDING
	if _row().is_empty():
		return ""
	var lim := _limit(side)
	var n := _units(side)
	if n < 1:
		return lim["reason"] if _max_mode or int(lim["max"]) < 1 else UITokens.ECON_TEXT_ENTER_AMOUNT
	if n > int(lim["max"]):
		return lim["reason"]
	return ""


# ─── Input ───────────────────────────────────────────────────────────────────

func _set_amount(n: int) -> void:
	_max_mode = false
	_amount = n
	_field.text = str(n)
	_update()


func _set_max() -> void:
	_max_mode = true
	_field.text = ""
	_update()


func _on_field_changed(text: String) -> void:
	var digits := ""
	for ch in text:
		if ch >= "0" and ch <= "9":
			digits += ch
	if digits != text:
		_field.text = digits
		_field.caret_column = digits.length()
	_max_mode = false
	_amount = int(digits) if digits != "" else 0
	_update()


func _select(good: String) -> void:
	_selected = good
	_rebuild()


func _trade(side: StringName) -> void:
	if _row().is_empty() or _blocked(side) != "":
		return
	_pending = true
	_result = ""
	GameEventBus.request_trade.emit(_key, StringName(_selected), _units(side), side)
	_update()


# ─── Events ──────────────────────────────────────────────────────────────────

func _on_snapshot(key: String, rows: Array, _tick_in_sec: float) -> void:
	if key != _key:
		return
	_rows = rows
	if _selected != "" and _row().is_empty():
		_selected = ""
	if is_node_ready():
		_rebuild()


func _on_wallet(balance: int) -> void:
	_credits = balance
	if is_node_ready():
		_update()


func _on_cargo(_ship_id: int, cargo: Dictionary, used: float, capacity: float) -> void:
	_cargo = {}
	for g in cargo:
		_cargo[String(g)] = int(cargo[g])
	_used = used
	_capacity = capacity
	if is_node_ready():
		_rebuild()


func _on_result(kind: StringName, ok: bool, reason: String, info: Dictionary) -> void:
	if kind == &"outfit" and _show_items:
		_status.text = "" if ok else String(UITokens.ECONOMY_REASON_TEXT.get(reason, reason.replace("_", " ").to_upper()))
	if kind != &"trade":
		return
	_pending = false
	if ok:
		var def: GoodDefinition = ContentRegistry.get_good(StringName(String(info.get("good", ""))))
		var gname := (def.display_name if def != null else String(info.get("good", ""))).to_upper()
		var fmt: String = UITokens.ECON_TEXT_BOUGHT if info.get("side", &"") == &"buy" else UITokens.ECON_TEXT_SOLD
		_result = fmt % [int(info.get("units", 0)), gname, str(int(info.get("total", 0)))]
	else:
		_result = String(UITokens.ECONOMY_REASON_TEXT.get(reason, reason.replace("_", " ").to_upper()))
	_update()


# ─── Text ────────────────────────────────────────────────────────────────────

func _rebuild() -> void:
	for c in _table.get_children():
		_table.remove_child(c)
		c.queue_free()
	for r in _rows:
		_table.add_child(_make_row(r))
	if _rows.is_empty():
		_table.add_child(_label(UITokens.ECON_TEXT_NO_ROWS, UITokens.TEXT_MUTED))
	_rebuild_items()
	_update()


func _make_row(r: Dictionary) -> Button:
	var good := String(r["good"])
	var def: GoodDefinition = ContentRegistry.get_good(StringName(good))
	var b := Button.new()
	b.custom_minimum_size.y = UITokens.ECON_ROW_HEIGHT
	b.set_meta("good", good)
	UITokens.style_button(b, good == _selected)
	b.pressed.connect(_select.bind(good))
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = UITokens.SPACE_MD + UITokens.ECON_ICON_PX + UITokens.SPACE_SM
	hb.add_theme_constant_override("separation", 0)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	if def != null and def.icon != null:
		var pic := TextureRect.new()
		pic.texture = def.icon
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.offset_left = UITokens.SPACE_MD   # offsets, not position: PhysicsOnlyCheck counts position writes
		pic.offset_top = (UITokens.ECON_ROW_HEIGHT - UITokens.ECON_ICON_PX) * 0.5
		pic.size = Vector2.ONE * UITokens.ECON_ICON_PX
		b.add_child(pic)
	var gname := (def.display_name if def != null else good).to_upper()
	var held := _held(good)
	var cells: Array[String] = [gname, str(int(r["stock"])), _flow(int(r["supply"]), true), _flow(int(r["demand"]), false),
			str(int(r["buy_price"])), str(int(r["sell_price"])), str(held) if held > 0 else UITokens.ECON_TEXT_NONE]
	for i in cells.size():
		hb.add_child(_cell(cells[i], i, UITokens.TEXT_PRIMARY if i != 0 or good == _selected else UITokens.TEXT_SECONDARY))
	return b


## Per-tick flow with a sign: supply +n, demand -n (U+2212). A zero shows a dash.
func _flow(n: int, plus: bool) -> String:
	if n == 0:
		return UITokens.ECON_TEXT_NONE
	return ("+%d" if plus else "−%d") % n


func _update() -> void:
	if _buy == null:
		return
	var rb := _blocked(&"buy")
	var rs := _blocked(&"sell")
	var has_row := not _row().is_empty()
	_buy.disabled = not has_row or rb != ""
	_sell.disabled = not has_row or rs != ""
	if not has_row:
		_line.text = ""
	else:
		var r := _row()
		var nb := _units(&"buy")
		var ns := _units(&"sell")
		var text := UITokens.ECON_TEXT_ESTIMATE % [nb * int(r["buy_price"]), ns * int(r["sell_price"])]
		var why: Array[String] = []
		if rb != "":
			why.append(UITokens.ECON_TEXT_BLOCKED % [UITokens.ECON_BUTTON_BUY, rb])
		if rs != "":
			why.append(UITokens.ECON_TEXT_BLOCKED % [UITokens.ECON_BUTTON_SELL, rs])
		_line.text = text if why.is_empty() else text + "\n" + " · ".join(why)
	_status.text = _result

