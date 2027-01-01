class_name ArenaUI
extends Control

## Match HUD, respawn screen and score screen (system-arena.md §10, §14; Figma Loadout frames 9, 11, 12, 15).
## Client only: it reads the mirrored match signals and sends requests.

var _info: Dictionary = {}
var _rows: Array = []
var _time_left := 0.0
var _alive := false
var _death_left := 0.0      # seconds until the loadout screen after a death
var _death_title := ""
var _death_wait := 0.0      # respawn time that is left when the screen opens

var _hud: PanelContainer
var _hud_text: Label
var _hangar: ArenaHangar
var _score: PanelContainer
var _score_box: VBoxContainer
var _rematch: Button
var _setup: ArenaSetup


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hud()
	_hangar = ArenaHangar.new()
	_hangar.visible = false
	add_child(_hangar)
	_score = PanelContainer.new()
	_score.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb := UITokens.panel_style()
	sb.bg_color = UITokens.SURFACE_OPAQUE
	sb.set_content_margin_all(UITokens.SPACE_LG)
	_score.add_theme_stylebox_override("panel", sb)
	_score.visible = false
	add_child(_score)
	_score_box = VBoxContainer.new()
	_score_box.add_theme_constant_override("separation", UITokens.SPACE_LG)
	_score.add_child(_score_box)
	_setup = ArenaSetup.new()
	_setup.visible = false
	add_child(_setup)

	GameEventBus.match_state_changed.connect(_on_state)
	GameEventBus.match_score_changed.connect(_on_score)
	GameEventBus.match_loadouts_changed.connect(func(info: Dictionary) -> void:
		if info["peer"] == Session.local_peer:
			_hangar.set_info(info)
			if not _alive and _death_left <= 0.0 and not _hangar.visible and _info.get("state", "") in ["prematch", "active"]:
				_open_hangar())
	GameEventBus.match_respawn_started.connect(_on_respawn_started)
	GameEventBus.player_ship_changed.connect(func(ship: Node) -> void:
		if ship != null:
			_alive = true
			_death_left = 0.0
			_hangar.visible = false)


func _process(delta: float) -> void:
	if _info.is_empty():
		return
	if _info["state"] in ["prematch", "active"]:
		_time_left = maxf(_time_left - delta, 0.0)
	if _info["state"] == "active":
		_update_hud()
	if _death_left > 0.0:
		_death_left -= delta
		if _death_left <= 0.0:
			_hangar.open(_death_title, _death_wait)


## Held K shows the score table during a match.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.keycode != KEY_K or key.echo or _info.get("state", "") != "active":
		return
	_score.visible = key.pressed
	if key.pressed:
		_build_score()


func _open_hangar() -> void:
	if _info["state"] == "prematch":
		_hangar.open("", _time_left, UITokens.ARENA_TEXT_STARTS_IN)
	else:
		_hangar.open("", 0.0)


func _on_state(info: Dictionary) -> void:
	var was: String = _info.get("state", "")
	_info = info
	_time_left = info["time_left"]
	if info["state"] != "active":
		_death_left = 0.0
	var over: bool = info["state"] == "score"
	var setup: bool = info["state"] == "setup"
	_setup.visible = setup
	if setup:
		_hud.visible = false
		_score.visible = false
		_hangar.visible = false
		_alive = false
		_rows = []
		_setup.open(info)
		return
	if was == "prematch" and info["state"] == "active" and _hangar.visible:   # spawn with the ship on the screen
		GameEventBus.request_match_spawn.emit(_hangar.choice())
	_hud.visible = info["state"] == "active"
	_score.visible = over
	if over:
		_hangar.visible = false
		_alive = false
		_build_score()


func _on_score(rows: Array) -> void:
	_rows = rows
	if _score.visible:
		_build_score()
	else:
		_update_hud()


func _on_respawn_started(peer_id: int, delay_sec: float, killer: String) -> void:
	if peer_id != Session.local_peer:
		return
	PlayerState.request_mode("pilot")
	_alive = false
	_death_title = UITokens.ARENA_TEXT_DESTROYED if killer == "" else UITokens.ARENA_TEXT_DESTROYED_BY % killer.to_upper()
	_death_left = UITokens.ARENA_DEATH_DELAY_SEC
	_death_wait = maxf(delay_sec - _death_left, 0.0)


# ─── Build ───────────────────────────────────────────────────────────────────

func _build_hud() -> void:
	_hud = PanelContainer.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hud.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hud.offset_top = UITokens.ARENA_HUD_TOP
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UITokens.panel_style()
	sb.set_content_margin_all(UITokens.SPACE_MD)
	_hud.add_theme_stylebox_override("panel", sb)
	_hud.visible = false
	add_child(_hud)
	_hud_text = _label(_hud, "", UITokens.SIZE_TITLE, UITokens.TEXT_PRIMARY)


