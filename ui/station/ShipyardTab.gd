extends VBoxContainer
class_name ShipyardTab

## SHIPYARD tab of the station screen, the minimum of system-mining.md §8: one buy row per ship
## with a price (EconomyConfig.ship_prices). Client UI only; sends request_buy_ship.

var _key: String = ""
var _waiting: bool = false
var _credits: int = -1
var _pending: bool = false
var _status_text: String = ""
var _rows: VBoxContainer
var _status: Label


func _ready() -> void:
	add_theme_constant_override("separation", UITokens.SPACE_SM)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", UITokens.SPACE_SM)
	add_child(_rows)
	_status = RowCard.data_label("", UITokens.TEXT_PRIMARY)
	add_child(_status)
	GameEventBus.wallet_changed.connect(_on_wallet)
	GameEventBus.economy_result.connect(_on_result)
	_rebuild()


func set_info(info: Dictionary) -> void:
	var key := String(info.get("station_key", ""))
	if key != _key:
		_key = key
		_status_text = ""
		_pending = false
	_waiting = info.get("waiting", false)
	if is_node_ready():
		_rebuild()


func status_text() -> String:
	return _status.text


func buy_disabled(class_id: String) -> bool:
	var price := int(ContentRegistry.get_economy_config().ship_prices.get(class_id, 0))
	return _pending or _waiting or (_credits >= 0 and _credits < price)


func buy(class_id: String) -> void:
	if buy_disabled(class_id):
		return
	_pending = true
	_status_text = ""
	GameEventBus.request_buy_ship.emit(_key, class_id)
	_rebuild.call_deferred()


func _on_wallet(balance: int) -> void:
	_credits = balance
	if is_node_ready():
		_rebuild()


func _on_result(kind: StringName, ok: bool, reason: String, info: Dictionary) -> void:
	if kind != &"buy_ship":
		return
	_pending = false
	var def := ContentRegistry.get_ship(String(info.get("class_id", "")))
	_status_text = UITokens.SHIPYARD_TEXT_BOUGHT % [def.display_name.to_upper(), int(info.get("price", 0))] if ok \
			else String(UITokens.REFINE_REASON_TEXT.get(reason, UITokens.ECONOMY_REASON_TEXT.get(reason, reason.replace("_", " ").to_upper())))
	if is_node_ready():
		_rebuild()


func _rebuild() -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var prices: Dictionary = ContentRegistry.get_economy_config().ship_prices
	for class_id: String in prices:
		var def := ContentRegistry.get_ship(class_id)
		if def == null:
			continue
		var b := Button.new()
		b.text = UITokens.SHIPYARD_BUTTON_BUY
		UITokens.style_button(b, not buy_disabled(class_id))
		b.disabled = buy_disabled(class_id)
		b.pressed.connect(buy.bind(class_id), CONNECT_DEFERRED)
		var right: Array[Control] = [
			RowCard.stat(UITokens.SHIPYARD_TEXT_HOLD, UITokens.ECON_TEXT_VU % str(int(def.base_stats.get("cargo_volume", 0))), UITokens.TEXT_SECONDARY),
			RowCard.stat(UITokens.SHIPYARD_TEXT_PRICE, UITokens.ECON_TEXT_CR % int(prices[class_id]), UITokens.TEXT_PRIMARY), b]
		_rows.add_child(RowCard.make(null, def.display_name.to_upper(), UITokens.SHIPYARD_TEXT_DELIVERY, right))
	_status.text = _status_text
