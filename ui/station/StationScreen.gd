extends Control
class_name StationScreen

## Station screen (system-docking.md §12.3). Client UI only. Child of PilotHUD. A centred window
## while the controlled ship is docked: header, tabs (OVERVIEW + one per service), content, UNDOCK.
## Reads GameEventBus.dock_state_changed (controlled = true); sends request_undock.
## Later systems (market, repair, quests, ...) replace the content of one tab each.

var _open: bool = false
var _info: Dictionary = {}
var _tab: StringName = &"overview"
var _tabs: Array[StringName] = []
var _panel: PanelContainer
var _title: Label
var _sub: Label
var _fleet: Label
var _bar: HBoxContainer
var _content: VBoxContainer
var _undock: Button
var _hint: Label
var _credits: Label
var _hold: Label
var _market: MarketTab
var _repair: RepairTab
var _balance: int = -1
var _hold_used: float = -1.0
var _hold_cap: float = 0.0
var _cargo_mass: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_panel.visible = false
	GameEventBus.dock_state_changed.connect(_on_dock_state_changed)
	GameEventBus.wallet_changed.connect(_on_wallet)
	GameEventBus.cargo_changed.connect(_on_cargo)
	_update_economy_header()


func _build() -> void:
	_panel = PanelContainer.new()
	var sb := UITokens.panel_style(true)
	sb.bg_color = UITokens.SURFACE_OPAQUE   # the HUD must not show through (§12.3)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.custom_minimum_size = Vector2(UITokens.STATION_WINDOW_W, UITokens.STATION_WINDOW_H)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()   # above the HUD panels (§12.3)
	layer.layer = UITokens.STATION_CANVAS_LAYER
	add_child(layer)
	layer.add_child(centre)
	centre.add_child(_panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UITokens.SPACE_LG)
	_panel.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", UITokens.SPACE_MD)
	margin.add_child(root)

	var title_row := HBoxContainer.new()
	root.add_child(title_row)
	_title = Label.new()
	_title.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	UITokens.apply_font_label_weight(_title, UITokens.SIZE_TITLE, UITokens.WEIGHT_BOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_title)
	_credits = _data_label(UITokens.TEXT_PRIMARY)
	title_row.add_child(_credits)
	var sub_row := HBoxContainer.new()
	root.add_child(sub_row)
	_sub = _data_label(UITokens.TEXT_SECONDARY)
	_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_row.add_child(_sub)
	_hold = _data_label(UITokens.TEXT_SECONDARY)
	sub_row.add_child(_hold)
	_fleet = _data_label(UITokens.TEXT_SECONDARY)
	root.add_child(_fleet)

	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", UITokens.SPACE_SM)
	root.add_child(_bar)

	_content = VBoxContainer.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_content)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UITokens.SPACE_LG)
	root.add_child(foot)
	_undock = Button.new()
	_undock.text = UITokens.STATION_BUTTON_UNDOCK
	UITokens.style_button(_undock)
	_undock.pressed.connect(func() -> void: GameEventBus.request_undock.emit([]))
	foot.add_child(_undock)
	_hint = _data_label(UITokens.TEXT_MUTED)
	foot.add_child(_hint)
	_market = MarketTab.new()
	_content.add_child(_market)
	_repair = RepairTab.new()
	_content.add_child(_repair)


func _data_label(colour: Color) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", colour)
	UITokens.apply_font_data(l, UITokens.SIZE_DATA)
	return l


# ─── Read-only getters (tests) ───────────────────────────────────────────────

func is_open() -> bool:
	return _panel.visible


func tabs() -> Array[StringName]:
	return _tabs


func current_tab() -> StringName:
	return _tab


func content_lines() -> Array[String]:
	var out: Array[String] = []
	for c in _content.get_children():
		if c is Label:
			out.append((c as Label).text)
	return out


# ─── Events ──────────────────────────────────────────────────────────────────

func _on_dock_state_changed(_ship_id: int, state: StringName, info: Dictionary) -> void:
	if not info.get("controlled", false):
		return
	var docked := state == &"docked"
	if docked:
		var was_open := _open
		_info = info
		_tabs = tabs_for(info.get("services", []))
		if not was_open or not _tabs.has(_tab):
			_tab = &"overview"
		_refresh()
		if not was_open:
			_request_market()
			_request_repair_quote()
	_open = docked
	_panel.visible = docked


