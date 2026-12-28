extends Control
class_name LocalMapView

## Drawn local map of the shown location (client, system-local_map.md). North up: world X right,
## world -Z up. Reads the shown instance's EntityRegistry (as Radar does) and sends the tactical
## order requests; the server does the ownership checks. Keeps its own ship selection.

var _radius_m: float = 100000.0          # location boundary
var _center := Vector2.ZERO              # world XZ at the middle of the view
var _half_m := UITokens.LOCAL_MAP_START_HALF_M   # world metres at half the view height
var _selected: Array[int] = []           # own ship net_ids that receive orders
var _picked: Node3D = null               # last clicked other object (data only)
var _paths := {}                         # leader ship -> Array of waypoints
var _mouse := Vector2.ZERO
var _press := Vector2.ZERO
var _pressed := false
var _boxing := false
var _right_from := Vector2.INF   # right button down here; INF after it became a drag
var _dock_button := Button.new()         # shown at a picked station
var _cruise_button := Button.new()       # shown at a picked station site (system-cruise.md)
var _buttons := HBoxContainer.new()      # DOCK, CRUISE
var _def: LocationDefinition = null      # shown location (gate and code site markers, S9)
var _gate_box := VBoxContainer.new()     # common gate button (system-sites_gate.md §6)
var _gate_button := Button.new()
var _scan_button := Button.new()         # top left (system-discovery.md Build 10)
var _scanning := false

## Discovery tiers of a body on the map (system-discovery.md Build 10).
const TIER_HIDDEN := 0
const TIER_CONTACT := 1
const TIER_KNOWN := 2


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	UITokens.style_button(_dock_button)
	_dock_button.focus_mode = Control.FOCUS_NONE
	_dock_button.visible = false
	_dock_button.pressed.connect(dock_picked)
	_buttons.add_theme_constant_override("separation", UITokens.SPACE_SM)
	_buttons.visible = false
	_buttons.add_child(_dock_button)
	add_child(_buttons)
	UITokens.style_button(_cruise_button)
	_cruise_button.focus_mode = Control.FOCUS_NONE
	_cruise_button.visible = false
	_cruise_button.text = "CRUISE"
	_cruise_button.pressed.connect(cruise_picked)
	_buttons.add_child(_cruise_button)
	UITokens.style_button(_gate_button)
	_gate_button.focus_mode = Control.FOCUS_NONE
	_gate_button.pressed.connect(gate_pressed)
	_gate_box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	_gate_box.visible = false
	_gate_box.add_child(_gate_button)
	add_child(_gate_box)
	_gate_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN   # top right corner, grows left
	_gate_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, UITokens.SPACE_LG)
	UITokens.style_button(_scan_button)
	_scan_button.focus_mode = Control.FOCUS_NONE
	_scan_button.text = "SCAN  [C]"
	_scan_button.pressed.connect(func() -> void: GameEventBus.request_scan.emit())
	add_child(_scan_button)
	_scan_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, UITokens.SPACE_LG)
	GameEventBus.scan_started.connect(func(_sec: float) -> void:
		_scanning = true
		_scan_button.disabled = true
		_scan_button.text = "SCANNING")
	GameEventBus.scan_completed.connect(func(sites: int, pips: int) -> void:
		_scanning = false
		_scan_button.disabled = false
		_scan_button.text = "SCAN  [C]  ·  +%d SITES  +%d PIPS" % [sites, pips])
	GameEventBus.group_path_changed.connect(func(ship: Node, path: Array) -> void:
		if path.is_empty():
			_paths.erase(ship)
		else:
			_paths[ship] = path)


## Centre on the controlled ship and select all own ships.
func open(radius_m: float, def: LocationDefinition = null) -> void:
	_radius_m = radius_m
	_def = def
	_half_m = UITokens.LOCAL_MAP_START_HALF_M
	var me := _controlled()
	_center = _flat(me.global_position) if me else Vector2.ZERO
	_picked = null
	_pressed = false
	_boxing = false
	_selected.clear()
	for s in _ships():
		if _is_own(s):
			_selected.append(EntityRegistry.id_of(s))


func selected() -> Array[int]:
	return _selected.duplicate()


