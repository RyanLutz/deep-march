class_name GalaxyMapUI
extends CanvasLayer

## Galaxy map interface (system-galaxy_map.md §11.1; Figma "Galaxy Map" page, GalaxyMapScreen v2).
## Child of GalaxyContainer, shown only in MAP_FREE. Draws the current / selected / hovered star
## markers and the jump range circle in screen space, and the right panel: NEARBY, RECENT
## (this session only) and SELECTED with the JUMP button. Reads the selection, hover and star
## positions from the parent GalaxyContainer each frame.

var _map: GalaxyContainer
var _overlay: Control
var _nearby: VBoxContainer
var _recent_list: VBoxContainer
var _sel_box: VBoxContainer
var _sel_name: Label
var _sel_facts: Dictionary = {}   # fact key → value Label
var _jump: Button
var _rows: Array[Button] = []     # every list row; meta "id" = system id
var _recent: Array[SFStarRecord] = []
var _last_system: SFStarRecord = null
var _shown_sel: int = -2          # star id the SELECTED block shows (-1 = none)
var _warp_cfg: WarpConfig
var _std_box: VBoxContainer       # NEARBY and RECENT
var _gates_box: VBoxContainer     # known gates (gate mode, system-sites_ancient_gate.md §6.3)
var _gate_mode := false
var _gate_codes: Dictionary = {}  # system id → ancient gate code, known gates only


func _ready() -> void:
	_map = get_parent() as GalaxyContainer
	layer = UITokens.MAP_CANVAS_LAYER
	visible = false
	var world_cfg: WorldConfig = ResourceLoader.load("res://data/world_config.tres")
	_warp_cfg = world_cfg.warp if world_cfg else WarpConfig.new()
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_markers)
	add_child(_overlay)
	_build_panel()
	_last_system = StarField.current_system
	GameEventBus.shown_location_changed.connect(func(_id: StringName) -> void:
		var cur: SFStarRecord = StarField.current_system
		if cur == null or cur == _last_system:
			return
		if _last_system != null:
			_recent.erase(_last_system)
			_recent.push_front(_last_system)
		_last_system = cur
		_recent.erase(cur)
		_recent = _recent.slice(0, UITokens.GALAXY_RECENT_ROWS))


## Map opened: rebuild the lists for the current system.
func open() -> void:
	visible = true
	_shown_sel = -2
	for b in _rows:
		b.queue_free()
	_rows.clear()
	_gate_mode = PlayerState.gate_menu
	_std_box.visible = not _gate_mode
	_gates_box.visible = _gate_mode
	if _gate_mode:
		_build_gate_rows()
		return
	for star in _map.nearest_stars(UITokens.GALAXY_NEARBY_ROWS):
		_add_row(_nearby, star)
	for star in _recent:
		_add_row(_recent_list, star)


## Gate mode: the known ancient gates (code only; the system name once its gate location was visited).
func _build_gate_rows() -> void:
	for c in _gates_box.get_children().slice(1):
		c.queue_free()
	_gate_codes.clear()
	var gs := StarField.get_galaxy_seed()
	var cur: SFStarRecord = StarField.current_system
	var codes: Array = PlayerState.known_gate_codes.keys()
	codes.sort()
	for code: String in codes:
		var sys := GateNetwork.system_of_code(code, gs)
		var star := StarField.record_for(sys) if sys != &"" else null
		if star == null or (cur != null and star.id == cur.id):
			continue
		_gate_codes[sys] = code
		_add_gate_row(star, code)
	if _gate_codes.is_empty():
		var none := _data_label(UITokens.GATE_TEXT_NO_GATES, UITokens.TEXT_MUTED, UITokens.SIZE_DATA)
		_gates_box.add_child(none)


func _gate_visited(sys: StringName) -> bool:
	var loc := GateNetwork.gate_location(sys)
	return loc != &"" and PlayerState.visited_locations.has(String(loc))


func _gate_title(sys: StringName) -> String:
	var code: String = _gate_codes.get(sys, "")
	return UITokens.GATE_TEXT_NAMED % [code, _name(StarField.record_for(sys))] if _gate_visited(sys) else code


func _add_gate_row(star: SFStarRecord, code: String) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("id", star.id)
	UITokens.style_button(b)
	b.custom_minimum_size.y = UITokens.SIZE_DATA + UITokens.SPACE_SM * 2
	var title := _data_label(_gate_title(star.system_id), UITokens.TEXT_SECONDARY, UITokens.SIZE_DATA)
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.offset_left = UITokens.SPACE_MD
	b.add_child(title)
	b.pressed.connect(func() -> void: GameEventBus.galaxy_select_requested.emit(star.system_id))
	_gates_box.add_child(b)
	_rows.append(b)


