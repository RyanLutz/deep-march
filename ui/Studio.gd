extends CanvasLayer

## Data studio (system-studio.md): a button and menu over the developer tool scenes. It lives under the window root.

const TOOLS: Array[Array] = [
	["WEAPONS", "res://test/WeaponLab.tscn"],
	["EFFECTS", "res://test/EffectsLab.tscn"],
	["ASTEROIDS", "res://test/AsteroidLab.tscn"],
	["STATIONS", "res://ui/StationBuilder.tscn"],
	["SHIPS", "res://scenes/tools/ShipViewer.tscn"],
]

var _menu: VBoxContainer
var _buttons: Array[Button] = []


func _ready() -> void:
	layer = 100
	var box := VBoxContainer.new()
	add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_menu = VBoxContainer.new()
	_menu.visible = false
	box.add_child(_menu)
	for i in TOOLS.size():
		_buttons.append(_button(_menu, TOOLS[i][0], open.bind(i)))
	_button(_menu, UITokens.ARENA_TEXT_MAIN_MENU, close)
	_button(box, UITokens.MENU_TEXT_STUDIO, func() -> void: _menu.visible = not _menu.visible)
	open(0)


func open(index: int) -> void:
	_menu.visible = false
	_reset(UITokens.MENU_TEXT_STUDIO)
	for i in _buttons.size():
		UITokens.style_button(_buttons[i], i == index)
	get_tree().change_scene_to_file.call_deferred(TOOLS[index][1])


func close() -> void:
	_reset(ProjectSettings.get_setting("application/config/name"))
	queue_free()
	Session.to_menu()


func _reset(title: String) -> void:
	Engine.time_scale = 1.0
	get_viewport().disable_3d = false   # the effects lab turns 3D off
	get_window().title = title


func _button(parent: Node, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = UITokens.MENU_BUTTON_SIZE
	b.focus_mode = Control.FOCUS_NONE
	UITokens.style_button(b, false)
	UITokens.apply_font_label(b, UITokens.SIZE_LABEL)
	b.pressed.connect(action)
	parent.add_child(b)
	return b