## Side list order: stations first, then own ships.
func listed() -> Array:
	return _query(&"station") + _ships().filter(_is_own)


func focus(node: Node3D) -> void:
	_center = _flat(_pos(node))
	if _is_own(node):
		_selected = [EntityRegistry.id_of(node)]
		_picked = null
	else:
		_picked = node


func name_of(node: Node3D) -> String:
	if node is Station:
		var st := node as Station
		var n := st.definition.display_name if st.definition else ""
		return "%s   [station]" % (n if n != "" else String(st.role).replace("_", " "))
	if node is Ship:
		return "%s   [%s]" % [(node as Ship).display_name, "own" if _is_own(node)
				else ("hostile" if node.is_in_group("enemies") else "ship")]
	if node is SiteBody and (node as SiteBody).is_scanned(PlayerState.ore_scans):
		return (node as SiteBody).ore_text()
	if node is SiteBody and not _loose(node):
		var look := (node as SiteBody).look
		if tier_of(node) != TIER_KNOWN:
			return "Contact   [unknown]"
		var fd: FlotsamDefinition = ContentRegistry.flotsam.get(String(look.get("flotsam_id", "")))
		if fd != null:
			return "%s   [flotsam]" % fd.display_name
		return "%s   [%s]" % [String(look.get("name", "Site")), _category(String(look.get("site_key", "")))]
	return "Asteroid   [%s]" % String(node.get(&"size_tier"))


## A rock of an `asteroids` spawn table: it has ore but no site.
func _loose(node: Node3D) -> bool:
	var look := (node as SiteBody).look
	return String(look.get("site_key", "")) == "" and look.has("ore_type") and not look.has("flotsam_id")


## Category of a site key of the shown location ("site" when it is not found).
func _category(key: String) -> String:
	var i := int(key.get_slice("@", 1))
	if _def == null or key == "" or i < 0 or i >= _def.sites.size():
		return "site"
	var sd: SiteDefinition = ContentRegistry.sites.get(String((_def.sites[i] as Dictionary).get("site_id", "")))
	return sd.category if sd != null else "site"


## Tier of a body (asteroid kind): KNOWN = a body of a known site or scanned hidden flotsam;
## hidden types (mines, hidden flotsam) are HIDDEN until scanned; any other body is a CONTACT within
## SitesConfig.contact_range_m of the controlled ship, else HIDDEN (system-local_map.md decision 3).
func tier_of(n: Node3D) -> int:
	var look: Dictionary = (n as SiteBody).look if n is SiteBody else {}
	var key := String(look.get("site_key", ""))
	if key != "" and PlayerState.knows_site(key):
		return TIER_KNOWN
	if bool(look.get("hidden_until_scanned", false)):
		return TIER_KNOWN if key == "" and PlayerState.scanned_objects.has(EntityRegistry.id_of(n)) else TIER_HIDDEN
	var me := _controlled()
	var r := SiteGenerator.config().contact_range_m
	return TIER_CONTACT if me != null and me.global_position.distance_squared_to(n.global_position) <= r * r else TIER_HIDDEN


# ─── View transform ──────────────────────────────────────────────────────────

func world_to_view(p: Vector3) -> Vector2:
	return size * 0.5 + (_flat(p) - _center) * _scale()


func view_to_world(v: Vector2) -> Vector3:
	var w := _center + (v - size * 0.5) / _scale()
	return Vector3(w.x, 0.0, w.y)


## Zoom by `factor` (< 1 = closer); the world point under `at` stays under it.
func zoom_at(at: Vector2, factor: float) -> void:
	var before := view_to_world(at)
	_half_m = clampf(_half_m * factor, UITokens.LOCAL_MAP_MIN_HALF_M, _radius_m)
	_center += _flat(before - view_to_world(at))


func pan(delta_px: Vector2) -> void:
	_center -= delta_px / _scale()


func _scale() -> float:
	return maxf(size.y, 1.0) * 0.5 / _half_m


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


# ─── Entities ────────────────────────────────────────────────────────────────

func _query(kind: StringName) -> Array:
	return EntityRegistry.of(self).query(kind).filter(func(n: Node) -> bool:
		return n.is_inside_tree() and not n.is_queued_for_deletion() \
				and (not n is Station or PlayerState.knows_site((n as Station).site_key)) \
				and (kind != &"asteroid" or tier_of(n) != TIER_HIDDEN))   # hidden sites and tiers (system-discovery.md)


