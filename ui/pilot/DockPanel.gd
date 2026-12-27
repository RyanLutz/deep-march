extends Control
class_name DockPanel

## Dock key, text panel and lane drawing for docking (system-docking.md §12). Client UI only.
## Child of PilotHUD. Reads the `dock` action, tracks the controlled ship's dock state from
## GameEventBus.dock_state_changed (controlled = true) and sends requests on the bus.
## The panel is full-rect (mouse ignored) so `_draw` can paint the lane; the text box sits
## under the warp panel at the top left. Screen-space points are for UI drawing only.

const MAX_LINES := 5

var _state: StringName = &"free"
var _info: Dictionary = {}
var _own_id: int = 0                 # ship id of the last controlled-ship event
var _prompt_key: String = ""         # station of the shown dock prompt ("" = none)
var _gate_text: String = ""          # shown gate prompt ("" = none, system-sites_gate.md §7)
var _panel: PanelContainer
var _labels: Array[Label] = []
var _lines: Array[String] = []
var _over: bool = false             # speed above the current band limit


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_panel()
	GameEventBus.dock_state_changed.connect(_on_dock_state_changed)
	_refresh()


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UITokens.panel_style())
	_panel.offset_left = UITokens.DOCK_PANEL_LEFT
	_panel.offset_top = UITokens.DOCK_PANEL_TOP
	_panel.custom_minimum_size = Vector2(UITokens.DOCK_PANEL_WIDTH, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UITokens.SPACE_MD)
	_panel.add_child(margin)
	var vbox := VBoxContainer.new()
	margin.add_child(vbox)
	for i in MAX_LINES:
		var l := Label.new()
		l.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
		UITokens.apply_font_data(l, UITokens.SIZE_DATA_SMALL)
		vbox.add_child(l)
		_labels.append(l)


# ─── Read-only getters (tests) ───────────────────────────────────────────────

func lines() -> Array[String]:
	return _lines


func state() -> StringName:
	return _state


func is_panel_visible() -> bool:
	return _panel.visible


# ─── Events ──────────────────────────────────────────────────────────────────

func _on_dock_state_changed(ship_id: int, state: StringName, info: Dictionary) -> void:
	if not info.get("controlled", false):
		return
	_own_id = ship_id
	_toast_for(state, info)
	_state = state
	_info = info
	_refresh()
	queue_redraw()   # clear the lane of the old state


## Toast for a state change (§12.5). Called before `_state` takes the new value.
func _toast_for(state: StringName, info: Dictionary) -> void:
	match state:
		&"requested", &"approaching":
			if info.get("carrier", false):
				if _state not in [&"requested", &"approaching"]:
					_toast(&"dock_berth", &"info", UITokens.DOCK_TEXT_BAY % (int(info.get("berth", 0)) + 1))
			elif state == &"requested" and _state != &"requested":
				var text := UITokens.DOCK_TEXT_BERTH % (int(info.get("berth", 0)) + 1)
				if _far_side(info):
					text += UITokens.DOCK_TEXT_FAR_SIDE
				_toast(&"dock_berth", &"info", text)
		&"docked":
			if _state != &"docked":
				_toast(&"dock_docked", &"success", UITokens.DOCK_TEXT_DOCKED % String(info.get("station_name", "")).to_upper())
		&"free":
			var reason := String(info.get("reason", ""))
			if reason == "undocked":
				_toast(&"dock_undocked", &"success", UITokens.DOCK_TEXT_DONE_UNDOCK)
			else:
				_toast(StringName("dock_refused_" + reason), &"warning",
						UITokens.DOCK_TEXT_FREE % UITokens.DOCK_REASON_TEXT.get(reason, reason.to_upper()))


func _toast(id: StringName, tone: StringName, text: String) -> void:
	GameEventBus.toast_requested.emit(id, tone, text, false)


## True when the berth mouth and the ship are on opposite sides of the station centre.
func _far_side(info: Dictionary) -> bool:
	var ship := _local_ship()
	if ship == null:
		return false
	var st := _station(String(info.get("station_key", "")))
	if st == null:
		return false
	var c: Vector3 = st.nav_center()
	return ((info.get("mouth", c) as Vector3) - c).dot(ship.global_position - c) < 0.0


func _station(key: String) -> Node:
	var ship := _local_ship()
	for st in (EntityRegistry.of(ship).query(&"station") if ship != null else []):
		if st.station_key == key:
			return st
	return null


# ─── Dock prompt ─────────────────────────────────────────────────────────────

