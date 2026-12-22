extends Control
class_name SystemMap

## System map (client, system-locations.md §8). A window (~80 % of the screen) with the drawn
## map (SystemMapView: star(s), orbits, belts, location dots) and a location list; a click on a
## dot or a row selects, the row's WARP button emits request_warp(id). Reads definitions from
## LocationDirectory, never instance state. Also turns a galaxy-map jump confirm
## (warp_destination_selected) into request_warp to that system's arrival location.
## Owns the full-screen map window and its tabs 1 LOCAL / 2 SYSTEM / 3 GALAXY (system-galaxy_map.md §4.1).
## The LOCAL view (system-local_map.md) is a LocalMapView in the same window; GALAXY is the
## galaxy_map game mode. While open, a focus Control takes every key (captured focus).

var _current: StringName = &""
var _panel: PanelContainer
var _title: Label
var _map: SystemMapView
var _local_map: LocalMapView
var _local: bool = false   # the window shows the LOCAL view
var _open: bool = false    # the map window is open (any tab)
var _return_mode: String = "pilot"   # game mode when the window opened
var _focus: Control        # holds the keyboard focus while the window is open
var _list: VBoxContainer
var _rows: Dictionary = {}   # location id → { row, select: Button, warp: Button (null = current) }
var _selected: StringName = &""
var _cancel: Button
var _switch: HBoxContainer
var _btn_local: Button
var _btn_system: Button
var _btn_galaxy: Button
var _galaxy_open: bool = false
var _layer: CanvasLayer   # own layer so the window draws above HUD and tactical panels
var _transits: Dictionary = {}   # lead net_id → WarpTransit (every player's in-system transit, Q4)
var _hint: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer = CanvasLayer.new()
	_layer.layer = UITokens.MAP_CANVAS_LAYER
	add_child(_layer)
	_build()
	_panel.visible = false
	_build_focus()
	_build_switch()
	GameEventBus.shown_location_changed.connect(func(id: StringName) -> void:
		_current = id
		if _panel.visible:
			_refresh())
	GameEventBus.warp_transit_changed.connect(func(d: Dictionary) -> void:
		var w := WarpTransit.from_dict(d)
		var had_own := _own_transit() != null
		_transits[w.net_id] = w
		if _panel.visible and had_own != (_own_transit() != null):
			_refresh())
	GameEventBus.warp_transit_ended.connect(func(net_id: int) -> void:
		_transits.erase(net_id)
		for k in [&"path", &"flip", &"fleet"]:
			_map.clear_overlay(StringName("tr_%d_%s" % [net_id, k])))
	GameEventBus.warp_destination_selected.connect(func(system_id: StringName) -> void:
		GameEventBus.request_warp.emit(LocationDirectory.arrival_of(system_id)))
	GameEventBus.gate_menu_requested.connect(func() -> void:   # the dock key at a woken ancient gate
		if _open or PlayerState.game_mode != "pilot":
			return
		PlayerState.gate_menu = true
		_open_window()
		_show_galaxy_view())
	GameEventBus.game_mode_changed.connect(func(o: String, n: String) -> void:
		_galaxy_open = n == "galaxy_map"
		if o == "galaxy_map":
			PlayerState.gate_menu = false
		if o == "galaxy_map" and _open and not _panel.visible:
			_close()   # the galaxy closed from outside the window (JUMP)
		_update_switch())


## Window closed: M opens it. Open: the focus Control gets the keys (_on_focus_input).
func _unhandled_input(event: InputEvent) -> void:
	if not _open and event.is_action_pressed("toggle_map"):
		_open_window()
		get_viewport().set_input_as_handled()
	elif not _open and event.is_action_pressed("scan"):   # system-discovery.md Build 10
		GameEventBus.request_scan.emit()
		get_viewport().set_input_as_handled()


## Captured focus (system-galaxy_map.md §4.1): every key ends here while the window is open.
func _on_focus_input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventAction):
		return
	_focus.accept_event()
	if not event.is_pressed() or event.is_echo():
		return
	if _panel.visible and _local and event.is_action("tactical_stop") and _local_map.stop_selected():
		return   # Esc / S on LOCAL with a selection stops the ships
	if event.is_action("toggle_map") or (event is InputEventKey and event.keycode == KEY_ESCAPE):
		_close()
	elif event.is_action("scan"):
		GameEventBus.request_scan.emit()
	elif event.is_action("map_tab_1"):
		_show_local_view()
	elif event.is_action("map_tab_2"):
		_show_system_view()
	elif event.is_action("map_tab_3"):
		_show_galaxy_view()


func _process(_delta: float) -> void:
	var ship = PlayerState.get_active_ship()
	_cancel.visible = is_instance_valid(ship) and ship.warp_state == "CHARGING"
	_btn_local.disabled = _own_transit() != null
	if _open and not _focus.has_focus():
		_focus.grab_focus()   # a click on a focusable control must not end the capture
	if _panel.visible and _local and _own_transit() != null:
		_show_system_view()
	if _panel.visible:
		_draw_transits()
		_update_rows()


