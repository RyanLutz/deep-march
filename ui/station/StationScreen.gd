extends Control
class_name StationScreen

## Station view (system-docking.md §12.3). Client UI only. On the HUD layer next to PilotHUD.
## While the controlled ship is docked: the camera looks down on the real station (GameCamera),
## clickable modules are outlined, a left column holds the station, the DIRECTORY and the status, and
## a click on a module opens a full-screen module window (INFO + the module's service tabs).
## Reads GameEventBus.dock_state_changed (controlled = true), wallet_changed, cargo_changed.
## Sends request_undock, request_market, request_repair_quote, station_overview_requested,
## station_window_toggled. Writes only the outline overlay of the station's module meshes.

const OUTLINE_SHADER := preload("res://assets/shaders/station_outline.gdshader")

var _open: bool = false
var _info: Dictionary = {}
var _station: Station = null
var _modules: Array[int] = []        # clickable module indices, directory order
var _names: Dictionary = {}          # module index → shown name
var _hover: int = -1                 # module under the cursor or a hovered directory row
var _row_hover: int = -1
var _module: int = -1                # module of the open window, -1 = none
var _tab: StringName = &"info"
var _tabs: Array[StringName] = []
var _outline_mat: ShaderMaterial

# Overview column.
var _column: VBoxContainer
var _title: Label
var _sub: Label
var _dir: VBoxContainer
var _overview_btn: Button
var _credits: Label
var _hold: Label
var _fleet: Label
var _undock: Button
var _hint: Label
var _hover_label: Label
# Module window.
var _window: PanelContainer
var _w_title: Label
var _w_sub: Label
var _w_credits: Label
var _w_hold: Label
var _bar: HBoxContainer
var _content: VBoxContainer
var _w_undock: Button
var _market: MarketTab
var _repair: RepairTab
var _fleet_tab: FleetTab
var _refine: RefineTab
var _shipyard: ShipyardTab
var _crew_tab: CrewTab

var _balance: int = -1
var _hold_used: float = -1.0
var _hold_cap: float = 0.0
var _cargo_mass: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = OUTLINE_SHADER
	_outline_mat.set_shader_parameter("color_idle", UITokens.STATION_OUTLINE_IDLE)
	_outline_mat.set_shader_parameter("color_hover", UITokens.STATION_OUTLINE_HOVER)
	_outline_mat.set_shader_parameter("width_px", UITokens.STATION_OUTLINE_PX)
	_outline_mat.set_shader_parameter("width_hover_px", UITokens.STATION_OUTLINE_HOVER_PX)
	_build()
	_set_shown(false)
	GameEventBus.dock_state_changed.connect(_on_dock_state_changed)
	GameEventBus.wallet_changed.connect(_on_wallet)
	GameEventBus.cargo_changed.connect(_on_cargo)
	_update_economy_header()


# ─── Build ───────────────────────────────────────────────────────────────────

func _build() -> void:
	var layer := CanvasLayer.new()   # above the HUD panels (§12.3)
	layer.layer = UITokens.STATION_CANVAS_LAYER
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	margin.custom_minimum_size.x = UITokens.STATION_COLUMN_W + 2 * UITokens.SPACE_LG
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UITokens.SPACE_LG)
	root.add_child(margin)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", UITokens.SPACE_MD)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_column)

	var head := _panel_box(_column)
	var tag := _data_label(UITokens.TEXT_MUTED)
	tag.text = UITokens.STATION_MODE_TAG
	head.add_child(tag)
	_title = Label.new()
	_title.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	UITokens.apply_font_label_weight(_title, UITokens.SIZE_TITLE, UITokens.WEIGHT_BOLD)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(_title)
	_sub = _data_label(UITokens.TEXT_SECONDARY)
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(_sub)

	var dir_box := _panel_box(_column)
	dir_box.get_parent().get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	var dir_label := _data_label(UITokens.TEXT_MUTED)
	dir_label.text = UITokens.STATION_TEXT_DIRECTORY
	dir_box.add_child(dir_label)
	_overview_btn = Button.new()
	_overview_btn.text = UITokens.STATION_BUTTON_OVERVIEW
	UITokens.style_button(_overview_btn)
	_overview_btn.pressed.connect(request_overview)
	dir_box.add_child(_overview_btn)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dir_box.add_child(scroll)
	_dir = VBoxContainer.new()
	_dir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dir.add_theme_constant_override("separation", UITokens.SPACE_SM)
	scroll.add_child(_dir)

	var status := _panel_box(_column)
	_credits = _data_label(UITokens.TEXT_PRIMARY)
	status.add_child(_credits)
	_hold = _data_label(UITokens.TEXT_SECONDARY)
	status.add_child(_hold)
	_fleet = _data_label(UITokens.TEXT_SECONDARY)
	status.add_child(_fleet)
	_undock = _undock_button()
	status.add_child(_undock)
	_hint = _data_label(UITokens.TEXT_MUTED)
	status.add_child(_hint)

	_hover_label = _data_label(UITokens.TEXT_PRIMARY)
	_hover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hover_label)

	_build_window(root)