## Held toast while a free ship in Pilot mode is near a station (§12.5).
func _update_prompt() -> void:
	var key := ""
	var ship := _local_ship()
	if _state == &"free" and PlayerState.game_mode == "pilot" and ship != null and ship.is_inside_tree():
		key = nearest_station_key(ship.global_position, EntityRegistry.of(ship).query(&"station"),
				ContentRegistry.get_station_config().dock_prompt_range_m)
		key = _nearer_host(ship, key, nearest_carrier_key(ship, ContentRegistry.get_carrier_config().prompt_range_m))
	if key == _prompt_key:
		return
	_prompt_key = key
	if key == "":
		GameEventBus.toast_cleared.emit(&"dock_prompt")
	else:
		GameEventBus.toast_requested.emit(&"dock_prompt", &"info",
				UITokens.DOCK_TEXT_PROMPT % [_dock_key_name(), _host_name(key)], true)


static func _dock_key_name() -> String:
	var events := InputMap.action_get_events(&"dock")
	return (events[0] as InputEventKey).as_text_physical_keycode() if not events.is_empty() else "?"


## Shown name of a dock host: a station, or a carrier (its class name).
func _host_name(key: String) -> String:
	if not CarrierDock.is_key(key):
		return _station_name(_station(key))
	var c := _carrier(key)
	var def := ContentRegistry.get_ship(c.class_id) if c != null else null
	return def.display_name.to_upper() if def != null else ""


## The carrier node (client replica or server ship) of a carrier dock key, or null.
func _carrier(key: String) -> Ship:
	var ship := _local_ship()
	var reg := EntityRegistry.of(ship if ship != null else self)
	return reg.get_entity(CarrierDock.id_of(key)) as Ship if reg != null else null


static func _station_name(st: Node) -> String:
	var def = st.get(&"definition")
	var n: String = def.display_name if def != null else ""
	if n == "":
		n = String(st.get(&"role") if st.get(&"role") != null else "station").replace("_", " ")
	return n.to_upper()


# ─── Gate prompt (system-sites_gate.md §3, §7) ───────────────────────────────

## Held toast while a free ship in Pilot mode is near a known common gate: destination, toll, dock key.
func _update_gate_prompt() -> void:
	var text := ""
	var ship := _local_ship()
	if _state == &"free" and PlayerState.game_mode == "pilot" and ship != null and ship.is_inside_tree() \
			and not ship.is_warp_active() and ship.get_parent() is LocationInstance:
		var g := near_gate((ship.get_parent() as LocationInstance).definition, ship.position)
		if not g.is_empty():
			text = ancient_prompt_text(_dock_key_name(), PlayerState.known_gate_codes.size(),
					PlayerState.woken_gates.has((ship.get_parent() as LocationInstance).definition.system_id)) \
				if g.get("ancient", false) else gate_prompt_text(_dock_key_name(), g.dest, g.toll)
	if text == _gate_text:
		return
	_gate_text = text
	if text == "":
		GameEventBus.toast_cleared.emit(&"gate_prompt")
	else:
		GameEventBus.toast_requested.emit(&"gate_prompt", &"info", text, true)


## {dest: partner system id, toll: int} of the known common gate of `def` within use_radius_m of
## `pos` (location-local), else {}.
static func near_gate(def: LocationDefinition, pos: Vector3) -> Dictionary:
	var k: LocationKind = ContentRegistry.get_location_kind(def.kind) if def != null else null
	if k == null or k.galaxy_pass == "none":
		return {}
	var i := GateNetwork.gate_site_index(def)
	if i < 0 or not PlayerState.knows_site(SiteGenerator.site_key(def.id, i)):
		return {}
	var ring := GateNetwork.ring_of(def)
	if Vector3(pos.x, 0.0, pos.z).distance_to(ring.pos) > GateNetwork.use_radius(k):
		return {}
	if k.galaxy_pass == "ancient_gate":   # blind jump: no destination (system-sites_ancient_gate.md §6)
		return {"ancient": true}
	var gs := StarField.get_galaxy_seed()
	return {"dest": GateNetwork.partner_of(def.system_id, gs), "toll": GateNetwork.toll_of(def.system_id, gs)}


## Prompt text at an ancient gate: wake it, or the number of known gates once woken.
static func ancient_prompt_text(key: String, gates: int, woken: bool) -> String:
	return UITokens.GATE_TEXT_ANCIENT % [key, gates] if woken else UITokens.GATE_TEXT_WAKE % key


