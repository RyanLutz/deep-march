extends Control

## Start screen (system-arena.md, Main menu): the main game, the combat arena, the data studio (debug builds) or quit.

const MAIN := "res://Main.tscn"
const ARENA := "res://test/Arena.tscn"
const Studio := preload("res://ui/Studio.gd")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and not Engine.has_meta(&"menu_seen"):   # host, join, server and test starts
		Engine.set_meta(&"menu_seen", true)
		if not args.has("--scene"):   # --scene is Session's own change
			get_tree().change_scene_to_file.call_deferred(MAIN)
		return
	var back := ColorRect.new()
	back.color = UITokens.SURFACE_OPAQUE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UITokens.SPACE_MD)
	centre.add_child(box)
	var title := Label.new()
	title.text = UITokens.MENU_TITLE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UITokens.apply_font_label(title, UITokens.SIZE_TITLE)
	title.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	box.add_child(title)
	_button(box, UITokens.MENU_TEXT_GAME, get_tree().change_scene_to_file.bind(MAIN), true)
	_button(box, UITokens.MENU_TEXT_ARENA, get_tree().change_scene_to_file.bind(ARENA))
	if OS.is_debug_build():
		_button(box, UITokens.MENU_TEXT_STUDIO, func() -> void: get_tree().root.add_child(Studio.new()))
	_button(box, UITokens.MENU_TEXT_QUIT, get_tree().quit)


func _button(parent: Node, text: String, action: Callable, active: bool = false) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = UITokens.MENU_BUTTON_SIZE
	b.focus_mode = Control.FOCUS_NONE
	UITokens.style_button(b, active)
	UITokens.apply_font_label(b, UITokens.SIZE_LABEL)
	b.pressed.connect(action)
	parent.add_child(b)
