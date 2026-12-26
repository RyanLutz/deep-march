extends VBoxContainer
class_name RefineTab

## REFINE tab of the station screen (system-mining.md §7). Client UI only. Persistent child of the
## StationScreen. Reads the docked info (ships and station goods) and economy_result; sends
## request_refine. The server rolls the materials.

var _key: String = ""
var _waiting: bool = false
var _ships: Array = []
var _goods: Dictionary = {}
var _credits: int = -1
var _pending: bool = false
var _status_text: String = ""
var _result: Dictionary = {}
var _amounts: Dictionary = {}   # "<source>/<ore>" -> chosen units (kept over a rebuild)

var _rows: VBoxContainer
var _out: VBoxContainer
var _status: Label


func _ready() -> void:
	add_theme_constant_override("separation", UITokens.SPACE_SM)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(RowCard.data_label(UITokens.REFINE_TEXT_FEE % ContentRegistry.get_mining_config().refine_fee, UITokens.TEXT_MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UITokens.style_scroll(scroll)
	add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	scroll.add_child(box)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", UITokens.SPACE_SM)
	box.add_child(_rows)
	_out = VBoxContainer.new()
	_out.add_theme_constant_override("separation", UITokens.SPACE_2XS)
	box.add_child(_out)
	_status = RowCard.data_label("", UITokens.TEXT_PRIMARY)
	add_child(_status)
	GameEventBus.wallet_changed.connect(_on_wallet)
	GameEventBus.economy_result.connect(_on_result)
	_rebuild()


func set_info(info: Dictionary) -> void:
	var key := String(info.get("station_key", ""))
	if key != _key:
		_key = key
		_amounts.clear()
		_result = {}
		_status_text = ""
		_pending = false
	_waiting = info.get("waiting", false)
	_ships = (info.get("ships", []) as Array).duplicate(true)
	_goods = (info.get("goods", {}) as Dictionary).duplicate()
	if is_node_ready():
		_rebuild()


## The ore of the docked holds and of station storage: [{source, place, ore, units}]. source 0 = storage.
func ore_rows() -> Array:
	var out: Array = []
	for ship: Dictionary in _ships:
		var def := ContentRegistry.get_ship(String(ship["class_id"]))
		var place := (def.display_name if def != null else String(ship["class_id"])).to_upper()
		_add_ores(out, int(ship["ship_id"]), UITokens.REFINE_TEXT_HOLD % place, ship.get("cargo", {}))
	_add_ores(out, 0, UITokens.REFINE_TEXT_STORAGE, _goods)
	return out


func result_texts() -> Array[String]:
	var out: Array[String] = []
	for c in _out.get_children():
		if c is Label:
			out.append((c as Label).text)
	return out


func status_text() -> String:
	return _status.text


## Sends one refine request for `units` of the ore at `source`.
func refine(source: int, ore: String, units: int) -> void:
	if _pending or _waiting or units < 1:
		return
	_pending = true
	_result = {}
	_status_text = ""
	GameEventBus.request_refine.emit(_key, source, StringName(ore), units)
	_rebuild.call_deferred()


static func _add_ores(out: Array, source: int, place: String, stock: Dictionary) -> void:
	var ids: Array = stock.keys()
	ids.sort()
	for id in ids:
		if String(id).contains("_ore_") and ContentRegistry.goods.has(String(id)) and int(stock[id]) > 0:
			out.append({"source": source, "place": place, "ore": String(id), "units": int(stock[id])})


func _on_wallet(balance: int) -> void:
	_credits = balance
	if is_node_ready():
		_rebuild()


func _on_result(kind: StringName, ok: bool, reason: String, info: Dictionary) -> void:
	if kind != &"refine":
		return
	_pending = false
	_result = info if ok else {}
	_status_text = UITokens.REFINE_TEXT_DONE % [int(info.get("units", 0)), int(info.get("fee", 0))] if ok \
			else String(UITokens.REFINE_REASON_TEXT.get(reason, UITokens.ECONOMY_REASON_TEXT.get(reason, reason.replace("_", " ").to_upper())))
	if is_node_ready():
		_rebuild()


func _rebuild() -> void:
	for box: Control in [_rows, _out]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	var fee: int = ContentRegistry.get_mining_config().refine_fee
	var rows := ore_rows()
	for r: Dictionary in rows:
		_rows.add_child(_make_row(r, fee))
	if rows.is_empty():
		_rows.add_child(RowCard.data_label(UITokens.REFINE_TEXT_NO_ORE, UITokens.TEXT_MUTED))
	var made: Dictionary = _result.get("out", {})
	if not made.is_empty():
		_out.add_child(RowCard.data_label(UITokens.REFINE_TEXT_RESULT, UITokens.TEXT_MUTED))
		var stored: Dictionary = _result.get("stored", {})
		var ids: Array = made.keys()
		ids.sort()
		for m: String in ids:
			var text := UITokens.REFINE_TEXT_LINE % [int(made[m]), ContentRegistry.goods[m].display_name.to_upper()]
			if stored.has(m):
				text += UITokens.REFINE_TEXT_TO_STORAGE % int(stored[m])
			_out.add_child(RowCard.data_label(text, UITokens.TEXT_PRIMARY, UITokens.SIZE_DATA))
	_status.text = _status_text


func _make_row(r: Dictionary, fee: int) -> RowCard:
	var good: GoodDefinition = ContentRegistry.goods[r["ore"]]
	var slot := "%d/%s" % [int(r["source"]), r["ore"]]
	var have := int(r["units"])
	var amount := SpinBox.new()
	amount.min_value = 1
	amount.max_value = mini(have, ContentRegistry.get_economy_config().max_trade_units)
	amount.value = clampi(int(_amounts.get(slot, have)), 1, int(amount.max_value))
	UITokens.style_field(amount.get_line_edit())
	var button := Button.new()
	UITokens.style_button(button, true)
	var update := func(v: float) -> void:
		button.text = UITokens.REFINE_BUTTON % (int(v) * fee)
		button.disabled = _pending or _waiting or (_credits >= 0 and _credits < int(v) * fee)
	amount.value_changed.connect(update)
	update.call(amount.value)
	amount.value_changed.connect(func(v: float) -> void: _amounts[slot] = int(v))
	button.pressed.connect(func() -> void:
		amount.apply()
		refine(int(r["source"]), String(r["ore"]), int(amount.value)))
	var right: Array[Control] = [RowCard.stat(UITokens.REFINE_TEXT_UNITS, str(have), UITokens.TEXT_PRIMARY), amount, button]
	return RowCard.make(RowCard.icon(good.icon, UITokens.ECON_CARD_ICON_PX), good.display_name.to_upper(), String(r["place"]), right)