## Prompt text: the destination and the toll (paid by flying through).
static func gate_prompt_text(key: String, dest: StringName, toll: int) -> String:
	var t := UITokens.GATE_TEXT_NO_TOLL if toll <= 0 else UITokens.GATE_TEXT_TOLL_PAY % toll
	return UITokens.GATE_TEXT_PROMPT % [key, String(dest).to_upper(), t]


func _process(_delta: float) -> void:
	_update_prompt()
	_update_gate_prompt()
	if _state == &"approaching" or (_state == &"requested" and _info.get("carrier", false)):
		_refresh()
	if _state in [&"requested", &"approaching", &"undocking"]:
		queue_redraw()


# ─── Dock key ────────────────────────────────────────────────────────────────

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"dock") and not event.is_echo():
		on_dock_key()
		get_viewport().set_input_as_handled()


## What the dock key does in the current state (§12.1).
func on_dock_key() -> void:
	if PlayerState.game_mode != "pilot":
		return
	match _state:
		&"requested", &"approaching":
			GameEventBus.request_tactical_stop.emit([_own_id])
		&"docked":
			GameEventBus.request_undock.emit([])
		&"undocking":
			pass
		_:
			var ship := PlayerState.get_active_ship()
			var key := nearest_station_key(ship.global_position, EntityRegistry.of(ship).query(&"station")) \
					if ship != null else ""
			if ship != null:
				key = _nearer_host(ship, key, nearest_carrier_key(ship, ContentRegistry.get_carrier_config().request_range_m))
			var g := near_gate((ship.get_parent() as LocationInstance).definition, ship.position) \
				if key == "" and ship != null and ship.get_parent() is LocationInstance else {}
			if not g.is_empty() and g.get("ancient", false):
				if PlayerState.woken_gates.has((ship.get_parent() as LocationInstance).definition.system_id):
					GameEventBus.gate_menu_requested.emit()
				else:
					GameEventBus.request_gate_wake.emit()
			elif not g.is_empty():
				GameEventBus.request_gate_jump.emit("")   # auto fly-through (system-sites_gate.md §3)
			elif key == "":
				_toast(&"dock_no_station", &"warning", UITokens.DOCK_TEXT_NO_STATION)
			else:
				GameEventBus.request_dock.emit(key)


## Key of the nearest station (distance to the edge of its nav circle) within `range_m`
## (< 0 = the request range), or "" when none. `stations` hold nodes with nav_center(), nav_radius and station_key.
static func nearest_station_key(pos: Vector3, stations: Array, range_m: float = -1.0) -> String:
	if range_m < 0.0:
		range_m = ContentRegistry.get_station_config().dock_request_range_m
	var best := ""
	var best_d := INF
	for st in stations:
		var c: Vector3 = st.nav_center()
		var d := Vector2(pos.x - c.x, pos.z - c.z).length() - float(st.nav_radius)
		if d <= range_m and d < best_d:
			best_d = d
			best = String(st.station_key)
	return best


## The nearer of a station key and a carrier key ("" = none): station edge distance against carrier distance.
func _nearer_host(ship: Ship, station_key: String, carrier_key: String) -> String:
	if carrier_key == "" or station_key == "":
		return station_key if carrier_key == "" else carrier_key
	var st := _station(station_key)
	var c := _carrier(carrier_key)
	if st == null or c == null:
		return station_key if c == null else carrier_key
	var p := ship.global_position
	var sc: Vector3 = st.nav_center()
	var ds := Vector2(p.x - sc.x, p.z - sc.z).length() - float(st.nav_radius)
	var dc := Vector2(p.x - c.global_position.x, p.z - c.global_position.z).length()
	return carrier_key if dc < ds else station_key


## Dock key of the nearest other ship with bays within `range_m` of `ship`, or "". The server
## checks size, room and faction (system-carrier_docking.md §3).
static func nearest_carrier_key(ship: Ship, range_m: float) -> String:
	var best := ""
	var best_d := INF
	for s: Node in EntityRegistry.of(ship).query(&"ship"):
		if s == ship or CarrierDock.bays_of(s).is_empty() or not (s as Node3D).is_inside_tree():
			continue
		var p: Vector3 = (s as Node3D).global_position
		var d := Vector2(p.x - ship.global_position.x, p.z - ship.global_position.z).length()
		if d <= range_m and d < best_d:
			best_d = d
			best = CarrierDock.key_of(EntityRegistry.id_of(s))
	return best


# ─── Text ────────────────────────────────────────────────────────────────────

func _local_ship() -> Ship:
	return PlayerState.get_active_ship() as Ship