## A see-through HUD panel (as the flight panels) in `parent`; returns its content box.
func _panel_box(parent: Control) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITokens.panel_style())
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(panel)
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, UITokens.SPACE_MD)
	panel.add_child(m)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	m.add_child(box)
	return box


func _build_window(root: Control) -> void:
	_window = PanelContainer.new()
	var sb := UITokens.panel_style(true)
	sb.bg_color = UITokens.SURFACE_OPAQUE   # full screen over the world view (§12.3)
	_window.add_theme_stylebox_override("panel", sb)
	_window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_window)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UITokens.SPACE_LG)
	_window.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UITokens.SPACE_MD)
	margin.add_child(box)

	var title_row := HBoxContainer.new()
	box.add_child(title_row)
	_w_title = Label.new()
	_w_title.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	UITokens.apply_font_label_weight(_w_title, UITokens.SIZE_TITLE, UITokens.WEIGHT_BOLD)
	_w_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_w_title)
	_w_credits = _data_label(UITokens.TEXT_PRIMARY)
	title_row.add_child(_w_credits)
	var sub_row := HBoxContainer.new()
	box.add_child(sub_row)
	_w_sub = _data_label(UITokens.TEXT_SECONDARY)
	_w_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_row.add_child(_w_sub)
	_w_hold = _data_label(UITokens.TEXT_SECONDARY)
	sub_row.add_child(_w_hold)

	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", UITokens.SPACE_SM)
	box.add_child(_bar)
	_content = VBoxContainer.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_content)
	_market = MarketTab.new()   # always in the tree: they must hear their events on any tab
	_content.add_child(_market)
	_repair = RepairTab.new()
	_content.add_child(_repair)
	_fleet_tab = FleetTab.new()
	_content.add_child(_fleet_tab)
	_refine = RefineTab.new()
	_content.add_child(_refine)
	_shipyard = ShipyardTab.new()
	_content.add_child(_shipyard)
	_crew_tab = CrewTab.new()
	_content.add_child(_crew_tab)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UITokens.SPACE_LG)
	box.add_child(foot)
	var back := Button.new()
	back.text = UITokens.STATION_BUTTON_BACK
	UITokens.style_button(back)
	back.pressed.connect(close_module)
	foot.add_child(back)
	_w_undock = _undock_button()
	foot.add_child(_w_undock)


func _undock_button() -> Button:
	var b := Button.new()
	b.text = UITokens.STATION_BUTTON_UNDOCK
	UITokens.style_button(b)
	b.pressed.connect(func() -> void: GameEventBus.request_undock.emit([]))
	return b


func _data_label(colour: Color) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", colour)
	UITokens.apply_font_data(l, UITokens.SIZE_DATA)
	return l


# ─── Read-only getters (tests) ───────────────────────────────────────────────

## Docked: the overview mode (and maybe a module window) is shown.
func is_open() -> bool:
	return _open


func window_open() -> bool:
	return _module >= 0


func open_module_index() -> int:
	return _module


## Clickable module indices in directory order.
func directory_modules() -> Array[int]:
	return _modules


func directory_texts() -> Array[String]:
	var out: Array[String] = []
	for b in _dir.get_children():
		out.append((b as Button).text)
	return out


func hovered_module() -> int:
	return _hover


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


func header_text() -> String:
	return _credits.text + " | " + _hold.text


# ─── Events ──────────────────────────────────────────────────────────────────

