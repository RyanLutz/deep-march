extends PanelContainer
class_name BoardingPanel

## Crew and boarding of the controlled ship (system-crew/system-crew_and_boarding.md §7). Child of PilotHUD,
## under the tether panel. Shown while the ship's grapple holds a ship, while it boards, or while it is
## boarded. Client UI only: RECALL is a request; the board key is read by InputManager.

var _ship: Node
var _hooked: Dictionary = {}    # hardpoint id -> held ship (grapple only)
var _fight: Node = null         # the other ship of a boarding the own ship is in
var _won := false
var _boarder := false           # the own ship sent the boarders (else it is boarded)
var _us := 0
var _them := 0
var _crew: Label
var _line: Label
var _sides: Label
var _recall: Button


func _ready() -> void:
	add_theme_stylebox_override("panel", UITokens.panel_style())
	offset_left = UITokens.TETHER_PANEL_LEFT
	offset_top = UITokens.BOARD_PANEL_TOP
	custom_minimum_size = Vector2(UITokens.BOARD_PANEL_WIDTH, 0)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UITokens.SPACE_MD)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UITokens.SPACE_XS)
	margin.add_child(box)
	_crew = _label(box, UITokens.TEXT_PRIMARY)
	_line = _label(box, UITokens.STATUS_WARNING)
	_sides = _label(box, UITokens.TEXT_PRIMARY)
	_recall = Button.new()
	_recall.text = UITokens.BOARD_BUTTON_RECALL
	_recall.focus_mode = Control.FOCUS_NONE   # flight keys stay with the ship
	UITokens.style_button(_recall)
	_recall.pressed.connect(func() -> void:
		if is_instance_valid(_ship):
			GameEventBus.request_board_recall.emit(EntityRegistry.id_of(_ship)))
	box.add_child(_recall)
	GameEventBus.player_ship_changed.connect(_bind)
	GameEventBus.crew_changed.connect(func(ship: Node, _s: int, _m: int) -> void:
		if ship == _ship:
			_refresh())
	GameEventBus.tether_attached.connect(func(ship: Node, hp_id: String, body: Node, _a: Vector3, _p: Vector3, weapon_id: String) -> void:
		var def := ContentRegistry.get_weapon(weapon_id)
		if ship == _ship and body is Ship and def != null and def.archetype == "grapple":
			_hooked[hp_id] = body
			_refresh())
	GameEventBus.tether_ended.connect(func(ship: Node, hp_id: String, _why: StringName) -> void:
		if ship == _ship and _hooked.erase(hp_id):
			_refresh())
	GameEventBus.boarding_started.connect(func(ship: Node, target: Node, s: int, m: int) -> void:
		if ship == _ship or target == _ship:
			_fight = target if ship == _ship else ship
			_boarder = ship == _ship
			_won = false
			_us = s + m if ship == _ship else (_ship as Ship).crew_heads()
			_them = (target as Ship).crew_heads() if ship == _ship and target is Ship else s + m
			_refresh())
	GameEventBus.boarding_round.connect(func(ship: Node, target: Node, boarders: int, defenders: int) -> void:
		if ship == _ship or target == _ship:
			_us = boarders if ship == _ship else defenders
			_them = defenders if ship == _ship else boarders
			_refresh())
	GameEventBus.boarding_ended.connect(_on_ended)
	_bind(PlayerState.active_ship)


func _label(box: Control, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", color)
	UITokens.apply_font_data(l, UITokens.SIZE_DATA)
	box.add_child(l)
	return l


## Shown text (tests).
func text() -> String:
	return "%s | %s | %s" % [_crew.text, _line.text, _sides.text]


func _bind(ship: Node) -> void:
	_ship = ship
	_hooked.clear()
	_fight = null
	_refresh()


func _on_ended(ship: Node, target: Node, result: StringName) -> void:
	if ship != _ship and target != _ship:
		return
	if result == &"won" and ship == _ship:
		_won = true
	else:
		_fight = null
		_won = false
		var text: String = UITokens.BOARD_END_TEXT.get(String(result), String(result).replace("_", " ").to_upper())
		GameEventBus.toast_requested.emit(&"boarding", &"warning", text, false)
	_refresh()


func _refresh() -> void:
	var ship := _ship as Ship if is_instance_valid(_ship) else null
	var fighting := is_instance_valid(_fight)
	visible = ship != null and (fighting or not _hooked.is_empty())
	if not visible:
		return
	var lim := ship.crew_limits
	_crew.text = UITokens.BOARD_TEXT_CREW % [int(ship.crew.get("sailors", 0)), int(lim.get("capacity", 0)),
		int(ship.crew.get("marines", 0)), int(lim.get("marines", 0))]
	var name_text := String((_fight as Ship).display_name).to_upper() if fighting and _fight is Ship else ""
	_line.text = (UITokens.BOARD_TEXT_WON if _won else UITokens.BOARD_TEXT_FIGHT % name_text) if fighting else UITokens.BOARD_TEXT_HINT
	_sides.text = UITokens.BOARD_TEXT_SIDES % [_us, _them]
	_sides.visible = fighting
	_recall.visible = fighting and _boarder