func _process(_delta: float) -> void:
	if not visible:
		return
	_overlay.queue_redraw()
	var sel := _map.get_active_selection()
	var sel_id := sel.id if sel else -1
	if sel_id != _shown_sel:
		_shown_sel = sel_id
		_show_selection(sel)


# ─── Screen markers ───────────────────────────────────────────────────────────

func _draw_markers() -> void:
	var cam := _overlay.get_viewport().get_camera_3d()
	var cur: SFStarRecord = StarField.current_system
	if cam == null or cur == null:
		return
	var font := UITokens.get_font_data()
	_draw_range(cam, cur, font)
	_draw_gate_links(cam)
	if _gate_mode:
		_draw_known_gates(cam, font)
	var sel := _map.get_active_selection()
	var hov := _map.hovered_star
	var p: Variant = _screen(cam, cur)
	if p != null:
		_overlay.draw_arc(p, UITokens.GALAXY_RING_R, 0.0, TAU, 32, UITokens.ACCENT, UITokens.MAP_LINE_WIDTH)
		_overlay.draw_arc(p, UITokens.GALAXY_RING_OUTER_R, 0.0, TAU, 32, UITokens.ACCENT_DIM, UITokens.MAP_LINE_WIDTH)
		_label(font, p, _name(cur), "HERE", UITokens.TEXT_MUTED)
	if sel != null and sel.id != cur.id:
		p = _screen(cam, sel)
		if p != null:
			_draw_brackets(p)
			_label(font, p, _gate_title(sel.system_id) if _gate_mode and _gate_codes.has(sel.system_id) else _name(sel), _fmt(_dist(sel)),
				UITokens.TEXT_SECONDARY if cur.can_reach(sel) else UITokens.STATUS_WARNING)
	if hov != null and hov.id != cur.id and (sel == null or hov.id != sel.id):
		p = _screen(cam, hov)
		if p != null:
			_overlay.draw_arc(p, UITokens.GALAXY_RING_R, 0.0, TAU, 32, UITokens.TEXT_PRIMARY, UITokens.MAP_LINE_WIDTH)
			_label(font, p, _name(hov), "", UITokens.TEXT_MUTED)


## Screen position of a star, or null when it is behind the camera.
func _screen(cam: Camera3D, star: SFStarRecord) -> Variant:
	var w := _map.get_star_world_position(star)
	return null if cam.is_position_behind(w) else cam.unproject_position(w)


## Name (Data) right of the star; optional second line (Data Small) under it.
func _label(font: Font, p: Vector2, title: String, sub: String, sub_col: Color) -> void:
	var at := p + Vector2(UITokens.GALAXY_LABEL_GAP, UITokens.SIZE_DATA * 0.35)
	_overlay.draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, UITokens.SIZE_DATA, UITokens.TEXT_PRIMARY)
	if sub != "":
		_overlay.draw_string(font, at + Vector2(0.0, UITokens.SIZE_DATA_SMALL + UITokens.SPACE_2XS), sub,
			HORIZONTAL_ALIGNMENT_LEFT, -1, UITokens.SIZE_DATA_SMALL, sub_col)


func _draw_brackets(p: Vector2) -> void:
	var r := UITokens.GALAXY_BRACKET_R
	var a := UITokens.GALAXY_BRACKET_ARM
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var corner: Vector2 = p + c * r
		_overlay.draw_line(corner, corner - Vector2(c.x * a, 0.0), UITokens.ACCENT, UITokens.MAP_LINE_WIDTH)
		_overlay.draw_line(corner, corner - Vector2(0.0, c.y * a), UITokens.ACCENT, UITokens.MAP_LINE_WIDTH)


## Found common gates (system-sites_gate.md §3): a line from each gate system to its partner.
## None before a gate is found; ancient gates have no line.
func _draw_gate_links(cam: Camera3D) -> void:
	for pair: Array in GateNetwork.known_links(PlayerState.found_gates, StarField.get_galaxy_seed()):
		var a: Variant = _screen(cam, StarField.record_for(pair[0]))
		var b: Variant = _screen(cam, StarField.record_for(pair[1]))
		if a != null and b != null:
			_overlay.draw_line(a, b, UITokens.ACCENT_DIM, UITokens.MAP_LINE_WIDTH)


