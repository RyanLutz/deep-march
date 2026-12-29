extends VBoxContainer
class_name CrewTab

## CREW tab of the station screen (service `habitat`, system-crew/system-crew_and_boarding.md §7): one row per
## own docked ship with sailors and marines against their limits, HIRE and DISMISS per kind. Client UI only;
## sends request_crew and reads the docked info and economy_result kind &"crew".

var _key: String = ""
var _waiting: bool = false
var _ships: Array = []
var _pending: bool = false
var _status_text: String = ""
var _prices: Label
var _rows: VBoxContainer
var _status: Label


func _ready() -> void:
	add_theme_constant_override("separation", UITokens.SPACE_SM)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_prices = RowCard.data_label("", UITokens.TEXT_SECONDARY)
	add_child(_prices)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", UITokens.SPACE_SM)
	add_child(_rows)
	_status = RowCard.data_label("", UITokens.TEXT_PRIMARY)
	add_child(_status)
	GameEventBus.economy_result.connect(_on_result)
	_rebuild()


func set_info(info: Dictionary) -> void:
	var key := String(info.get("station_key", ""))
	if key != _key:
		_key = key
		_status_text = ""
		_pending = false
	_waiting = info.get("waiting", false)
	_ships = info.get("ships", [])
	if is_node_ready():
		_rebuild()


func status_text() -> String:
	return _status.text


## Hire (delta > 0) or dismiss (delta < 0) one head of `kind` on ship `ship_id`.
func change(ship_id: int, kind: StringName, delta: int) -> void:
	if _pending or _waiting:
		return
	_pending = true
	_status_text = ""
	GameEventBus.request_crew.emit(_key, ship_id, kind, delta)
	_rebuild.call_deferred()


func _on_result(kind: StringName, ok: bool, reason: String, info: Dictionary) -> void:
	if kind != &"crew":
		return
	_pending = false
	var verb := UITokens.CREW_BUTTON_HIRE if int(info.get("delta", 0)) > 0 else UITokens.CREW_BUTTON_DISMISS
	_status_text = UITokens.CREW_TEXT_DONE % [verb, int(info.get("price", 0))] if ok \
			else String(UITokens.CREW_REASON_TEXT.get(reason, UITokens.ECONOMY_REASON_TEXT.get(reason, reason.replace("_", " ").to_upper())))
	if is_node_ready():
		_rebuild()


func _rebuild() -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var price: Dictionary = Boarding.CFG.hire_price
	_prices.text = UITokens.CREW_TEXT_PRICES % [int(price.get("sailors", 0)), int(price.get("marines", 0))]
	for s: Dictionary in _ships:
		var def := ContentRegistry.get_ship(String(s.get("class_id", "")))
		var crew: Dictionary = s.get("crew", {})
		var lim: Dictionary = s.get("crew_limits", {})
		if int(lim.get("capacity", 0)) <= 0:
			continue
		var right: Array[Control] = []
		for kind: StringName in [&"sailors", &"marines"]:
			var limit := int(lim.get("capacity" if kind == &"sailors" else "marines", 0))
			right.append(RowCard.stat(UITokens.CREW_TEXT_SAILORS if kind == &"sailors" else UITokens.CREW_TEXT_MARINES,
				UITokens.CREW_TEXT_COUNT % [int(crew.get(String(kind), 0)), limit], UITokens.TEXT_PRIMARY))
			right.append(_button(UITokens.CREW_BUTTON_HIRE, int(s["ship_id"]), kind, 1, int(crew.get(String(kind), 0)) < limit))
			right.append(_button(UITokens.CREW_BUTTON_DISMISS, int(s["ship_id"]), kind, -1, int(crew.get(String(kind), 0)) > 0))
		var title := def.display_name.to_upper() if def != null else String(s.get("class_id", ""))
		_rows.add_child(RowCard.make(null, title, UITokens.CREW_TEXT_REQUIRED % int(lim.get("required", 0)), right, s.get("controlled", false)))
	_status.text = _status_text


func _button(text: String, ship_id: int, kind: StringName, delta: int, can: bool) -> Button:
	var b := Button.new()
	b.text = text
	var on := can and not _pending and not _waiting
	UITokens.style_button(b, on)
	b.disabled = not on
	b.pressed.connect(change.bind(ship_id, kind, delta), CONNECT_DEFERRED)
	return b