func _on_dock_state_changed(_ship_id: int, state: StringName, info: Dictionary) -> void:
	if not info.get("controlled", false):
		return
	if state != &"docked":
		if _open:
			close_module()
			_set_hover(-1)
			_clear_outlines()
			_station = null
			_modules.clear()
		_open = false
		_overview_btn.visible = true
		_set_shown(false)
		return
	var was_open := _open
	_info = info
	_open = true
	if info.get("carrier", false):   # docked in a carrier: the HANGAR row opens the loadout (FLEET) tab only
		if not was_open:
			_build_hangar()
		_set_shown(true)
		_refresh()
		return
	if not was_open:
		_find_station()
		_build_directory()
		_apply_outlines()
		_request_market()
		_request_repair_quote()
	_set_shown(true)
	_refresh()


func _set_shown(on: bool) -> void:
	_column.visible = on
	_window.visible = on and _module >= 0
	_hover_label.visible = false


## Carrier view (system-carrier_docking.md §3 rule 9, §4): no station, no outlines; one HANGAR row that
## opens the window on the FLEET (outfitting) tab. Items come from the carrier's hold.
func _build_hangar() -> void:
	_station = null
	_modules.clear()
	_names.clear()
	for c in _dir.get_children():
		_dir.remove_child(c)
		c.queue_free()
	_overview_btn.visible = false
	var b := Button.new()
	b.text = "%s\n%s" % [UITokens.STATION_TEXT_HANGAR, tab_name(&"outfitting")]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	UITokens.style_button(b)
	b.pressed.connect(open_hangar)
	_dir.add_child(b)


## Opens the module window of a carrier on its FLEET tab.
func open_hangar() -> void:
	if not _info.get("carrier", false):
		return
	_module = 0
	_names[0] = UITokens.STATION_TEXT_HANGAR
	_tabs = [&"outfitting"]
	_tab = &"outfitting"
	_window.visible = true
	GameEventBus.station_window_toggled.emit(true)
	_refresh()


func _find_station() -> void:
	_station = null
	if not is_inside_tree():
		return
	var key := String(_info.get("station_key", ""))
	var reg := EntityRegistry.of(self)
	for s in (reg.query(&"station") if reg != null else []):
		if s is Station and (s as Station).station_key == key:
			_station = s
	if _station == null:
		push_warning("[StationScreen] station '%s' not in the shown instance: no directory" % key)


## A module is clickable when it has a service function or production lines (§12.3).
static func is_clickable(def: StationModuleDefinition, service_functions: Array) -> bool:
	if not def.production.is_empty():
		return true
	for f in def.functions:
		if service_functions.has(f):
			return true
	return false


## Tabs of a module window: INFO, then its service functions in its own order, except `landing`.
static func module_tabs(def: StationModuleDefinition, service_functions: Array) -> Array[StringName]:
	var out: Array[StringName] = [&"info"]
	for f in def.functions:
		if service_functions.has(f) and f != &"landing" and not out.has(f):
			out.append(f)
	if out.has(&"ore_processing") and not out.has(&"market"):
		out.append(&"market")   # a refinery buys its materials (system-mining.md §7)
	return out


func _service_functions() -> Array:
	return ContentRegistry.get_station_config().service_functions


func _def(index: int) -> StationModuleDefinition:
	return _station.layout.modules[index]["def"]


func _build_directory() -> void:
	_modules.clear()
	_names.clear()
	for c in _dir.get_children():
		_dir.remove_child(c)
		c.queue_free()
	if _station == null:
		return
	var seen: Dictionary = {}
	for i in _station.layout.modules.size():
		var def := _def(i)
		if not is_clickable(def, _service_functions()):
			continue
		var base := (def.display_name if def.display_name != "" else String(def.id)).to_upper()
		seen[base] = int(seen.get(base, 0)) + 1
		_names[i] = base if seen[base] == 1 else "%s %d" % [base, seen[base]]
		_modules.append(i)
	for i in _modules:
		var b := Button.new()
		var fn: Array[String] = []
		for f in _def(i).functions:
			if _service_functions().has(f):
				fn.append(tab_name(f))
		b.text = "%s\n%s" % [_names[i], " · ".join(fn)] if not fn.is_empty() else _names[i]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		UITokens.style_button(b)
		b.pressed.connect(open_module.bind(i))
		b.mouse_entered.connect(func() -> void: _row_hover = i)
		b.mouse_exited.connect(func() -> void:
			if _row_hover == i:
				_row_hover = -1)
		_dir.add_child(b)


