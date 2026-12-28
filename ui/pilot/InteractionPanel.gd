extends PanelContainer
class_name InteractionPanel

## Ship interaction message (system-ship_interactions.md §4): title, terms lines, seconds left, one button per
## choice. Child of PilotHUD, top centre. Client UI only: the answer is a request. Knows no interaction id.

var _ship_id := 0
var _deadline := 0     # msec
var _title: Label
var _lines: Label
var _time: Label
var _row: HBoxContainer


func _ready() -> void:
	add_theme_stylebox_override("panel", UITokens.panel_style(true))
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	custom_minimum_size = Vector2(UITokens.INTERACTION_PANEL_WIDTH, 0)
	offset_left = -UITokens.INTERACTION_PANEL_WIDTH * 0.5
	offset_right = UITokens.INTERACTION_PANEL_WIDTH * 0.5
	offset_top = UITokens.INTERACTION_PANEL_TOP
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UITokens.SPACE_MD)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	margin.add_child(box)
	_title = _label(box, UITokens.STATUS_WARNING)
	_lines = _label(box, UITokens.TEXT_PRIMARY)
	_time = _label(box, UITokens.TEXT_SECONDARY)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", UITokens.SPACE_SM)
	box.add_child(_row)
	visible = false
	GameEventBus.interaction_offered.connect(_on_offered)
	GameEventBus.interaction_resolved.connect(_on_resolved)


func _label(box: Control, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UITokens.apply_font_data(l, UITokens.SIZE_DATA)
	box.add_child(l)
	return l


## Shown text (tests).
func text() -> String:
	return "%s | %s | %s" % [_title.text, _lines.text, _time.text]


func _on_offered(ship: Node, _group: int, faction: String, id: StringName, terms: Dictionary, timeout_sec: float) -> void:
	var def := ContentRegistry.get_interaction(id)
	if def == null:
		return
	_ship_id = EntityRegistry.id_of(ship)
	_deadline = Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	var f := ContentRegistry.get_faction(faction)
	_title.text = (def.title % (f.name if f != null else faction)).to_upper() if "%s" in def.title else def.title
	_lines.text = "\n".join(def.terms.lines(terms)) if def.terms != null else ""
	_lines.visible = _lines.text != ""
	for c in _row.get_children():
		c.queue_free()
	for i in def.choices.size():
		var b := Button.new()
		b.text = def.choices[i].label
		b.focus_mode = Control.FOCUS_NONE   # flight keys stay with the ship
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UITokens.style_button(b, i == 0)
		b.pressed.connect(_answer.bind(def.choices[i].id))
		_row.add_child(b)
	visible = true
	_process(0.0)


func _process(_delta: float) -> void:
	if visible:
		_time.text = UITokens.INTERACTION_TIME % maxi(0, ceili((_deadline - Time.get_ticks_msec()) / 1000.0))


func _answer(choice_id: StringName) -> void:
	if _ship_id != 0:
		GameEventBus.request_answer_interaction.emit(_ship_id, choice_id)


func _on_resolved(ship: Node, _group: int, _id: StringName, result: StringName) -> void:
	if EntityRegistry.id_of(ship) != _ship_id:
		return
	visible = false
	_ship_id = 0
	GameEventBus.toast_requested.emit(&"interaction", &"warning",
		UITokens.INTERACTION_RESULT.get(String(result), String(result).to_upper()), false)