## Own fleet's transit, or null.
func _own_transit() -> WarpTransit:
	for w: WarpTransit in _transits.values():
		if w.owner_peer == Session.local_peer:
			return w
	return null


## Transit markers (system-warp_transition.md §2.3): fleet marker with ETA, remaining path, and the
## flip point until it is passed. Positions come from the transit state, no network per frame.
func _draw_transits() -> void:
	var system_id := LocationDirectory.system_of(_current)
	for w: WarpTransit in _transits.values():
		var key := "tr_%d_" % w.net_id
		if w.system_id != system_id:
			for k in ["path", "flip", "fleet"]:
				_map.clear_overlay(StringName(key + k))
			continue
		var t := w.now()
		var own := w.owner_peer == Session.local_peer
		var col := UITokens.ACCENT if own else UITokens.TAC_ACCENT
		var pos: Vector3 = w.sample(t).pos
		var path := PackedVector3Array([pos])
		for l: Dictionary in w.legs:
			if float(l.t0) > t:
				path.append(l.p0)
		path.append(w.destination())
		_map.set_overlay(StringName(key + "path"), path, Color(col, 0.5))
		var last: Dictionary = w.legs[-1]
		if t < float(last.t0) + float(last.flip):
			_map.set_overlay(StringName(key + "flip"), PackedVector3Array([w.flip_point()]),
				Color(col, 0.6), "FLIP")
		else:
			_map.clear_overlay(StringName(key + "flip"))
		var eta := maxf(0.0, w.end_time() - t)
		_map.set_overlay(StringName(key + "fleet"), PackedVector3Array([pos]), col,
			("ETA %.1f s" if own else "P%d  ETA %%.1f s" % w.owner_peer) % eta)


# ─── Map window and tabs (system-galaxy_map.md §4.1) ─────────────────────────

func _open_window() -> void:
	_open = true
	_return_mode = PlayerState.game_mode if PlayerState.game_mode != "galaxy_map" else "pilot"
	_focus.visible = true
	_focus.grab_focus()
	GameEventBus.system_map_toggled.emit(true)
	if _own_transit() == null:
		_show_local_view()
	else:
		_show_system_view()


func _close() -> void:
	if not _open:
		return
	_open = false
	_set_panel(false)
	_focus.release_focus()
	_focus.visible = false
	if _galaxy_open:
		PlayerState.request_mode(_return_mode)
	GameEventBus.system_map_toggled.emit(false)
	_update_switch()


## The LOCAL / SYSTEM panel (hidden on GALAXY and when the window is closed).
func _set_panel(open: bool) -> void:
	if open == _panel.visible:
		return
	_panel.visible = open
	if open:
		_refresh()
	_update_switch()


func _show_local_view() -> void:
	if _own_transit() == null:
		_show_window(true)


func _show_system_view() -> void:
	_show_window(false)


func _show_window(local: bool) -> void:
	var changed := local != _local
	_local = local
	if not _panel.visible:
		_set_panel(true)   # before leaving the galaxy: the mode handler sees the window still open
	elif changed:
		_refresh()
		_update_switch()
	if _galaxy_open:
		PlayerState.request_mode(_return_mode)


func _show_galaxy_view() -> void:
	if _galaxy_open:
		return
	_set_panel(false)
	PlayerState.request_mode("galaxy_map")


func _update_switch() -> void:
	_switch.visible = _open
	_style_switch_button(_btn_local, _panel.visible and _local)
	_style_switch_button(_btn_system, _panel.visible and not _local)
	_style_switch_button(_btn_galaxy, _galaxy_open)


func _build_focus() -> void:
	_focus = Control.new()
	_focus.name = "MapFocus"
	_focus.set_anchors_preset(Control.PRESET_FULL_RECT)
	_focus.mouse_filter = Control.MOUSE_FILTER_IGNORE   # the mouse still reaches the views and the galaxy camera
	_focus.focus_mode = Control.FOCUS_ALL
	_focus.visible = false
	_focus.gui_input.connect(_on_focus_input)
	_layer.add_child(_focus)


func _build_switch() -> void:
	_switch = HBoxContainer.new()
	_switch.name = "ViewSwitch"
	_switch.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE,
		UITokens.SPACE_LG)
	_switch.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_switch.add_theme_constant_override("separation", 4)
	_layer.add_child(_switch)
	_btn_local = _make_switch_button("1  LOCAL", _show_local_view)
	_btn_system = _make_switch_button("2  SYSTEM", _show_system_view)
	_btn_galaxy = _make_switch_button("3  GALAXY", _show_galaxy_view)
	_update_switch()


func _make_switch_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(120, 32)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	_switch.add_child(b)
	return b


func _style_switch_button(b: Button, active: bool) -> void:
	UITokens.style_button(b, active)