func _refresh() -> void:
	var out: Array[String] = []
	if _info.get("carrier", false) and _state in [&"requested", &"approaching"]:
		_lines = _carrier_lines()
		_show(_lines)
		return
	match _state:
		&"requested":
			out.append(UITokens.DOCK_TEXT_HEAD % [String(_info.get("station_name", "")).to_upper(),
					int(_info.get("berth", 0)) + 1, String(_info.get("class_max", "")).to_upper()])
			var ahead := int(_info.get("ahead", 0))
			out.append(UITokens.DOCK_TEXT_RUNWAY if ahead == 0 else UITokens.DOCK_TEXT_WAITING % ahead)
			out.append(UITokens.DOCK_TEXT_AUTOPILOT)
		&"approaching":
			out.append(UITokens.DOCK_TEXT_APPROACH)
			var ship := _local_ship()
			var bands: Array = _info.get("bands", [])
			var hold: Vector3 = _info.get("hold", Vector3.ZERO)
			var dist := 0.0
			var speed := 0.0
			if ship != null:
				dist = Vector2(ship.global_position.x - hold.x, ship.global_position.z - hold.z).length()
				speed = ship.get_display_velocity().length()
			var limit := BerthDefinition.limit_at(bands, dist)
			_over = speed > limit
			out.append(UITokens.DOCK_TEXT_DIST % dist)
			out.append(UITokens.DOCK_TEXT_SPEED % speed)
			out.append(UITokens.DOCK_TEXT_LIMIT % limit if limit != INF else UITokens.DOCK_TEXT_NO_LIMIT)
			out.append(UITokens.DOCK_TEXT_AUTOPILOT)
		&"docked":
			out.append(UITokens.DOCK_TEXT_DOCKED % String(_info.get("station_name", "")).to_upper())
			var fleet := int(_info.get("fleet_docked", 0))
			if fleet > 0:
				out.append(UITokens.DOCK_TEXT_FLEET % fleet)
			out.append(UITokens.DOCK_TEXT_UNDOCK_WAIT if _info.get("waiting", false) else UITokens.DOCK_TEXT_UNDOCK)
		&"undocking":
			out.append(UITokens.DOCK_TEXT_UNDOCKING)
	_lines = out
	_show(out)


## Text of a carrier approach (§3 rule 9): carrier, bay, then holding or distance and relative speed.
func _carrier_lines() -> Array[String]:
	var out: Array[String] = []
	out.append(UITokens.DOCK_TEXT_BAY_HEAD % [String(_info.get("station_name", "")).to_upper(),
			int(_info.get("berth", 0)) + 1, String(_info.get("class_max", "")).to_upper()])
	var ship := _local_ship()
	var carrier := _carrier(String(_info.get("station_key", "")))
	if _state == &"requested":
		out.append(UITokens.DOCK_TEXT_BAY_HOLD % int(_info.get("ahead", 1)))
	else:
		out.append(UITokens.DOCK_TEXT_BAY_CHASE)
		if ship != null and carrier != null and carrier.is_inside_tree() and int(_info.get("berth", 0)) < CarrierDock.bays_of(carrier).size():
			var f := CarrierDock.bay_frame(carrier, int(_info.get("berth", 0)))
			var p := Vector3(ship.global_position.x, 0.0, ship.global_position.z)
			out.append(UITokens.DOCK_TEXT_DIST % p.distance_to(f["point"]))
			var rel := ship.get_display_velocity() - (f["vel"] as Vector3)
			out.append(UITokens.DOCK_TEXT_REL_SPEED % Vector3(rel.x, 0.0, rel.z).length())
	out.append(UITokens.DOCK_TEXT_AUTOPILOT)
	return out


func _show(out: Array[String]) -> void:
	_panel.visible = not out.is_empty()
	for i in MAX_LINES:
		_labels[i].text = out[i] if i < out.size() else ""
		_labels[i].visible = i < out.size()
	# Over the band limit: the SPEED line (row 2) turns warning colour; every other row is normal.
	for i in MAX_LINES:
		_labels[i].add_theme_color_override("font_color",
				UITokens.STATUS_WARNING if (_state == &"approaching" and i == 2 and _over) else UITokens.TEXT_SECONDARY)
	_panel.size = Vector2(UITokens.DOCK_PANEL_WIDTH, 0)   # shrink to the content


# ─── Lane drawing ────────────────────────────────────────────────────────────

func _screen(cam: Camera3D, p: Vector3) -> Vector2:
	return cam.unproject_position(p)


