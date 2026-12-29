extends VBoxContainer
class_name CrewTab

## CREW tab of the station screen (service `habitat`, system-crew/system-crew_and_boarding.md §7): one row per
## own docked ship with sailors and marines against their limits, HIRE and DISMISS per kind. Client UI only;
## sends request_crew and reads the docked info and economy_result kind &"crew".

var _key: String = ""
var _waiting: bool = false
var _ships: Array = []
var _pool: Array = []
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
	_pool = info.get("pilots", [])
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


## Hire (pilot_id 0, level `skill`) or move a pilot; ship_id 0 = the spare pool (system-pilots.md §6).
func pilot_change(pilot_id: int, ship_id: int, skill: StringName = &"") -> void:
	if _pending or _waiting:
		return
	_pending = true
	_status_text = ""
	GameEventBus.request_pilot.emit(_key, pilot_id, ship_id, skill)
	_rebuild.call_deferred()


func _on_result(kind: StringName, ok: bool, reason: String, info: Dictionary) -> void:
	if kind != &"crew" and kind != &"pilot":
		return
	_pending = false
	var verb := UITokens.CREW_BUTTON_HIRE if int(info.get("delta", 0)) > 0 else UITokens.CREW_BUTTON_DISMISS
	_status_text = (UITokens.PILOT_TEXT_DONE % int(info.get("price", 0)) if kind == &"pilot" \
			else UITokens.CREW_TEXT_DONE % [verb, int(info.get("price", 0))]) if ok \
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
		_rows.add_child(_pilot_row(s))
	if not _pool.is_empty():
		_rows.add_child(RowCard.data_label(UITokens.PILOT_TEXT_POOL % ", ".join(_pool.map(_pilot_text)), UITokens.TEXT_SECONDARY))
	_status.text = _status_text


func _pilot_text(p: Dictionary) -> String:
	return UITokens.PILOT_MENU_TAKE % [String(p.get("name", "")).to_upper(), Pilots.skill_of(p).display_name.to_upper()]


func _pilot_row(s: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UITokens.SPACE_SM)
	var p: Dictionary = s.get("pilot", {})
	var text: String = UITokens.PILOT_TEXT_YOU if s.get("controlled", false) else (UITokens.PILOT_TEXT_NONE if p.is_empty() \
			else UITokens.PILOT_TEXT_ROW % [String(p.get("name", "")).to_upper(), Pilots.skill_of(p).display_name.to_upper()])
	var label := RowCard.data_label(text, UITokens.TEXT_PRIMARY)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	if s.get("controlled", false):
		return row
	var menu := MenuButton.new()
	menu.text = UITokens.PILOT_BUTTON
	UITokens.style_button(menu, not _pending and not _waiting)
	menu.disabled = _pending or _waiting
	var ship_id := int(s["ship_id"])
	var actions: Array = []   # per item: [pilot_id, ship_id, skill]
	var popup := menu.get_popup()
	var add := func(item: String, action: Array) -> void:
		popup.add_item(item, actions.size())
		actions.append(action)
	for spare: Dictionary in _pool:
		add.call(_pilot_text(spare), [int(spare["id"]), ship_id, &""])
	for o: Dictionary in _ships:
		var other: Dictionary = o.get("pilot", {})
		if int(o["ship_id"]) != ship_id and not other.is_empty():
			add.call(_pilot_text(other), [int(other["id"]), ship_id, &""])
	for level: String in ContentRegistry.pilot_skills:
		var skill := ContentRegistry.get_pilot_skill(level)
		if skill.hire_price > 0:
			add.call(UITokens.PILOT_MENU_HIRE % [skill.display_name.to_upper(), skill.hire_price], [0, ship_id, StringName(level)])
	if not p.is_empty():
		add.call(UITokens.PILOT_MENU_REMOVE, [int(p["id"]), 0, &""])
	popup.id_pressed.connect(func(i: int) -> void: pilot_change.callv(actions[i]), CONNECT_DEFERRED)
	row.add_child(menu)
	return row


func _button(text: String, ship_id: int, kind: StringName, delta: int, can: bool) -> Button:
	var b := Button.new()
	b.text = text
	var on := can and not _pending and not _waiting
	UITokens.style_button(b, on)
	b.disabled = not on
	b.pressed.connect(change.bind(ship_id, kind, delta), CONNECT_DEFERRED)
	return b
