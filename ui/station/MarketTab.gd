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
var _goods: Dictionary = {}    # goods in station storage; SELL uses them after the holds
var _view: int = 0             # 0 goods, 1 items, 2 contracts, 3 remembered prices
var _offers: Array = []
var _accepted: Array = []
var _seen: Array = []
var _board_boxes: Array[ScrollContainer] = []

var _goods_box: HBoxContainer
var _items_box: ScrollContainer
var _item_rows: VBoxContainer
var _tabs: Array[Button] = []
var _table: VBoxContainer
var _field: LineEdit
var _buy: Button
var _sell: Button
var _line: Label
var _detail: VBoxContainer
var _d_icon: TextureRect
var _d_name: Label
var _d_text: Label
var _d_prices: HBoxContainer
var _d_stock: StatBar
var _d_best: Label
var _status: Label


func _ready() -> void:
	add_theme_constant_override("separation", UITokens.SPACE_SM)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", UITokens.SPACE_SM)
	add_child(tabs)
	for i in 4:
		var t := Button.new()
		t.text = [UITokens.MARKET_TEXT_GOODS, UITokens.MARKET_TEXT_ITEMS, UITokens.MARKET_TEXT_CONTRACTS, UITokens.MARKET_TEXT_PRICES][i]
		t.pressed.connect(show_view.bind(i))
		tabs.add_child(t)
		_tabs.append(t)
	_goods_box = HBoxContainer.new()
	_goods_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_goods_box.add_theme_constant_override("separation", UITokens.SPACE_LG)
	add_child(_goods_box)
	_items_box = _scroll(self)
	_item_rows = _items_box.get_child(0)
	for i in 2:   # contracts, prices
		_board_boxes.append(_scroll(self))
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", UITokens.SPACE_SM)
	_goods_box.add_child(left)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 0)
	left.add_child(head)
	var pad := Control.new()
	pad.custom_minimum_size.x = UITokens.SPACE_MD + UITokens.ECON_ICON_PX + UITokens.SPACE_SM
	head.add_child(pad)
	for i in UITokens.ECON_COLS.size():
		head.add_child(_cell(UITokens.ECON_COLS[i], i, UITokens.TEXT_MUTED))
	var end := Control.new()
	end.custom_minimum_size.x = UITokens.SPACE_MD + UITokens.SPACE_SM + UITokens.SPACE_XS   # row margin, scrollbar gap, scrollbar
	head.add_child(end)
	_table = _scroll(left).get_child(0)   # the rows scroll, so BACK / UNDOCK stay on screen
	_table.add_theme_constant_override("separation", UITokens.SPACE_2XS)
	_build_detail()

	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", UITokens.SPACE_SM)
	_detail.add_child(act)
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
	_field.placeholder_text = UITokens.ECON_BUTTON_MAX
	UITokens.style_field(_field)
	# No more digits than the largest allowed trade (the server checks the value too).
	_field.max_length = str(ContentRegistry.get_economy_config().max_trade_units).length()
	_field.text_changed.connect(_on_field_changed)
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act.add_child(_field)
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", UITokens.SPACE_SM)
	_detail.add_child(sides)
	_buy = Button.new()
	_buy.text = UITokens.ECON_BUTTON_BUY
	UITokens.style_button(_buy, true)
	_buy.pressed.connect(_trade.bind(&"buy"))
	_buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sides.add_child(_buy)
	_sell = Button.new()
	_sell.text = UITokens.ECON_BUTTON_SELL
	UITokens.style_button(_sell, true)
	_sell.pressed.connect(_trade.bind(&"sell"))
	_sell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sides.add_child(_sell)

	_line = _label("", UITokens.TEXT_SECONDARY)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(_line)
	_status = _label("", UITokens.TEXT_PRIMARY)
	add_child(_status)

	GameEventBus.market_snapshot.connect(_on_snapshot)
	GameEventBus.wallet_changed.connect(_on_wallet)
	GameEventBus.cargo_changed.connect(_on_cargo)
	GameEventBus.economy_result.connect(_on_result)
	GameEventBus.trade_board.connect(_on_board)
	GameEventBus.trade_notice.connect(func(text: String) -> void:
		GameEventBus.toast_requested.emit(&"trade", &"warning", text, false))
	_field.text = "1"
	show_view(_view)
	_rebuild()