## Tab ids for a services list: overview first, then one per service except `landing`.
static func tabs_for(services: Array) -> Array[StringName]:
	var out: Array[StringName] = [&"overview"]
	for s in services:
		if StringName(s) != &"landing":
			out.append(StringName(s))
	return out


## Tab text for a tab id.
static func tab_name(id: StringName) -> String:
	if id == &"overview":
		return UITokens.STATION_TAB_OVERVIEW
	return String(UITokens.STATION_SERVICE_NAMES.get(String(id), String(id).replace("_", " ").to_upper()))


func select_tab(id: StringName) -> void:
	if not _tabs.has(id):
		return
	_tab = id
	_refresh()
	if id == &"market":
		_request_market()
	elif id == &"repair":
		_request_repair_quote()


func _request_market() -> void:
	if _tabs.has(&"market"):
		GameEventBus.request_market.emit(String(_info.get("station_key", "")))


func _request_repair_quote() -> void:
	if _tabs.has(&"repair"):
		GameEventBus.request_repair_quote.emit(String(_info.get("station_key", "")))


func _on_wallet(balance: int) -> void:
	_balance = balance
	_update_economy_header()


func _on_cargo(_ship_id: int, cargo: Dictionary, used: float, capacity: float) -> void:
	_hold_used = used
	_hold_cap = capacity
	_cargo_mass = Cargo.mass(cargo, ContentRegistry.goods)
	_update_economy_header()


func _update_economy_header() -> void:
	_credits.text = UITokens.ECON_TEXT_CREDITS % (str(_balance) if _balance >= 0 else UITokens.ECON_TEXT_NONE)
	if _hold_used < 0.0:
		_hold.text = UITokens.ECON_TEXT_HOLD % [UITokens.ECON_TEXT_NONE, UITokens.ECON_TEXT_NONE]
	else:
		_hold.text = UITokens.ECON_TEXT_HOLD % [_fmt(_hold_used), _fmt(_hold_cap)] \
				+ "  " + UITokens.ECON_TEXT_HOLD_MASS % _fmt(_cargo_mass)


static func _fmt(v: float) -> String:
	return str(snappedf(v, 0.1))


func header_text() -> String:
	return _credits.text + " | " + _hold.text


# ─── Text ────────────────────────────────────────────────────────────────────

func _refresh() -> void:
	_title.text = String(_info.get("station_name", "")).to_upper()
	_sub.text = "%s · %s" % [String(_info.get("role", "")).replace("_", " ").to_upper(), String(_info.get("station_key", "")).to_upper()]
	var fleet := int(_info.get("fleet_docked", 0))
	_fleet.text = UITokens.DOCK_TEXT_FLEET % fleet if fleet > 0 else ""
	_fleet.visible = fleet > 0
	_build_tabs()
	_build_content()
	var waiting: bool = _info.get("waiting", false)
	_market.set_context(String(_info.get("station_key", "")), waiting)
	_repair.set_context(String(_info.get("station_key", "")), waiting)
	_undock.disabled = waiting
	_hint.text = UITokens.DOCK_TEXT_UNDOCK_WAIT if waiting else UITokens.DOCK_TEXT_UNDOCK


func _build_tabs() -> void:
	for c in _bar.get_children():
		_bar.remove_child(c)
		c.queue_free()
	for id in _tabs:
		var b := Button.new()
		b.text = tab_name(id)
		UITokens.style_button(b, id == _tab)
		b.pressed.connect(select_tab.bind(id))
		_bar.add_child(b)


func _build_content() -> void:
	for c in _content.get_children():
		if c != _market and c != _repair:
			_content.remove_child(c)
			c.queue_free()
	_market.visible = _tab == &"market"   # always in the tree: they must hear their events on any tab
	_repair.visible = _tab == &"repair"
	if _tab == &"market" or _tab == &"repair":
		return
	if _tab == &"overview":
		_add_line(UITokens.STATION_TEXT_SERVICES, UITokens.TEXT_MUTED)
		var names: Array[String] = []
		for id in _tabs.slice(1):
			names.append(tab_name(id))
		_add_line(", ".join(names) if not names.is_empty() else UITokens.STATION_TEXT_NO_SERVICES, UITokens.TEXT_PRIMARY)
	else:
		_add_line(tab_name(_tab), UITokens.TEXT_PRIMARY)
		_add_line(UITokens.STATION_TEXT_SOON, UITokens.TEXT_MUTED)


func _add_line(text: String, colour: Color) -> void:
	var l := _data_label(colour)
	l.text = text
	_content.add_child(l)
