extends PanelContainer
class_name TetherPanel

## Tether state, cable tension, disrupted and broken systems of the controlled ship
## (system-tethers_and_disruption.md §10, phase-damage_resolution.md §Part damage). Child of PilotHUD, right of the mode tag. Client UI only.

const _STATBAR := preload("res://ui/components/StatBar.tscn")

var _ship: Node
var _box: VBoxContainer
var _tethers: Dictionary = {}   # hardpoint id -> StatBar (grapple) or Label (tractor)
var _systems: Dictionary = {}   # system -> Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UITokens.panel_style())
	offset_left = UITokens.TETHER_PANEL_LEFT
	offset_top = UITokens.TETHER_PANEL_TOP
	custom_minimum_size = Vector2(UITokens.TETHER_PANEL_WIDTH, 0)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UITokens.SPACE_MD)
	add_child(margin)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", UITokens.SPACE_XS)
	margin.add_child(_box)
	visible = false
	GameEventBus.player_ship_changed.connect(_bind)
	GameEventBus.tether_attached.connect(_on_attached)
	GameEventBus.tether_ended.connect(_on_ended)
	GameEventBus.target_selected.connect(_on_target)
	GameEventBus.tether_tension.connect(func(ship: Node, hp_id: String, ratio: float, _length: float) -> void:
		if ship == _ship and _tethers.get(hp_id) is StatBar:
			(_tethers[hp_id] as StatBar).set_ratio(ratio))
	GameEventBus.system_state_changed.connect(_on_system_state)
	GameEventBus.part_destroyed.connect(func(ship: Node, part: StringName) -> void:
		if ship == _ship:
			GameEventBus.toast_requested.emit(&"part", &"warning", UITokens.PART_LOST_TEXT % String(part).replace("_", " ").to_upper(), false))
	GameEventBus.ship_jam_level_changed.connect(func(ship: Node, level: int) -> void:
		if ship != _ship:
			return
		_drop(_systems, &"jam")
		if level > 0:
			_systems[&"jam"] = _label(UITokens.JAM_TEXT % level, UITokens.STATUS_WARNING)
			visible = true)
	_bind(PlayerState.active_ship)


func _bind(ship: Node) -> void:
	_ship = ship
	for node: Node in _tethers.values() + _systems.values():
		node.queue_free()
	_tethers.clear()
	_systems.clear()
	visible = false


func _on_attached(ship: Node, hp_id: String, _body: Node, _anchor: Vector3, _point: Vector3, source_id: String) -> void:
	if ship != _ship:
		return
	_drop(_tethers, hp_id)
	var kind := "tractor" if TetherService.is_tractor(source_id) else "grapple"
	if kind == "grapple":
		var bar := _STATBAR.instantiate() as StatBar
		_box.add_child(bar)
		bar.set_header(UITokens.TETHER_NAME[kind])
		bar.set_fill_color(UITokens.STATUS_WARNING)
		bar.set_ratio(0.0)
		_tethers[hp_id] = bar
	else:
		_tethers[hp_id] = _label(UITokens.TETHER_NAME[kind], UITokens.ACCENT)
	visible = true


func _on_ended(ship: Node, hp_id: String, why: StringName) -> void:
	if ship != _ship:
		return
	_drop(_tethers, hp_id)
	if why != &"released":
		GameEventBus.toast_requested.emit(&"tether", &"warning", UITokens.TETHER_END_TEXT.get(String(why), "TETHER LOST"), false)


## The selected target (system-tethers_and_disruption.md §7).
func _on_target(ship: Node, body: Node) -> void:
	if ship != _ship:
		return
	_drop(_systems, &"target")
	if body == null:
		return
	var other := body as Ship
	var label := _label(UITokens.TARGET_TEXT % (other.display_name.to_upper() if other != null else "ASTEROID"), UITokens.ACCENT)
	_systems[&"target"] = label
	body.tree_exiting.connect(func() -> void:
		if _systems.get(&"target") == label:
			_drop(_systems, &"target"), CONNECT_ONE_SHOT)
	visible = true


func _on_system_state(ship: Node, system: StringName, state: StringName) -> void:
	if ship != _ship:
		return
	_drop(_systems, system)
	if state != SystemDisruption.NORMAL:
		_systems[system] = _label(UITokens.SYSTEM_STATE_TEXT % [String(system).to_upper(), String(state).to_upper()],
				UITokens.STATUS_DANGER if state in [SystemDisruption.DISABLED, SystemDisruption.BROKEN] else UITokens.STATUS_WARNING)
		visible = true


func _label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	UITokens.apply_font_label(label, UITokens.SIZE_LABEL)
	_box.add_child(label)
	return label


func _drop(from: Dictionary, key: Variant) -> void:
	if from.has(key):
		from[key].queue_free()
		from.erase(key)
	visible = not _tethers.is_empty() or not _systems.is_empty()
	reset_size.call_deferred()