# ─── Outline (client visual only) ────────────────────────────────────────────

func _meshes(index: int) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var stack: Array[Node] = [_station.module_node(index)]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			out.append(n)
		stack.append_array(n.get_children())
	return out


func _apply_outlines() -> void:
	if _station == null:
		return
	for i in _modules:
		for m in _meshes(i):
			m.material_overlay = _outline_mat
			m.set_instance_shader_parameter(&"level", 1.0)


func _clear_outlines() -> void:
	if _station == null or not is_instance_valid(_station):
		return
	for i in _modules:
		for m in _meshes(i):
			m.material_overlay = null


func _set_hover(index: int) -> void:
	if index == _hover:
		return
	if _station != null and is_instance_valid(_station):
		if _hover >= 0:
			for m in _meshes(_hover):
				m.set_instance_shader_parameter(&"level", 1.0)
		if index >= 0:
			for m in _meshes(index):
				m.set_instance_shader_parameter(&"level", 2.0)
	_hover = index


func _process(_delta: float) -> void:
	if not _open or _station == null or not is_instance_valid(_station):
		return
	if _module >= 0:
		_set_hover(-1)
		_hover_label.visible = false
		return
	var world := _module_under_cursor()
	_set_hover(_row_hover if _row_hover >= 0 else world)
	_hover_label.visible = world >= 0 and _row_hover < 0
	if _hover_label.visible:
		_hover_label.text = _names[world]
		_hover_label.position = _column.get_global_mouse_position() + UITokens.STATION_HOVER_OFFSET   # UI px


## Clickable module under the mouse, or -1 (also -1 over the column). The column test is in UI px;
## the camera ray uses the viewport mouse (render px, the 3D view keeps full resolution).
func _module_under_cursor() -> int:
	if _column.get_global_rect().has_point(_column.get_global_mouse_position()):
		return -1
	var cam := get_viewport().get_camera_3d()
	if cam == null or not cam.has_method("get_cursor_world_position"):
		return -1
	var i := _station.module_at(cam.get_cursor_world_position())
	return i if _modules.has(i) else -1


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	if _module >= 0:
		if event.is_action_pressed(&"ui_cancel"):
			close_module()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"station_overview") and not event.is_echo():
		request_overview()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := _module_under_cursor() if _station != null else -1
		if i >= 0:
			open_module(i)
			get_viewport().set_input_as_handled()


## Camera to the station overview, fitted into the screen right of the column.
func request_overview() -> void:
	var screen := get_viewport().get_visible_rect().size
	var left := _column.get_global_rect().end.x
	GameEventBus.station_overview_requested.emit(Rect2(left, 0.0, maxf(screen.x - left, 1.0), screen.y))


# ─── Module window ───────────────────────────────────────────────────────────

func open_module(index: int) -> void:
	if not _modules.has(index):
		return
	_module = index
	_tabs = module_tabs(_def(index), _service_functions())
	_tab = &"info"
	_window.visible = true
	GameEventBus.station_window_toggled.emit(true)
	_refresh()


func close_module() -> void:
	if _module < 0:
		return
	_module = -1
	_window.visible = false
	GameEventBus.station_window_toggled.emit(false)


## Opens the window of the first module with service `id` on that tab (tests and shortcuts).
func open_service(id: StringName) -> void:
	for i in _modules:
		if _def(i).functions.has(id):
			open_module(i)
			select_tab(id)
			return


## Tab text for a tab id.
static func tab_name(id: StringName) -> String:
	if id == &"info":
		return UITokens.STATION_TAB_INFO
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


func _has_service(id: StringName) -> bool:
	return (_info.get("services", []) as Array).has(id)


func _request_market() -> void:
	if _has_service(&"market"):
		GameEventBus.request_market.emit(String(_info.get("station_key", "")))


func _request_repair_quote() -> void:
	if _has_service(&"repair"):
		GameEventBus.request_repair_quote.emit(String(_info.get("station_key", "")))


# ─── Economy header ──────────────────────────────────────────────────────────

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
	_w_credits.text = _credits.text
	_w_hold.text = _hold.text