func _ships() -> Array:
	return _query(&"ship")


func _controlled() -> Node3D:
	var s = PlayerState.get_active_ship()
	return s if is_instance_valid(s) and s.is_inside_tree() else null


static func _is_own(node: Node) -> bool:
	if not node is Ship or not node.is_in_group("player_fleet"):
		return false
	var peer: int = (node as Ship).owner_peer
	return peer == Session.local_peer or (peer == 0 and not Session.is_client())


static func _pos(node: Node3D) -> Vector3:
	return (node as Station).nav_center() if node is Station else node.global_position


## Marker radius in px: a station draws at its true size when that is larger.
func _marker(node: Node3D) -> float:
	if node is Station:
		return maxf(UITokens.MAP_STAR_RADIUS, (node as Station).nav_radius * _scale())
	return UITokens.MAP_DOT_RADIUS if node is Ship else UITokens.MAP_LINE_WIDTH * 2.0


## Object under a view position: ships before stations before asteroids.
func pick(at: Vector2) -> Node3D:
	for kind: StringName in [&"ship", &"station", &"asteroid"]:
		var best: Node3D = null
		var best_d := INF
		for n: Node3D in _query(kind):
			var d := at.distance_to(world_to_view(_pos(n)))
			if d <= maxf(UITokens.MAP_HIT_RADIUS, _marker(n)) and d < best_d:
				best = n
				best_d = d
		if best:
			return best
	return null


# ─── Selection and orders ────────────────────────────────────────────────────

func left_click(at: Vector2, add: bool) -> void:
	var hit := pick(at)
	if hit != null and _is_own(hit):
		var id := EntityRegistry.id_of(hit)
		if not add:
			_selected = [id]
		elif id in _selected:
			_selected.erase(id)
		else:
			_selected.append(id)
		_picked = null
	elif hit != null:
		_picked = hit
	else:
		_picked = null
		if not add:
			_selected.clear()


func box_select(rect: Rect2, add: bool) -> void:
	if not add:
		_selected.clear()
	for s: Node3D in _ships():
		var id := EntityRegistry.id_of(s)
		if _is_own(s) and rect.has_point(world_to_view(s.global_position)) and not id in _selected:
			_selected.append(id)


func right_click(at: Vector2) -> void:
	var ids := _live_selection()
	var hit := pick(at)
	if ids.is_empty() or (hit != null and _is_own(hit)):
		return
	_take_orders(ids)
	if hit is Station:
		GameEventBus.request_tactical_dock.emit(ids, (hit as Station).station_key)
	elif hit != null and hit.is_in_group("enemies"):
		GameEventBus.request_tactical_attack.emit(ids, EntityRegistry.id_of(hit), "replace")
	elif hit != null and hit.is_in_group("asteroids"):
		GameEventBus.request_tactical_mine.emit(ids, EntityRegistry.id_of(hit), "replace")
	else:
		GameEventBus.request_tactical_move.emit(ids, view_to_world(at).limit_length(_radius_m), "replace")


## DOCK button: the controlled ship and its escorts dock, as with the dock key.
func dock_picked() -> void:
	if is_instance_valid(_picked) and _picked is Station:
		GameEventBus.request_dock.emit((_picked as Station).station_key)


## CRUISE button: the controlled ship cruises to the picked station site (the server checks it).
func cruise_picked() -> void:
	if is_instance_valid(_picked) and _picked is Station:
		var me := _controlled()
		if me != null:
			var ids: Array[int] = [EntityRegistry.id_of(me)]
			_take_orders(ids)
		GameEventBus.request_cruise.emit((_picked as Station).site_key)


# ─── Gates (system-sites_gate.md §6, S9) ──────────────────────────────────────

## Index of the shown location's gate site when the player knows it, else -1.
func gate_index() -> int:
	if _def == null:
		return -1
	var i := GateNetwork.gate_site_index(_def)
	return i if i >= 0 and PlayerState.knows_site(SiteGenerator.site_key(_def.id, i)) else -1