## Gate mode: every known ancient gate system gets a ring and its code (and name when visited).
func _draw_known_gates(cam: Camera3D, font: Font) -> void:
	var sel := _map.get_active_selection()
	for sys: StringName in _gate_codes:
		if sel != null and sel.system_id == sys:
			continue   # the selection draws its own brackets and label
		var p: Variant = _screen(cam, StarField.record_for(sys))
		if p != null:
			_overlay.draw_arc(p, UITokens.GALAXY_RING_R, 0.0, TAU, 32, UITokens.ACCENT, UITokens.MAP_LINE_WIDTH)
			_label(font, p, _gate_title(sys), "", UITokens.TEXT_MUTED)


## True when `sel` is the partner of a found common gate in `cur`: reachable through the gate.
static func via_gate(cur: SFStarRecord, sel: SFStarRecord) -> bool:
	return cur != null and sel != null and PlayerState.found_gates.has(cur.system_id) \
		and GateNetwork.partner_of(cur.system_id, StarField.get_galaxy_seed()) == sel.system_id


## Dashed circle in the galaxy plane around the current system, radius = its jump range.
## Only a guide: reach is a 3D distance (the billboard shader dims stars out of range).
func _draw_range(cam: Camera3D, cur: SFStarRecord, font: Font) -> void:
	var b := _map.global_transform.basis
	var c := _map.get_star_world_position(cur)
	var r := StarField.jump_range_for(cur) / _map.galaxy_scale
	var n := UITokens.GALAXY_RANGE_SEGMENTS
	var prev: Variant = null
	var bottom := Vector2(0.0, -INF)
	for i in n + 1:
		var ang := TAU * i / n
		var w := c + (b.x.normalized() * cos(ang) + b.z.normalized() * sin(ang)) * r
		var p: Variant = null if cam.is_position_behind(w) else cam.unproject_position(w)
		if p != null and prev != null and i % 2 == 1:
			_overlay.draw_line(prev, p, UITokens.ACCENT_DIM, UITokens.MAP_LINE_WIDTH)
		if p != null and p.y > bottom.y:
			bottom = p
		prev = p
	if bottom.y > -INF:
		var text := "JUMP RANGE %s" % _fmt(StarField.jump_range_for(cur))
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UITokens.SIZE_DATA_SMALL).x
		_overlay.draw_string(font, bottom + Vector2(-width * 0.5, UITokens.SIZE_DATA_SMALL + UITokens.SPACE_XS),
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, UITokens.SIZE_DATA_SMALL, UITokens.TEXT_MUTED)


# ─── Panel ────────────────────────────────────────────────────────────────────

func _build_panel() -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -UITokens.GALAXY_PANEL_W
	var sb := UITokens.panel_style()
	sb.set_content_margin_all(UITokens.SPACE_LG)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", UITokens.SPACE_MD)
	panel.add_child(vb)

	_std_box = VBoxContainer.new()
	_std_box.add_theme_constant_override("separation", UITokens.SPACE_MD)
	vb.add_child(_std_box)
	_std_box.add_child(_heading("NEARBY"))
	_nearby = VBoxContainer.new()
	_std_box.add_child(_nearby)
	_std_box.add_child(_heading("RECENT"))
	_recent_list = VBoxContainer.new()
	_std_box.add_child(_recent_list)
	_gates_box = VBoxContainer.new()
	_gates_box.visible = false
	vb.add_child(_gates_box)
	_gates_box.add_child(_heading("KNOWN GATES"))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)

	_sel_box = VBoxContainer.new()
	_sel_box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	vb.add_child(_sel_box)
	_sel_box.add_child(_heading("SELECTED"))
	_sel_name = Label.new()
	UITokens.apply_font_label_weight(_sel_name, UITokens.SIZE_TITLE, UITokens.WEIGHT_BOLD)
	_sel_name.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	_sel_box.add_child(_sel_name)
	for key in ["STAR", "DISTANCE", "CHARGE"]:
		var hb := HBoxContainer.new()
		hb.add_child(_data_label(key, UITokens.TEXT_MUTED, UITokens.SIZE_DATA_SMALL))
		var v := _data_label("", UITokens.TEXT_SECONDARY, UITokens.SIZE_DATA_SMALL)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hb.add_child(v)
		_sel_facts[key] = v
		_sel_box.add_child(hb)
	_jump = Button.new()
	_jump.focus_mode = Control.FOCUS_NONE
	UITokens.style_button(_jump, true)
	_jump.pressed.connect(func() -> void:
		var sel := _map.get_active_selection()
		if _gate_mode:
			if sel != null and _gate_codes.has(sel.system_id):
				GameEventBus.request_gate_jump.emit(_gate_codes[sel.system_id])
				PlayerState.request_mode("pilot")
		elif sel != null and via_gate(StarField.current_system, sel):   # the gate is the way (system-sites_gate.md §3)
			GameEventBus.toast_requested.emit(&"gate_go", &"info", UITokens.GATE_TEXT_GO % _name(sel), false)
			PlayerState.request_mode("pilot")
		elif sel != null:
			GameEventBus.warp_destination_selected.emit(sel.system_id)
			PlayerState.request_mode("pilot"))
	_sel_box.add_child(_jump)

	var hint := _data_label(UITokens.GALAXY_HINT_TEXT, UITokens.TEXT_MUTED, UITokens.SIZE_DATA_SMALL)
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = UITokens.SPACE_LG
	hint.offset_top = -UITokens.SPACE_LG - UITokens.SIZE_DATA_SMALL - UITokens.SPACE_XS
	add_child(hint)


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	UITokens.apply_font_label(l, UITokens.SIZE_LABEL)
	l.add_theme_color_override("font_color", UITokens.TEXT_MUTED)
	return l


