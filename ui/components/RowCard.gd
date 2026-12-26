extends PanelContainer
class_name RowCard

## One list row in a panel: picture, title, detail line, then stats and buttons on the right.


static func make(picture: Control, title: String, detail: String, right: Array[Control] = [], active: bool = false) -> RowCard:
	var card := RowCard.new()
	var box := UITokens.panel_style(false, active)
	box.set_content_margin_all(UITokens.SPACE_MD)
	card.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UITokens.SPACE_LG)
	card.add_child(row)
	if picture != null:
		picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(picture)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	var head := Label.new()
	head.text = title
	head.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	UITokens.apply_font_label_weight(head, UITokens.SIZE_LABEL, UITokens.WEIGHT_STRONG)
	text.add_child(head)
	if detail != "":
		var line := data_label(detail, UITokens.TEXT_SECONDARY)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(line)
	for c in right:
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(c)
	return card


## A small muted header over a value, right-aligned.
static func stat(header: String, value: String, colour: Color) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = UITokens.ECON_STAT_W
	box.add_theme_constant_override("separation", 0)
	box.add_child(data_label(header, UITokens.TEXT_MUTED))
	box.add_child(data_label(value, colour, UITokens.SIZE_DATA))
	for l: Label in box.get_children():
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return box


static func icon(texture: Texture2D, px: float) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = texture
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.custom_minimum_size = Vector2.ONE * px
	return pic


static func data_label(text: String, colour: Color, font_size: int = UITokens.SIZE_DATA_SMALL) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", colour)
	UITokens.apply_font_data(l, font_size)
	return l