func _gate_role() -> String:
	var k: LocationKind = ContentRegistry.get_location_kind(_def.kind) if _def else null
	return k.galaxy_pass if k else "none"


## GATE button: a common gate is a shortcut (system-sites_gate.md §3): beyond use_radius_m the ship
## cruises to the gate (then the near prompt asks), inside it the auto fly-through starts. An ancient
## gate has no button here (system-sites_ancient_gate.md §6).
func gate_pressed() -> void:
	if _gate_role() == "jump_gate":
		var me := _controlled()
		var i := gate_index()
		if me != null and i >= 0 and _flat(me.global_position).distance_to(_flat((_def.sites[i] as Dictionary).get("position", Vector3.ZERO))) \
				> GateNetwork.config().use_radius_m:
			GameEventBus.request_cruise.emit(SiteGenerator.site_key(_def.id, i))
		else:
			GameEventBus.request_gate_jump.emit("")
		return
	return   # an ancient gate has no local map button (system-sites_ancient_gate.md §6)


func _update_gate_button() -> void:
	var i := gate_index()
	var me := _controlled()
	_gate_box.visible = i >= 0 and me != null and _gate_role() == "jump_gate"
	if not _gate_box.visible:
		return
	var p: Vector3 = (_def.sites[i] as Dictionary).get("position", Vector3.ZERO)
	var d := _flat(me.global_position).distance_to(_flat(p))
	var far := d > GateNetwork.use_radius(ContentRegistry.get_location_kind(_def.kind))
	var common := _gate_role() == "jump_gate"
	_gate_button.disabled = far and not common   # a common gate far away: the button cruises there
	var gs := StarField.get_galaxy_seed()
	var toll := GateNetwork.toll_of(_def.system_id, gs)
	var text := "GATE → %s · %s" % [String(GateNetwork.partner_of(_def.system_id, gs)).to_upper(),
		UITokens.GATE_TEXT_TOLL % toll if toll > 0 else UITokens.GATE_TEXT_NO_TOLL] \
		if common else ""
	_gate_button.text = text + (" · %.1f km" % (d / 1000.0) if far else "")
	_gate_box.reset_size()


## Places the DOCK button under a picked station. Beyond the request range it is disabled.
func _update_dock_button() -> void:
	var me := _controlled()
	var st: Station = _picked as Station if is_instance_valid(_picked) else null
	_buttons.visible = st != null and me != null and st.is_inside_tree()
	_dock_button.visible = _buttons.visible
	if not _buttons.visible:
		return
	var d := Vector2(me.global_position.x - st.nav_center().x, me.global_position.z - st.nav_center().z).length() - st.nav_radius
	_dock_button.disabled = d > ContentRegistry.get_station_config().dock_request_range_m
	_dock_button.text = "DOCK · %.1f km" % (d / 1000.0) if _dock_button.disabled else "DOCK"
	# CRUISE: a known station site, beyond the stop distance (system-cruise.md).
	_cruise_button.visible = st.site_key != "" and PlayerState.knows_site(st.site_key)
	_cruise_button.disabled = d <= SiteGenerator.config().cruise_brake_margin_m
	_buttons.reset_size()
	var at := world_to_view(st.nav_center()) + Vector2(-_dock_button.size.x * 0.5, _marker(st) + UITokens.SPACE_SM)
	_buttons.position = at.clamp(Vector2.ZERO, (size - _buttons.size).max(Vector2.ZERO))


## N-20: pilot control cancels the controlled ship's order, so an order for it goes to Tactical.
func _take_orders(ids: Array[int]) -> void:
	var me := _controlled()
	if me != null and EntityRegistry.id_of(me) in ids:
		PlayerState.request_mode("tactical")


## The selection without ships that left or died.
func _live_selection() -> Array[int]:
	var reg := EntityRegistry.of(self)
	_selected = _selected.filter(func(id: int) -> bool: return reg.get_entity(id) != null)
	return _selected.duplicate()