## Detail panel of the selected good; the amount row and the buttons are added below it.
func _build_detail() -> void:
	var panel := PanelContainer.new()
	var box := UITokens.panel_style(true)
	box.set_content_margin_all(UITokens.SPACE_MD)
	panel.add_theme_stylebox_override("panel", box)
	panel.custom_minimum_size.x = UITokens.ECON_DETAIL_W
	_goods_box.add_child(panel)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", UITokens.SPACE_SM)
	panel.add_child(_detail)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UITokens.SPACE_MD)
	_detail.add_child(top)
	_d_icon = RowCard.icon(null, UITokens.ECON_DETAIL_ICON_PX)
	top.add_child(_d_icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(text)
	_d_name = _label("", UITokens.TEXT_PRIMARY)
	UITokens.apply_font_label_weight(_d_name, UITokens.SIZE_LABEL, UITokens.WEIGHT_STRONG)
	text.add_child(_d_name)
	_d_text = _label("", UITokens.TEXT_SECONDARY)
	_d_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(_d_text)
	_d_prices = HBoxContainer.new()
	_detail.add_child(_d_prices)
	_d_stock = StatBar.new()
	_detail.add_child(_d_stock)
	_d_stock.set_header(UITokens.ECON_TEXT_STOCK)
	_d_stock.set_fill_color(UITokens.ACCENT_DIM)
	_d_best = _label("", UITokens.TEXT_MUTED)
	_d_best.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(_d_best)
	var space := Control.new()   # the trade controls stay at the bottom
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.add_child(space)


func _fill_detail(r: Dictionary) -> void:
	_detail.visible = not r.is_empty()
	if r.is_empty():
		return
	var def: GoodDefinition = ContentRegistry.get_good(StringName(_selected))
	_d_icon.texture = def.icon if def != null else null
	_d_icon.visible = _d_icon.texture != null
	_d_name.text = _good_name(_selected)
	_d_text.text = "%s\n%s" % [def.description, UITokens.ECON_TEXT_EACH % str(def.volume)] if def != null else ""
	_clear(_d_prices)
	for side: StringName in [&"buy", &"sell"]:
		var price := int(r["%s_price" % side])
		var value := UITokens.ECON_TEXT_CR % price
		if def != null and def.base_price > 0:
			value += "  " + UITokens.ECON_TEXT_VS_BASE % roundi((float(price) / def.base_price - 1.0) * 100.0)
		var s := RowCard.stat(UITokens.ECON_BUTTON_BUY if side == &"buy" else UITokens.ECON_BUTTON_SELL, value, _price_colour(_selected, price, side))
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for l: Label in s.get_children():
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_d_prices.add_child(s)
	_d_stock.set_ratio(float(r["stock"]) / maxf(float(r["capacity"]), 1.0))
	_d_stock.set_value_text(UITokens.ECON_TEXT_OF % [int(r["stock"]), int(r["capacity"])])
	var best := _best_price(_selected, &"sell", _key)
	var gain := int(best.get("price", 0)) - int(r["buy_price"])
	_d_best.text = UITokens.ECON_TEXT_NO_SALE if best.is_empty() else UITokens.ECON_TEXT_BEST_SALE % [best["price"], best["name"], gain]
	_d_best.add_theme_color_override("font_color", UITokens.STATUS_SUCCESS if not best.is_empty() and gain > 0 else UITokens.TEXT_MUTED)


## Good for the player = success, bad = warning, near the base price = plain.
func _price_colour(good: String, price: int, side: StringName) -> Color:
	var def := ContentRegistry.get_good(StringName(good))
	if def == null or def.base_price <= 0:
		return UITokens.TEXT_PRIMARY
	var off := float(price) / def.base_price - 1.0
	if absf(off) <= UITokens.ECON_PRICE_NEAR:
		return UITokens.TEXT_PRIMARY
	return UITokens.STATUS_SUCCESS if (off < 0.0) == (side == &"buy") else UITokens.STATUS_WARNING


## Best remembered price of a good, {"price", "name", "key"} or {}: lowest buy (with stock) or highest sell.
func _best_price(good: String, side: StringName, skip_key: String = "") -> Dictionary:
	var best := {}
	for s: Dictionary in _seen:
		if String(s["key"]) == skip_key:
			continue
		for r: Dictionary in s["rows"]:
			if String(r["good"]) != good or (side == &"buy" and int(r["stock"]) <= 0):
				continue
			var price := int(r["%s_price" % side])
			if best.is_empty() or (price < best["price"] if side == &"buy" else price > best["price"]):
				best = {"price": price, "name": String(s["name"]).to_upper(), "key": String(s["key"])}
	return best


## Remembered trades with a profit, best first: {"good", "buy", "sell", "profit"}.
func best_routes() -> Array:
	var goods := {}
	for s: Dictionary in _seen:
		for r: Dictionary in s["rows"]:
			goods[String(r["good"])] = true
	var out: Array = []
	for good: String in goods:
		var buy := _best_price(good, &"buy")
		var sell := _best_price(good, &"sell")
		if not buy.is_empty() and not sell.is_empty() and buy["key"] != sell["key"] and sell["price"] > buy["price"]:
			out.append({"good": good, "buy": buy, "sell": sell, "profit": sell["price"] - buy["price"]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["profit"] > b["profit"])
	return out


func _scroll(parent: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UITokens.style_scroll(scroll)
	parent.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", UITokens.SPACE_SM)
	scroll.add_child(rows)
	return scroll


func _label(text: String, colour: Color) -> Label:
	return RowCard.data_label(text, colour)


func _cell(text: String, col: int, colour: Color) -> Label:
	var l := _label(text, colour)
	l.custom_minimum_size.x = UITokens.ECON_COL_WIDTHS[col]
	if col == 0:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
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
	_goods = (info.get("goods", {}) as Dictionary).duplicate()
	if is_node_ready():
		_rebuild()


func show_view(view: int) -> void:
	_view = view
	_goods_box.visible = view == 0
	_items_box.visible = view == 1
	for i in _board_boxes.size():
		_board_boxes[i].visible = view == i + 2
	for i in _tabs.size():
		UITokens.style_button(_tabs[i], i == view)


func show_items(on: bool) -> void:
	show_view(1 if on else 0)


func offers() -> Array:
	return _offers


func accepted_contracts() -> Array:
	return _accepted


func accept(contract_id: String) -> void:
	GameEventBus.request_contract.emit(_key, contract_id)


func _on_board(key: String, offered: Array, taken: Array, seen: Array) -> void:
	if key != _key:
		return
	_offers = offered
	_accepted = taken
	_seen = seen
	if is_node_ready():
		_rebuild_board()
		_update()


func _rebuild_board() -> void:
	_tabs[2].text = UITokens.MARKET_TEXT_CONTRACTS + ("  %d" % _accepted.size() if not _accepted.is_empty() else "")
	var contracts := _board_boxes[0].get_child(0) as VBoxContainer
	_clear(contracts)
	if not _accepted.is_empty():
		contracts.add_child(_label(UITokens.CONTRACT_TEXT_ACTIVE, UITokens.TEXT_MUTED))
	for c: Dictionary in _accepted:
		contracts.add_child(_contract_card(c, true))
	contracts.add_child(_label(UITokens.CONTRACT_TEXT_OPEN, UITokens.TEXT_MUTED))
	for c: Dictionary in _offers:
		contracts.add_child(_contract_card(c, false))
	if _offers.is_empty():
		contracts.add_child(_label(UITokens.CONTRACT_TEXT_NONE, UITokens.TEXT_MUTED))

	var prices := _board_boxes[1].get_child(0) as VBoxContainer
	_clear(prices)
	prices.add_child(_label(UITokens.PRICE_TEXT_ROUTES, UITokens.TEXT_MUTED))
	var routes := best_routes()
	for route: Dictionary in routes:
		var right: Array[Control] = [RowCard.stat(UITokens.PRICE_TEXT_PROFIT, "+%d" % route["profit"], UITokens.STATUS_SUCCESS)]
		prices.add_child(RowCard.make(_good_icon(route["good"], UITokens.ECON_CARD_ICON_PX), _good_name(route["good"]),
				UITokens.PRICE_TEXT_ROUTE % [route["buy"]["price"], route["buy"]["name"], route["sell"]["price"], route["sell"]["name"]], right))
	if routes.is_empty():
		prices.add_child(_label(UITokens.PRICE_TEXT_NO_ROUTE, UITokens.TEXT_SECONDARY))
	prices.add_child(_label(UITokens.PRICE_TEXT_STATIONS, UITokens.TEXT_MUTED))
	for s: Dictionary in _seen:
		var age: Array[Control] = [_label(UITokens.PRICE_TEXT_LEGEND + "  ·  " + UITokens.PRICE_TEXT_AGE % (int(s["age_s"]) / 60), UITokens.TEXT_MUTED)]
		prices.add_child(RowCard.make(null, String(s["name"]).to_upper(), "", age, String(s["key"]) == _key))
		var grid := GridContainer.new()
		grid.columns = UITokens.ECON_PRICE_GRID_COLS
		grid.add_theme_constant_override("h_separation", UITokens.SPACE_XL)
		prices.add_child(grid)
		for r: Dictionary in s["rows"]:
			grid.add_child(_price_cell(r))


func _contract_card(c: Dictionary, taken: bool) -> RowCard:
	var good := String(c["good"])
	var def := ContentRegistry.get_good(StringName(good))
	var space := int(c["units"]) * (def.volume if def != null else 0.0)
	var poor := not taken and _credits < int(c["deposit"])
	var full := not taken and space > _capacity - _used + EPS
	var right: Array[Control] = [
		RowCard.stat(UITokens.CONTRACT_STATS[2], UITokens.ECON_TEXT_VU % str(snappedf(space, 0.1)), UITokens.STATUS_DANGER if full else UITokens.TEXT_PRIMARY),
		RowCard.stat(UITokens.CONTRACT_STATS[1], UITokens.ECON_TEXT_CR % int(c["deposit"]), UITokens.STATUS_DANGER if poor else UITokens.TEXT_PRIMARY),
		RowCard.stat(UITokens.CONTRACT_STATS[0], UITokens.ECON_TEXT_CR % int(c["reward"]), UITokens.STATUS_SUCCESS)]
	if taken:
		right.append(RowCard.stat(UITokens.CONTRACT_STATS[3], UITokens.CONTRACT_TEXT_MIN % (int(c.get("seconds_left", 0)) / 60), UITokens.STATUS_WARNING))
	else:
		var b := Button.new()
		b.text = UITokens.CONTRACT_BUTTON_ACCEPT
		b.disabled = _waiting or poor or full
		UITokens.style_button(b, not b.disabled)
		b.pressed.connect(accept.bind(String(c["id"])), CONNECT_DEFERRED)
		right.append(b)
	return RowCard.make(_good_icon(good, UITokens.ECON_CARD_ICON_PX), UITokens.CONTRACT_TEXT_TITLE % [int(c["units"]), _good_name(good)],
			UITokens.CONTRACT_TEXT_DEST % String(c["dest_name"]).to_upper(), right, taken)


func _price_cell(r: Dictionary) -> HBoxContainer:
	var good := String(r["good"])
	var cell := HBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_child(_good_icon(good, UITokens.ECON_ICON_PX))
	var gname := _label(_good_name(good), UITokens.TEXT_SECONDARY)
	gname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gname.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gname.clip_text = true
	cell.add_child(gname)
	cell.add_child(_label(str(int(r["buy_price"])), _price_colour(good, int(r["buy_price"]), &"buy")))
	cell.add_child(_label("/", UITokens.TEXT_MUTED))
	cell.add_child(_label(str(int(r["sell_price"])), _price_colour(good, int(r["sell_price"]), &"sell")))
	return cell


func _good_icon(good: String, px: float) -> TextureRect:
	var def := ContentRegistry.get_good(StringName(good))
	return RowCard.icon(def.icon if def != null else null, px)


func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _good_name(good: String) -> String:
	var def := ContentRegistry.get_good(StringName(good))
	return (def.display_name if def != null else good).to_upper()


## {item id: count} over station storage and the holds of all own docked ships.
func owned_items() -> Dictionary:
	var out := _storage.duplicate()
	for ship: Dictionary in _ships:
		var cargo: Dictionary = ship.get("cargo", {})
		for id: String in cargo:
			if Cargo.is_item(id):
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
	_clear(_item_rows)
	var items := owned_items()
	var fraction := ContentRegistry.get_economy_config().outfit_sell_fraction
	for id: String in items:
		var unit := roundi(Fit.price(id) * fraction)
		var b := Button.new()
		b.text = UITokens.MARKET_TEXT_SELL_ITEM % unit
		UITokens.style_button(b)
		b.disabled = unit <= 0 or _waiting
		b.pressed.connect(sell_item.bind(id), CONNECT_DEFERRED)
		var right: Array[Control] = [b]
		_item_rows.add_child(RowCard.make(RowCard.icon(Fit.item_icon(id), UITokens.ECON_CARD_ICON_PX),
				UITokens.MARKET_TEXT_ITEM_ROW % [Fit.item_name(id), int(items[id])], Fit.item_text(id), right))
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
		return int(_cargo.get(good, 0)) + int(_goods.get(good, 0))
	var n := int(_goods.get(good, 0))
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
	if _row().is_empty():
		_selected = String(rows[0]["good"]) if not rows.is_empty() else ""
	if is_node_ready():
		_rebuild()


func _on_wallet(balance: int) -> void:
	_credits = balance
	if is_node_ready():
		_rebuild_board()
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
	if kind == &"contract":
		var text: String = UITokens.CONTRACT_TEXT_DONE if ok else String(UITokens.ECONOMY_REASON_TEXT.get(reason, reason.replace("_", " ").to_upper()))
		if ok and info.get("accepted", false):
			text = UITokens.CONTRACT_TEXT_TAKEN
		GameEventBus.toast_requested.emit(&"trade", &"info" if ok else &"warning", text, false)
	if kind == &"outfit" and _view == 1:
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
	_rebuild_board()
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
	hb.offset_right = -UITokens.SPACE_MD
	hb.add_theme_constant_override("separation", 0)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	if def != null and def.icon != null:
		var pic := RowCard.icon(def.icon, UITokens.ECON_ICON_PX)
		pic.offset_left = UITokens.SPACE_MD   # offsets, not position: PhysicsOnlyCheck counts position writes
		pic.offset_top = (UITokens.ECON_ROW_HEIGHT - UITokens.ECON_ICON_PX) * 0.5
		pic.size = Vector2.ONE * UITokens.ECON_ICON_PX
		b.add_child(pic)
	var gname := (def.display_name if def != null else good).to_upper()
	if r.has("short"):
		gname += UITokens.ECON_TEXT_SHORT % int(r["short"])
	var held := _held(good)
	var cells: Array[String] = [gname, str(int(r["stock"])), _flow(int(r["supply"]), true), _flow(int(r["demand"]), false),
			str(int(r["buy_price"])), str(int(r["sell_price"])), str(held) if held > 0 else UITokens.ECON_TEXT_NONE]
	var colours: Array[Color] = [UITokens.STATUS_WARNING if r.has("short") else UITokens.TEXT_PRIMARY, UITokens.TEXT_SECONDARY,
			UITokens.TEXT_MUTED, UITokens.TEXT_MUTED, _price_colour(good, int(r["buy_price"]), &"buy"),
			_price_colour(good, int(r["sell_price"]), &"sell"), UITokens.ACCENT if held > 0 else UITokens.TEXT_MUTED]
	for i in cells.size():
		hb.add_child(_cell(cells[i], i, colours[i]))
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
	_fill_detail(_row())
	_buy.disabled = not has_row or rb != ""
	_sell.disabled = not has_row or rs != ""
	UITokens.style_button(_buy, not _buy.disabled)
	UITokens.style_button(_sell, not _sell.disabled)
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