func _refresh() -> void:
	_map.visible = not _local
	_local_map.visible = _local
	_rows.clear()
	_selected = &""
	for c in _list.get_children():
		c.queue_free()
	if _local:
		_refresh_local()
		return
	var system_id := LocationDirectory.system_of(_current)
	_title.text = "SYSTEM MAP — %s" % String(system_id).to_upper()
	# In transit every location (the one left too) is a valid new destination.
	var here := &"" if _own_transit() != null else _current
	_hint.text = "WARP changes the destination.  M / Esc: close." if here == &"" \
		else "WARP on a list row to travel.  1 / 2 / 3: tabs.  M / Esc: close."
	_map.set_system(system_id, here)
	for d in LocationDirectory.get_system(system_id):
		if PlayerState.knows_location(d) or PlayerState.is_pip(d):
			_add_row(d, d.id == here)


func _refresh_local() -> void:
	var def := LocationDirectory.get_definition(_current)
	_title.text = "LOCAL MAP — %s" % (def.display_name.to_upper() if def else "")
	_hint.text = "Left: select.  Right: order.  Wheel: zoom.  Middle drag: pan.  1 / 2 / 3: tabs.  M / Esc: close."
	_local_map.open(LocationDirectory.radius_of(def), def)
	for node: Node3D in _local_map.listed():
		var b := _list_button(_local_map.name_of(node))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			if is_instance_valid(node):
				_local_map.focus(node))
		_list.add_child(b)


func _add_row(d: LocationDefinition, is_here: bool) -> void:
	var row := HBoxContainer.new()
	_list.add_child(row)
	var select := _list_button("Unknown signal   [pip]" if PlayerState.is_pip(d) else "%s   [%s]%s" % [
		d.display_name, String(d.kind).replace("_", " "), "   (here)" if is_here else ""])
	select.alignment = HORIZONTAL_ALIGNMENT_LEFT
	select.clip_text = true
	select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	select.disabled = is_here
	select.pressed.connect(_select.bind(d.id))
	row.add_child(select)
	var warp: Button = null
	if not is_here:
		warp = _list_button("WARP")
		warp.visible = false
		warp.pressed.connect(_on_warp_pressed.bind(d.id))
		row.add_child(warp)
	_rows[d.id] = { "row": row, "select": select, "warp": warp }


func _list_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	_style_list_button(b, false)
	return b


func _style_list_button(b: Button, active: bool) -> void:
	UITokens.style_button(b, active)
	UITokens.apply_font_data(b, UITokens.SIZE_DATA)


func _select(id: StringName) -> void:
	if not _rows.has(id) or _rows[id].warp == null:
		return
	_selected = id
	for k: StringName in _rows:
		_style_list_button(_rows[k].select, k == id)
	_map.set_selected(id)


## Row hover is polled: the row's own buttons take the mouse, so enter / exit signals would flicker.
func _update_rows() -> void:
	var mouse := get_global_mouse_position()
	var in_list := (_list.get_parent() as Control).get_global_rect().has_point(mouse)
	var hovered := &""
	for id: StringName in _rows:
		var r: Dictionary = _rows[id]
		var on := in_list and (r.row as Control).get_global_rect().has_point(mouse)
		if on:
			hovered = id
		if r.warp != null:
			r.warp.visible = on or id == _selected
	_map.set_list_hover(hovered)


func _on_warp_pressed(id: StringName) -> void:
	if _own_transit() != null:
		GameEventBus.request_warp_retarget.emit(id)   # map stays open to show the new course
		return
	GameEventBus.request_warp.emit(id)
	_close()


func _build() -> void:
	_panel = PanelContainer.new()
	var margin := (1.0 - UITokens.MAP_WINDOW_FRACTION) * 0.5
	_panel.anchor_left = margin
	_panel.anchor_top = margin
	_panel.anchor_right = 1.0 - margin
	_panel.anchor_bottom = 1.0 - margin
	var sb := UITokens.panel_style()
	sb.bg_color = UITokens.SURFACE_OPAQUE   # full screen: the HUD must not show through
	sb.set_content_margin_all(UITokens.SPACE_LG)
	_panel.add_theme_stylebox_override("panel", sb)
	_layer.add_child(_panel)

	var vb := VBoxContainer.new()
	_panel.add_child(vb)
	_title = Label.new()
	UITokens.apply_font_label_weight(_title, UITokens.SIZE_TITLE, UITokens.WEIGHT_BOLD)
	_title.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	vb.add_child(_title)

	var hb := HBoxContainer.new()
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(hb)
	_map = SystemMapView.new()
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.location_clicked.connect(_select)
	hb.add_child(_map)
	_local_map = LocalMapView.new()
	_local_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_local_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_local_map.visible = false
	hb.add_child(_local_map)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = UITokens.MAP_LIST_RATIO
	hb.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)

	_cancel = Button.new()
	_cancel.text = "CANCEL WARP CHARGE"
	UITokens.style_button(_cancel)
	_cancel.visible = false
	_cancel.pressed.connect(func() -> void: GameEventBus.request_warp.emit(&""))
	vb.add_child(_cancel)

	_hint = Label.new()
	UITokens.apply_font_data(_hint, UITokens.SIZE_DATA_SMALL)
	_hint.add_theme_color_override("font_color", UITokens.TEXT_MUTED)
	vb.add_child(_hint)