# ─── Input ───────────────────────────────────────────────────────────────────

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
		if _right_from.distance_to(_mouse) >= UITokens.LOCAL_MAP_DRAG_PX:
			_right_from = Vector2.INF
		if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE \
				or (event.button_mask & MOUSE_BUTTON_MASK_RIGHT and _right_from == Vector2.INF):
			pan(event.relative)
		if _pressed and _press.distance_to(_mouse) >= UITokens.LOCAL_MAP_DRAG_PX:
			_boxing = true
	elif event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP when e.pressed:
				zoom_at(e.position, 1.0 / UITokens.LOCAL_MAP_ZOOM_STEP)
			MOUSE_BUTTON_WHEEL_DOWN when e.pressed:
				zoom_at(e.position, UITokens.LOCAL_MAP_ZOOM_STEP)
			MOUSE_BUTTON_RIGHT:
				if e.pressed:
					_right_from = e.position
				elif _right_from != Vector2.INF:
					right_click(e.position)
			MOUSE_BUTTON_LEFT:
				if e.pressed:
					_pressed = true
					_press = e.position
				elif _pressed:
					if _boxing:
						box_select(Rect2(_press, e.position - _press).abs(), e.shift_pressed)
					else:
						left_click(e.position, e.shift_pressed)
					_pressed = false
					_boxing = false
	elif event is InputEventPanGesture:
		pan(-event.delta * UITokens.MAP_GESTURE_PAN_PX)
	accept_event()


## `tactical_stop` on this tab. The map window holds the keys and calls this (system-galaxy_map.md §4.1).
## Returns false when nothing is selected (Esc then closes the window).
func stop_selected() -> bool:
	var ids := _live_selection()
	if ids.is_empty():
		return false
	GameEventBus.request_tactical_stop.emit(ids)
	return true


# ─── Drawing ─────────────────────────────────────────────────────────────────

func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_update_dock_button()
		_update_gate_button()
		queue_redraw()


