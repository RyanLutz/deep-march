extends VBoxContainer
class_name RepairTab

## REPAIR tab of the station screen (system-economy.md §10). Client UI only. Persistent child of
## the StationScreen (taken out of the tab area, not freed) so it hears events on any tab.
## Listens to repair_quote, wallet_changed and economy_result; sends request_repair. The server
## price is final: the rows and the total are the last quote.

var _key: String = ""
var _waiting: bool = false
var _ships: Array = []
var _credits: int = -1
var _pending: bool = false
var _sent: int = 0
var _result: String = ""

var _head: HBoxContainer
var _table: VBoxContainer
var _total: Label
var _button: Button
var _line: Label
var _status: Label


func _ready() -> void:
	add_theme_constant_override("separation", UITokens.SPACE_SM)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_head = HBoxContainer.new()
	_head.add_theme_constant_override("separation", 0)
	for i in UITokens.ECON_REPAIR_COLS.size():
		_head.add_child(_cell(UITokens.ECON_REPAIR_COLS[i], i, UITokens.TEXT_MUTED))
	add_child(_head)
	_table = VBoxContainer.new()
	_table.add_theme_constant_override("separation", UITokens.SPACE_2XS)
	add_child(_table)

	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", UITokens.SPACE_LG)
	add_child(act)
	_total = _label("", UITokens.TEXT_PRIMARY)
	act.add_child(_total)
	_button = Button.new()
	_button.text = UITokens.ECON_BUTTON_REPAIR_ALL
	UITokens.style_button(_button, true)
	_button.pressed.connect(_repair_all)
	act.add_child(_button)
	_line = _label("", UITokens.TEXT_SECONDARY)
	add_child(_line)
	_status = _label("", UITokens.TEXT_PRIMARY)
	add_child(_status)

	GameEventBus.repair_quote.connect(_on_quote)
	GameEventBus.wallet_changed.connect(_on_wallet)
	GameEventBus.economy_result.connect(_on_result)
	_rebuild()


func _label(text: String, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", colour)
	UITokens.apply_font_data(l, UITokens.SIZE_DATA_SMALL)
	return l


func _cell(text: String, col: int, colour: Color) -> Label:
	var l := _label(text, colour)
	l.custom_minimum_size.x = UITokens.ECON_REPAIR_COL_WIDTHS[col]
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if col == 0 else HORIZONTAL_ALIGNMENT_RIGHT
	return l


## Called on every dock_state_changed of the controlled ship while docked.
func set_context(key: String, waiting: bool) -> void:
	if key != _key:
		_key = key
		_ships = []
		_pending = false
		_result = ""
	_waiting = waiting
	if is_node_ready():
		_rebuild()


# ─── Read-only getters (tests) ───────────────────────────────────────────────

func row_texts() -> Array[String]:
	var out: Array[String] = []
	for c in _table.get_children():
		if c.has_meta("ship"):
			var parts: Array[String] = []
			for l in c.get_children():
				parts.append((l as Label).text)
			out.append(" ".join(parts))
	return out


func empty_text() -> String:
	for c in _table.get_children():
		if not c.has_meta("ship"):
			return (c as Label).text
	return ""


func total_text() -> String:
	return _total.text


func line_text() -> String:
	return _line.text


func status_text() -> String:
	return _status.text


func is_pending() -> bool:
	return _pending


func repair_disabled() -> bool:
	return _button.disabled


func press_repair_all() -> void:
	_repair_all()


# ─── Rules ───────────────────────────────────────────────────────────────────

func _sum() -> int:
	var t := 0
	for s: Dictionary in _ships:
		t += int(s["cost"])
	return t


## "" when REPAIR ALL can be sent, else the reason text.
func _blocked() -> String:
	if _ships.is_empty():
		return UITokens.ECON_TEXT_NOTHING_TO_REPAIR
	if _waiting:
		return UITokens.ECON_TEXT_REPAIR_WAITING
	if _pending:
		return UITokens.ECON_TEXT_PENDING
	if _credits >= 0 and _credits < _sum():
		return UITokens.ECONOMY_REASON_TEXT["no_credits"]
	return ""


func _repair_all() -> void:
	if _blocked() != "":
		return
	var ids: Array = []
	for s: Dictionary in _ships:
		ids.append(int(s["id"]))
	_pending = true
	_sent = ids.size()
	_result = ""
	GameEventBus.request_repair.emit(_key, ids)
	_update()


# ─── Events ──────────────────────────────────────────────────────────────────

func _on_quote(key: String, ships: Array) -> void:
	if key != _key:
		return
	_ships = ships
	if is_node_ready():
		_rebuild()


func _on_wallet(balance: int) -> void:
	_credits = balance
	if is_node_ready():
		_update()


func _on_result(kind: StringName, ok: bool, reason: String, info: Dictionary) -> void:
	if kind != &"repair":
		return
	_pending = false
	if ok:
		_result = UITokens.ECON_TEXT_REPAIRED % [_sent, int(info.get("total", 0))]
	else:
		_result = String(UITokens.ECONOMY_REASON_TEXT.get(reason, reason.replace("_", " ").to_upper()))
	_update()


# ─── Text ────────────────────────────────────────────────────────────────────

func _rebuild() -> void:
	for c in _table.get_children():
		_table.remove_child(c)
		c.queue_free()
	for s: Dictionary in _ships:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		row.set_meta("ship", int(s["id"]))
		var pct := int(round(float(s["hull"]) / maxf(float(s["hull_max"]), 0.001) * 100.0))
		var cells: Array[String] = [String(s["name"]).to_upper(), UITokens.ECON_TEXT_HULL_PCT % pct,
				UITokens.ECON_TEXT_COST % int(s["cost"])]
		for i in cells.size():
			row.add_child(_cell(cells[i], i, UITokens.TEXT_PRIMARY))
		_table.add_child(row)
	if _ships.is_empty():
		_table.add_child(_label(UITokens.ECON_TEXT_NOTHING_TO_REPAIR, UITokens.TEXT_MUTED))
	_head.visible = not _ships.is_empty()
	_update()


func _update() -> void:
	if _button == null:
		return
	var why := _blocked()
	_button.disabled = why != ""
	_total.text = UITokens.ECON_TEXT_REPAIR_TOTAL % _sum() if not _ships.is_empty() else ""
	_total.visible = not _ships.is_empty()
	_button.visible = not _ships.is_empty()
	_line.text = why if not _ships.is_empty() else ""
	_status.text = _result