func _update_hud() -> void:
	if _info.is_empty() or _rows.is_empty():
		return
	_hud.visible = _info["state"] == "active"
	if int(_info["teams"]) > 0:
		var names: Array = _info["team_names"]
		_hud_text.text = UITokens.ARENA_TEXT_HUD_TEAMS % [String(names[0]).to_upper(), _team_score(0),
				_clock(_time_left), _team_score(1), String(names[1]).to_upper()]
	else:
		var mine := 0
		var best := 0
		for r: Dictionary in _rows:
			best = maxi(best, int(r["score"]))
			if r["peer"] == Session.local_peer:
				mine = r["score"]
		_hud_text.text = UITokens.ARENA_TEXT_HUD_FREE % [mine, _clock(_time_left), best]


## Frames 9 (two teams) and 15 (no teams).
func _build_score() -> void:
	for c in _score_box.get_children():
		c.queue_free()
	var teams := int(_info["teams"])
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UITokens.SPACE_LG)
	_score_box.add_child(head)
	var title := _label(head, UITokens.ARENA_TEXT_OVER % String(_info["mode"]).to_upper(), UITokens.SIZE_TITLE, UITokens.TEXT_PRIMARY)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(head, UITokens.ARENA_TEXT_PLACE % [String(_info["arena"]).to_upper(), _clock(_info["duration"])],
			UITokens.SIZE_DATA, UITokens.TEXT_MUTED)
	var admin: bool = int(_info["admin"]) == Session.local_peer
	if _info["state"] == "score":
		_rematch = _button(head, UITokens.ARENA_TEXT_REMATCH, func() -> void: GameEventBus.request_match_rematch.emit())
		_rematch.disabled = not admin
		_button(head, UITokens.ARENA_TEXT_TO_SETUP, func() -> void: GameEventBus.request_match_setup.emit()).disabled = not admin
		_button(head, UITokens.ARENA_TEXT_MAIN_MENU, Session.to_menu)

	var winner := String(_info["winner"]).to_upper()
	if _info["state"] == "score":
		_label(_score_box, UITokens.ARENA_TEXT_DRAW if winner == "" else
			(UITokens.ARENA_TEXT_TEAM_WINS if teams > 0 else UITokens.ARENA_TEXT_WINS) % winner,
			UITokens.SIZE_DISPLAY, UITokens.TEXT_PRIMARY).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not admin and _info["state"] == "score":
		_label(_score_box, UITokens.ARENA_TEXT_NOT_ADMIN, UITokens.SIZE_DATA_SMALL,
				UITokens.TEXT_MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UITokens.style_scroll(scroll)
	_score_box.add_child(scroll)
	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", UITokens.SPACE_LG)
	scroll.add_child(columns)
	for t in maxi(teams, 1):
		var rows := _rows.filter(func(r: Dictionary) -> bool: return teams == 0 or r["team"] == t)
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a["score"] > b["score"] or (a["score"] == b["score"] and a["deaths"] < b["deaths"]))
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := UITokens.panel_style()
		sb.set_content_margin_all(UITokens.SPACE_MD)
		panel.add_theme_stylebox_override("panel", sb)
		columns.add_child(panel)
		var box := VBoxContainer.new()
		panel.add_child(box)
		_label(box, UITokens.ARENA_TEXT_PILOTS if teams == 0 else UITokens.ARENA_TEXT_TEAM_HEAD %
				[String(_info["team_names"][t]).to_upper(), _team_score(t)], UITokens.SIZE_LABEL, UITokens.TEXT_MUTED)
		_row(box, UITokens.ARENA_SCORE_COLS, UITokens.TEXT_MUTED)
		for r: Dictionary in rows:
			_row(box, [r["name"], str(r["kills"]), str(r["deaths"]), str(r["score"])],
					UITokens.ACCENT if r["peer"] == Session.local_peer else UITokens.TEXT_SECONDARY)


func _row(parent: Node, cells: Array, color: Color) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	for i in cells.size():
		var l := _label(row, String(cells[i]).to_upper(), UITokens.SIZE_DATA, color)
		l.custom_minimum_size.x = UITokens.ARENA_SCORE_NAME_W if i == 0 else UITokens.ARENA_SCORE_COL_W


func _team_score(team: int) -> int:
	var sum := 0
	for r: Dictionary in _rows:
		if r["team"] == team:
			sum += int(r["score"])
	return sum


static func _clock(sec: float) -> String:
	var s := ceili(sec)
	return "%02d:%02d" % [s / 60, s % 60]


func _label(parent: Node, text: String, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	if size_px >= UITokens.SIZE_TITLE or size_px == UITokens.SIZE_LABEL:
		UITokens.apply_font_label(l, size_px)
	else:
		UITokens.apply_font_data(l, size_px)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	UITokens.style_button(b)
	UITokens.apply_font_label(b, UITokens.SIZE_LABEL)
	b.pressed.connect(action)
	parent.add_child(b)
	return b