static func _fmt(v: float) -> String:
	return str(snappedf(v, 0.1))


# ─── Text ────────────────────────────────────────────────────────────────────

func _refresh() -> void:
	var station_name := String(_info.get("station_name", "")).to_upper()
	_title.text = station_name
	_sub.text = "%s · %s" % [String(_info.get("role", "")).replace("_", " ").to_upper(), String(_info.get("station_key", "")).to_upper()]
	if _info.get("carrier", false):
		_sub.text = UITokens.STATION_TEXT_CARRIER
	var fleet := int(_info.get("fleet_docked", 0))
	_fleet.text = UITokens.DOCK_TEXT_FLEET % fleet if fleet > 0 else ""
	_fleet.visible = fleet > 0
	var waiting: bool = _info.get("waiting", false)
	_market.set_context(String(_info.get("station_key", "")), waiting)
	_repair.set_context(String(_info.get("station_key", "")), waiting)
	_fleet_tab.set_info(_info)
	_market.set_info(_info)
	_refine.set_info(_info)
	_shipyard.set_info(_info)
	_crew_tab.set_info(_info)
	_undock.disabled = waiting
	_w_undock.disabled = waiting
	_hint.text = UITokens.DOCK_TEXT_UNDOCK_WAIT if waiting else UITokens.DOCK_TEXT_UNDOCK
	if _module < 0:
		return
	_w_title.text = _names.get(_module, "")
	_w_sub.text = station_name
	_build_tabs()
	_build_content()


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
		if c != _market and c != _repair and c != _fleet_tab and c != _refine and c != _shipyard and c != _crew_tab:
			_content.remove_child(c)
			c.queue_free()
	_market.visible = _tab == &"market"
	_repair.visible = _tab == &"repair"
	_fleet_tab.visible = _tab == &"outfitting"
	_refine.visible = _tab == &"ore_processing"
	_shipyard.visible = _tab == &"construction"
	_crew_tab.visible = _tab == &"habitat"
	if _tab in [&"market", &"repair", &"outfitting", &"ore_processing", &"construction", &"habitat"]:
		return
	if _tab == &"info":
		for line in info_lines(_def(_module), _station.module_working(_module)):
			_add_line(line, UITokens.TEXT_MUTED if line == UITokens.STATION_INFO_PRODUCTION else UITokens.TEXT_PRIMARY)
	else:
		_add_line(tab_name(_tab), UITokens.TEXT_PRIMARY)
		_add_line(UITokens.STATION_TEXT_SOON, UITokens.TEXT_MUTED)


## INFO tab text of a module (§12.3).
static func info_lines(def: StationModuleDefinition, working: bool) -> Array[String]:
	var out: Array[String] = []
	out.append(UITokens.STATION_INFO_ROLE % def.role.to_upper())
	out.append(UITokens.STATION_INFO_CONDITION % (UITokens.STATION_INFO_WORKING if working else UITokens.STATION_INFO_NOT_WORKING))
	var fn: Array[String] = []
	for f in def.functions:
		fn.append(tab_name(f))
	out.append(UITokens.STATION_INFO_FUNCTIONS % (", ".join(fn) if not fn.is_empty() else UITokens.STATION_TEXT_NO_SERVICES))
	if not def.production.is_empty():
		out.append(UITokens.STATION_INFO_PRODUCTION)
		for line: Dictionary in def.production:
			out.append(UITokens.STATION_INFO_LINE % [_goods_text(line.get("inputs", {})), _goods_text(line.get("outputs", {}))])
	out.append(UITokens.STATION_INFO_PERSONNEL)
	return out


static func _goods_text(goods: Dictionary) -> String:
	if goods.is_empty():
		return UITokens.STATION_TEXT_NO_SERVICES
	var parts: Array[String] = []
	for g in goods:
		var gd: GoodDefinition = ContentRegistry.get_good(StringName(g))
		var item_name: String = gd.display_name if gd != null else Fit.item_name(String(g))
		parts.append("%d %s" % [int(goods[g]), item_name.to_upper()])
	return ", ".join(parts)


func _add_line(text: String, colour: Color) -> void:
	var l := _data_label(colour)
	l.text = text
	_content.add_child(l)