func _draw() -> void:
	PerformanceMonitor.begin("LocalMap.draw")
	var k := _scale()
	var w := UITokens.MAP_LINE_WIDTH
	var font := UITokens.get_font_data()
	var fs := UITokens.SIZE_DATA_SMALL
	draw_arc(world_to_view(Vector3.ZERO), _radius_m * k, 0.0, TAU, 256, UITokens.STATUS_WARNING, w, true)

	for ship in _paths.keys():
		if not is_instance_valid(ship) or not ship.is_inside_tree():
			_paths.erase(ship)
			continue
		var pts := PackedVector2Array([world_to_view(ship.global_position)])
		for p: Vector3 in _paths[ship]:
			pts.append(world_to_view(p))
		draw_polyline(pts, UITokens.TAC_ACCENT_DIM, UITokens.GROUP_PATH_WIDTH, true)
		draw_arc(pts[-1], UITokens.GROUP_PATH_DEST_RADIUS, 0.0, TAU, 24, UITokens.TAC_ACCENT, w, true)

	var me := _controlled()
	if me != null:   # contact range, and the scan range while a scan runs (system-discovery.md Build 10)
		var c := world_to_view(me.global_position)
		draw_arc(c, SiteGenerator.config().contact_range_m * k, 0.0, TAU, 128, UITokens.BORDER, w, true)
		if _scanning:
			draw_arc(c, SiteGenerator.config().scan_range_m * k, 0.0, TAU, 128, UITokens.TAC_ACCENT_DIM, w, true)
	for a: Node3D in _query(&"asteroid"):
		var ap := world_to_view(a.global_position)
		if a is SiteBody and (a as SiteBody).is_scanned(PlayerState.ore_scans):   # marked ore (system-mining.md §4.6)
			draw_circle(ap, UITokens.MAP_DOT_RADIUS, UITokens.ACCENT_DIM)
		elif not a is SiteBody or _loose(a):
			draw_circle(ap, _marker(a), UITokens.TEXT_MUTED)
		elif tier_of(a) == TIER_KNOWN:
			draw_circle(ap, _marker(a), UITokens.TEXT_SECONDARY)
		else:
			draw_arc(ap, _marker(a), 0.0, TAU, 12, UITokens.TEXT_MUTED, w, true)
	for st: Node3D in _query(&"station"):
		draw_arc(world_to_view(_pos(st)), _marker(st), 0.0, TAU, 48, UITokens.TEXT_PRIMARY, w, true)
	# Large natural sites are always shown, at their size (system-discovery.md).
	if _def != null:
		var scfg := ContentRegistry.get_station_config()
		for i in _def.sites.size():
			var s: Dictionary = _def.sites[i]
			var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
			if sd == null or not sd.always_visible:
				continue
			var fld := SiteGenerator.site_field(_def, i)
			var r := float(fld["radius"]) if not fld.is_empty() else SiteGenerator.footprint(sd, scfg)
			var at := world_to_view(s.get("position", Vector3.ZERO))
			var rpx := maxf(r * k, UITokens.MAP_RING_RADIUS)
			draw_arc(at, rpx, 0.0, TAU, 48, UITokens.TEXT_MUTED, w, true)
			draw_string(font, at + Vector2(rpx + UITokens.SPACE_SM, fs * 0.5), sd.display_name,
					HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITokens.TEXT_MUTED)
	# Known gate and code sites (S9): placeholder markers, no entity.
	if _def != null:
		for i in _def.sites.size():
			var s: Dictionary = _def.sites[i]
			var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
			if sd == null or not (sd.category == "gate" or (s.get("params", {}) as Dictionary).has("gate_code")) \
					or not PlayerState.knows_site(SiteGenerator.site_key(_def.id, i)):
				continue
			var at := world_to_view(s.get("position", Vector3.ZERO))
			draw_arc(at, UITokens.MAP_RING_RADIUS, 0.0, TAU, 32, UITokens.TAC_ACCENT, w, true)
			draw_string(font, at + Vector2(UITokens.MAP_RING_RADIUS + UITokens.SPACE_SM, fs * 0.5), sd.display_name,
					HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITokens.TAC_ACCENT)
	for s: Node3D in _ships():
		var col := UITokens.TEXT_SECONDARY
		if s == me:
			col = UITokens.ACCENT
		elif _is_own(s):
			col = UITokens.TAC_ACCENT
		elif PlayerState.jam_masked(s):   # system-jamming.md §7
			col = UITokens.JAM_UNKNOWN
		elif s.is_in_group("enemies"):
			col = UITokens.STATUS_DANGER
		var p := world_to_view(s.global_position)
		draw_circle(p, _marker(s), col)
		if EntityRegistry.id_of(s) in _selected:
			draw_arc(p, UITokens.MAP_RING_RADIUS, 0.0, TAU, 32, col, w, true)
	for d: Vector3 in PlayerState.jam_decoys():
		draw_circle(world_to_view(d), UITokens.MAP_DOT_RADIUS, UITokens.JAM_UNKNOWN)

	# Name and distance: hovered, picked, and a single selected ship (a group would overprint).
	var named: Array = [pick(_mouse), _picked if is_instance_valid(_picked) else null]
	var sel := _live_selection()
	if sel.size() == 1:
		named.append(EntityRegistry.of(self).get_entity(sel[0]))
	var done: Array = []
	for n in named:
		if n == null or n in done or not n.is_inside_tree():
			continue
		done.append(n)
		var text := name_of(n)
		if me != null and n != me:
			text += "   %.1f km" % (me.global_position.distance_to(_pos(n)) / 1000.0)
		draw_string(font, world_to_view(_pos(n)) + Vector2(_marker(n) + UITokens.SPACE_SM, fs * 0.5), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITokens.TEXT_PRIMARY)

	if _boxing:
		draw_rect(Rect2(_press, _mouse - _press).abs(), UITokens.TAC_ACCENT, false, w)

	# Scale bar: the largest 1 / 2 / 5 × 10^n metres that fits.
	var max_m := UITokens.LOCAL_MAP_SCALE_BAR_PX / k
	var step := pow(10.0, floorf(log(max_m) / log(10.0)))
	for f: float in [5.0, 2.0]:
		if step * f <= max_m:
			step *= f
			break
	var from := Vector2(UITokens.SPACE_LG, size.y - UITokens.SPACE_LG)
	draw_line(from, from + Vector2(step * k, 0.0), UITokens.TEXT_SECONDARY, w)
	draw_string(font, from + Vector2(0.0, -UITokens.SPACE_SM), "%s km" % str(step / 1000.0),
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITokens.TEXT_SECONDARY)
	PerformanceMonitor.end("LocalMap.draw")