func _draw() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or PlayerState.game_mode != "pilot":
		return
	if _info.get("carrier", false):
		_draw_bay(cam)
		return
	if _state in [&"requested", &"approaching"]:
		_edge_arrow(cam, _info.get("hold", Vector3.ZERO))
	match _state:
		&"requested":
			var mouth: Vector3 = _info.get("mouth", Vector3.ZERO)
			var hold: Vector3 = _info.get("hold", Vector3.ZERO)
			_lane(cam, mouth, hold)
			var wp: Vector3 = _info.get("wait_point", mouth)
			if not cam.is_position_behind(wp):
				draw_arc(_screen(cam, wp), UITokens.DOCK_MARKER_RADIUS, 0.0, TAU, 24, UITokens.ACCENT, UITokens.DOCK_LANE_WIDTH)
		&"approaching":
			var hold: Vector3 = _info.get("hold", Vector3.ZERO)
			_lane(cam, _info.get("mouth", hold), hold)
			if not cam.is_position_behind(hold):
				var tol := ContentRegistry.get_station_config().dock_tolerance_m
				var c := _screen(cam, hold)
				var r := c.distance_to(_screen(cam, hold + Vector3(tol, 0, 0)))
				draw_arc(c, maxf(r, UITokens.DOCK_MARKER_RADIUS), 0.0, TAU, 32, UITokens.ACCENT, UITokens.DOCK_LANE_WIDTH)
		&"undocking":
			var exit: Vector3 = _info.get("exit", Vector3.ZERO)
			var out := _lane_out(exit)
			if out != Vector3.ZERO:
				_lane(cam, exit, exit + out * ContentRegistry.get_station_config().undock_clear_m)


## Carrier bay (§3 rule 9): the lane from its start to the bay point and a ring of the capture
## distance, computed each frame from the carrier replica (the bay moves with the carrier).
func _draw_bay(cam: Camera3D) -> void:
	if _state not in [&"requested", &"approaching"]:
		return
	var carrier := _carrier(String(_info.get("station_key", "")))
	var bay := int(_info.get("berth", 0))
	if carrier == null or not carrier.is_inside_tree() or bay >= CarrierDock.bays_of(carrier).size():
		return
	var cfg := ContentRegistry.get_carrier_config()
	var f := CarrierDock.bay_frame(carrier, bay)
	var point: Vector3 = f["point"]
	_edge_arrow(cam, point)
	_lane(cam, point + (f["out"] as Vector3) * cfg.lane_length_m, point)
	if not cam.is_position_behind(point):
		var c := _screen(cam, point)
		var r := c.distance_to(_screen(cam, point + Vector3(cfg.capture_distance_m, 0, 0)))
		draw_arc(c, maxf(r, UITokens.DOCK_MARKER_RADIUS), 0.0, TAU, 32, UITokens.ACCENT, UITokens.DOCK_LANE_WIDTH)


func _lane(cam: Camera3D, a: Vector3, b: Vector3) -> void:
	if cam.is_position_behind(a) or cam.is_position_behind(b):
		return
	draw_line(_screen(cam, a), _screen(cam, b), UITokens.ACCENT_DIM, UITokens.DOCK_LANE_WIDTH)


## Arrow at the screen edge toward `p` when `p` is off screen.
func _edge_arrow(cam: Camera3D, p: Vector3) -> void:
	var screen := get_viewport_rect().size
	var target := _screen(cam, p)
	if Rect2(Vector2.ZERO, screen).has_point(target):
		return
	var centre := screen * 0.5
	var dir := (target - centre).normalized()
	var half := centre - Vector2.ONE * UITokens.DOCK_ARROW_INSET
	var at := centre + dir * minf(half.x / maxf(absf(dir.x), 0.0001), half.y / maxf(absf(dir.y), 0.0001))
	var side := dir.orthogonal() * UITokens.DOCK_ARROW_SIZE * 0.6
	draw_colored_polygon(PackedVector2Array([at + dir * UITokens.DOCK_ARROW_SIZE, at + side, at - side]), UITokens.ACCENT)


## Unit vector out of the berth whose exit is `exit` (from the station's berth data), or ZERO.
func _lane_out(exit: Vector3) -> Vector3:
	var ship := _local_ship()
	if ship == null:
		return Vector3.ZERO
	for st in EntityRegistry.of(ship).query(&"station"):
		if String(st.station_key) != String(_info.get("station_key", "")):
			continue
		for b: Dictionary in st.landing_berths():
			if (b["exit"] as Vector3).distance_to(exit) < 1.0:
				return b["out"]
	return Vector3.ZERO
