extends VBoxContainer
class_name ToastStack

## Toasts at the bottom centre (system-ui_design.md, Toasts). Client UI only. Other UI asks for a
## toast on GameEventBus (toast_requested / toast_cleared). Each tone has one color and one sound.

const SOUND_PATH := "res://assets/audio/ui/toast_%s.wav"

var _toasts := {}   # id -> {panel, label, held, until (ms)}; insertion order = age
var _shown := {}    # id -> time (ms) of the last sound
var _player := AudioStreamPlayer.new()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_bottom = -UITokens.TOAST_BOTTOM
	offset_top = offset_bottom
	offset_left = 0.0     # set_anchors_preset keeps the old rect: centre it again
	offset_right = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_player)
	GameEventBus.toast_requested.connect(_on_requested)
	GameEventBus.toast_cleared.connect(_remove)


## Texts on screen, oldest first (tests).
func texts() -> Array:
	return _toasts.values().map(func(t: Dictionary) -> String: return t.label.text)


func _on_requested(id: StringName, tone: StringName, text: String, held: bool) -> void:
	var now := Time.get_ticks_msec()
	var recent: bool = _shown.has(id) and now - int(_shown[id]) < int(UITokens.TOAST_COOLDOWN_SEC * 1000.0)
	var until := now + int(UITokens.TOAST_SEC * 1000.0)
	if _toasts.has(id):
		_toasts[id].label.text = text
		_toasts[id].until = until
		return
	if recent and not held:
		return
	var color: Color = UITokens.TOAST_COLORS.get(tone, UITokens.ACCENT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITokens.panel_style(true))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UITokens.SPACE_MD)
	panel.add_child(margin)
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	UITokens.apply_font_data(label, UITokens.SIZE_DATA)
	margin.add_child(label)
	add_child(panel)
	_toasts[id] = {"panel": panel, "label": label, "held": held, "until": until}
	while _toasts.size() > UITokens.TOAST_MAX:
		_remove(_oldest_timed())
	if not recent:
		_shown[id] = now
		_play(tone)


func _oldest_timed() -> StringName:
	for id: StringName in _toasts:
		if not _toasts[id].held:
			return id
	return _toasts.keys()[0]


func _remove(id: StringName) -> void:
	if _toasts.has(id):
		_toasts[id].panel.queue_free()
		_toasts.erase(id)


func _play(tone: StringName) -> void:
	var path := SOUND_PATH % tone
	if ResourceLoader.exists(path):
		_player.stream = load(path)
		_player.play()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	for id: StringName in _toasts.keys():
		if not _toasts[id].held and now >= int(_toasts[id].until):
			_remove(id)