func _data_label(text: String, col: Color, size: int) -> Label:
	var l := Label.new()
	l.text = text
	UITokens.apply_font_data(l, size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL
	return l


## List row: name left, distance right (amber out of range). Click selects and centres.
func _add_row(list: VBoxContainer, star: SFStarRecord) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("id", star.id)
	UITokens.style_button(b)
	b.custom_minimum_size.y = UITokens.SIZE_DATA + UITokens.SPACE_SM * 2
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = UITokens.SPACE_MD
	hb.offset_right = -UITokens.SPACE_MD
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	var title := _data_label(_name(star), UITokens.TEXT_SECONDARY, UITokens.SIZE_DATA)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(title)
	var cur: SFStarRecord = StarField.current_system
	hb.add_child(_data_label(_fmt(_dist(star)),
		UITokens.TEXT_MUTED if cur != null and cur.can_reach(star) else UITokens.STATUS_WARNING, UITokens.SIZE_DATA))
	b.pressed.connect(func() -> void: GameEventBus.galaxy_select_requested.emit(star.system_id))
	list.add_child(b)
	_rows.append(b)


func _show_selection(sel: SFStarRecord) -> void:
	for b in _rows:
		UITokens.style_button(b, sel != null and b.get_meta("id") == sel.id)
	_sel_box.visible = sel != null
	if sel == null:
		return
	var cur: SFStarRecord = StarField.current_system
	_sel_name.text = _name(sel)
	_sel_facts["STAR"].text = String(sel.star_type).replace("_", " ").to_upper()
	_sel_facts["DISTANCE"].text = _fmt(_dist(sel))
	if _gate_mode:   # a known gate: the jump is the fly-through; no range, no charge shown
		var known := _gate_codes.has(sel.system_id)
		_sel_name.text = _gate_title(sel.system_id) if known else _name(sel)
		_sel_facts["CHARGE"].text = "%.1f S" % GateNetwork.config().ancient_gate_charge_sec if known else "—"
		_jump.disabled = not known
		_jump.text = UITokens.GATE_TEXT_FLY
		UITokens.style_button(_jump, known)
		return
	var here := cur != null and sel.id == cur.id
	var reach := cur != null and not here and cur.can_reach(sel)
	var gate := not here and via_gate(cur, sel)
	_sel_facts["CHARGE"].text = "%.1f S" % GateNetwork.config().jump_gate_charge_sec if gate \
		else ("%.1f S" % cur.jump_charge_time(sel, _warp_cfg.jump_charge_min_sec, _warp_cfg.jump_charge_max_sec) if reach else "—")
	_jump.disabled = not (reach or gate)
	_jump.text = UITokens.GATE_TEXT_VIA if gate else ("JUMP" if reach else ("YOU ARE HERE" if here else "OUT OF RANGE"))
	UITokens.style_button(_jump, reach or gate)


func _name(star: SFStarRecord) -> String:
	return String(star.system_id).to_upper()


func _dist(star: SFStarRecord) -> float:
	var cur: SFStarRecord = StarField.current_system
	return cur.galaxy_position.distance_to(star.galaxy_position) if cur else 0.0


## Whole number with a space between thousands: 12400 → "12 400".
static func _fmt(v: float) -> String:
	var s := str(roundi(v))
	var out := ""
	while s.length() > 3:
		out = " " + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out
