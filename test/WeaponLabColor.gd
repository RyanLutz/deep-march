extends Button

## Color control of both labs (system-effects_lab.md §5): a swatch that opens a popover with a slider for R, G, B and A, from 0
## to 4. Above 1 the color glows. It has the members of a ColorPickerButton that the labs use.

signal color_changed(color: Color)

const CHANNELS: Array[String] = ["R", "G", "B", "A"]
const MAX := 4.0
const STEP := 0.01
const SLIDER_W := 150.0
const VALUE_W := 76.0
const BAR_H := 18.0
const REOPEN_GUARD_MS := 100

var color := Color.WHITE:
	set(v):
		color = v
		tooltip_text = "R %.2f  G %.2f  B %.2f  A %.2f" % [v.r, v.g, v.b, v.a]
		queue_redraw()

var _popup: PopupPanel
var _hidden_ms := -1000   # when the popover last closed
var _bar: Control
var _sliders: Array[HSlider] = []


func _init() -> void:
	focus_mode = Control.FOCUS_NONE


func _ready() -> void:
	UITokens.style_button(self)
	custom_minimum_size.y = UITokens.SPACE_XL
	# A click on the swatch closes the open popover first, then arrives here: it must not open it again.
	action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	pressed.connect(func() -> void:
		var popup := get_popup()
		if popup.visible or Time.get_ticks_msec() - _hidden_ms < REOPEN_GUARD_MS:
			return
		popup.popup(Rect2i(Vector2i(get_screen_position() + Vector2(size.x - popup.get_contents_minimum_size().x, size.y)), Vector2i.ZERO)))


func _draw() -> void:
	draw_color(self, Rect2(Vector2.ZERO, size).grow(-UITokens.SPACE_XS), color)


## A color above 1 as far as the screen can show it: the same hue at full light.
static func draw_color(on: CanvasItem, rect: Rect2, c: Color) -> void:
	var top := maxf(maxf(c.r, c.g), maxf(c.b, 1.0))
	on.draw_rect(rect, UITokens.SURFACE_OPAQUE)
	on.draw_rect(rect, Color(c.r / top, c.g / top, c.b / top, clampf(c.a, 0.0, 1.0)))


## Built at the first use. The sliders take the present color each time it opens.
func get_popup() -> PopupPanel:
	if _popup == null:
		_build()
	return _popup


func _build() -> void:
	_popup = PopupPanel.new()
	var style := UITokens.panel_style(true, true)
	style.set_content_margin_all(UITokens.SPACE_MD)
	_popup.add_theme_stylebox_override("panel", style)
	add_child(_popup)
	_popup.popup_hide.connect(func() -> void: _hidden_ms = Time.get_ticks_msec())
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	_popup.add_child(box)
	_text(box, "COLOR", UITokens.TEXT_MUTED)
	_bar = Control.new()
	_bar.custom_minimum_size.y = BAR_H
	_bar.draw.connect(func() -> void: draw_color(_bar, Rect2(Vector2.ZERO, _bar.size), color))
	box.add_child(_bar)
	var tints := [UITokens.STATUS_DANGER, UITokens.STATUS_SUCCESS, UITokens.TAC_ACCENT, UITokens.TEXT_SECONDARY]
	for i in CHANNELS.size():
		_channel(box, i, tints[i])
	_text(box, "mark = 1.0 · above it glows", UITokens.TEXT_MUTED)
	_popup.about_to_popup.connect(func() -> void:
		for i in CHANNELS.size():
			_show_channel(i)
		_bar.queue_redraw())


func _channel(box: VBoxContainer, i: int, tint: Color) -> void:
	var h := HBoxContainer.new()
	box.add_child(h)
	_text(h, CHANNELS[i], UITokens.TEXT_SECONDARY).custom_minimum_size.x = UITokens.SPACE_LG
	var slider := HSlider.new()
	slider.max_value = MAX
	slider.step = STEP
	slider.allow_greater = true   # a value from a file stays as it is
	slider.custom_minimum_size.x = SLIDER_W
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	for entry: Array in [["slider", UITokens.BORDER], ["grabber_area", tint], ["grabber_area_highlight", tint]]:
		var line := StyleBoxFlat.new()
		line.bg_color = entry[1]
		line.content_margin_top = UITokens.SPACE_2XS
		line.content_margin_bottom = UITokens.SPACE_2XS
		slider.add_theme_stylebox_override(entry[0], line)
	slider.draw.connect(func() -> void:   # the mark at 1
		slider.draw_line(Vector2(slider.size.x / MAX, 0.0), Vector2(slider.size.x / MAX, slider.size.y), UITokens.TEXT_PRIMARY, UITokens.BORDER_PX))
	h.add_child(slider)
	var number := SpinBox.new()
	number.custom_arrow_step = 0.1
	number.custom_minimum_size.x = VALUE_W
	UITokens.style_field(number.get_line_edit())
	h.add_child(number)
	slider.share(number)
	_sliders.append(slider)
	slider.value_changed.connect(func(v: float) -> void:
		var out := color
		out[i] = v   # only this channel: the others keep their exact values
		color = out
		_bar.queue_redraw()
		color_changed.emit(out))


## The slider shows a value that did not come from it.
func _show_channel(i: int) -> void:
	_sliders[i].set_block_signals(true)
	_sliders[i].value = color[i]
	_sliders[i].set_block_signals(false)
	_sliders[i].queue_redraw()


func _text(parent: Control, caption: String, tint: Color) -> Label:
	var l := Label.new()
	l.text = caption
	UITokens.apply_font_data(l, UITokens.SIZE_DATA_SMALL)
	l.add_theme_color_override("font_color", tint)
	parent.add_child(l)
	return l
