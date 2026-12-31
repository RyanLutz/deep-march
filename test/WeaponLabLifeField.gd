extends Control

## Editor for a value over the life of an atom: a Curve (0..1) or a Gradient. Drag a point to move it. Click an empty place
## to add one. Right click removes one. Double click on a gradient point opens its colour.
## It always edits a copy, so a layer never changes the curve of its atom.

signal changed(value: Resource)

const ColorField := preload("res://test/WeaponLabColor.gd")
const HEIGHT := 40.0
const POINT := 4.0
const GRAB := 8.0

var is_gradient := false
var disabled := false
var own := false   # accent border: set here, not a default
var _res: Resource = null   # null: nothing set
var _held := -1
var _picker: ColorField = null
var _picked := -1


func _ready() -> void:
	custom_minimum_size.y = HEIGHT
	tooltip_text = "click: add   drag: move   right click: remove" + ("   double click: colour" if is_gradient else "")
	if is_gradient:
		_picker = ColorField.new()
		_picker.hide()
		_picker.color_changed.connect(func(c: Color) -> void:
			(_res as Gradient).set_color(_picked, c)
			_emit())
		add_child(_picker)


func show_value(v: Variant) -> void:
	if _held >= 0 or (_picker != null and _picker.get_popup().visible):
		return   # the user edits it now
	_res = (v as Resource).duplicate() if v != null else null
	queue_redraw()


func _emit() -> void:
	queue_redraw()
	changed.emit(_res.duplicate())


func _count() -> int:
	if _res == null:
		return 0
	return (_res as Gradient).get_point_count() if is_gradient else (_res as Curve).point_count


func _place(i: int) -> Vector2:
	if is_gradient:
		return Vector2((_res as Gradient).get_offset(i), 0.5) * size
	var p := (_res as Curve).get_point_position(i)
	return Vector2(p.x, 1.0 - p.y) * size


func _at(pos: Vector2) -> int:
	for i in _count():
		if _place(i).distance_to(pos) < GRAB or (is_gradient and absf(_place(i).x - pos.x) < GRAB):
			return i
	return -1


## Without a value yet: what the atom does now (a straight line, a constant colour).
func _begin() -> void:
	if _res != null:
		return
	if is_gradient:
		_res = Gradient.new()
		(_res as Gradient).colors = [Color.WHITE, Color.WHITE]
	else:
		_res = Curve.new()
		(_res as Curve).add_point(Vector2.ZERO, 0.0, 1.0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
		(_res as Curve).add_point(Vector2.ONE, 1.0, 0.0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)


func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	var b := event as InputEventMouseButton
	if b != null and b.pressed and b.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		accept_event()
		_begin()
		var i := _at(b.position)
		if b.button_index == MOUSE_BUTTON_RIGHT:
			if i >= 0 and _count() > 2:
				if is_gradient:
					(_res as Gradient).remove_point(i)
				else:
					(_res as Curve).remove_point(i)
				_emit()
		elif i >= 0 and b.double_click and is_gradient:
			_picked = i
			_picker.color = (_res as Gradient).get_color(i)
			_picker.get_popup().popup(Rect2i(Vector2i(get_screen_position() + Vector2(-size.x, size.y)), Vector2i.ZERO))
		else:
			if i < 0:
				var x := clampf(b.position.x / size.x, 0.0, 1.0)
				if is_gradient:
					(_res as Gradient).add_point(x, (_res as Gradient).sample(x))
				else:
					(_res as Curve).add_point(Vector2(x, clampf(1.0 - b.position.y / size.y, 0.0, 1.0)), 0.0, 0.0,
							Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
				i = _at(b.position)
				_emit()
			_held = i
	elif b != null and b.button_index == MOUSE_BUTTON_LEFT:
		_held = -1
	elif event is InputEventMouseMotion and _held >= 0:
		var to: Vector2 = (event.position / size).clamp(Vector2.ZERO, Vector2.ONE)
		if is_gradient:
			(_res as Gradient).set_offset(_held, to.x)
			_held = _at(event.position)   # the points sort themselves
		else:
			_held = (_res as Curve).set_point_offset(_held, to.x)
			(_res as Curve).set_point_value(_held, 1.0 - to.y)
		_emit()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UITokens.FILL_SUBTLE)
	draw_rect(Rect2(Vector2.ZERO, size), UITokens.ACCENT_DIM if own else UITokens.BORDER, false)
	var steps := 48
	if is_gradient and _res != null:
		for i in steps:
			draw_rect(Rect2(size.x * i / steps, 0.0, size.x / steps + 1.0, size.y), (_res as Gradient).sample(float(i) / (steps - 1)))
	else:
		var line := PackedVector2Array()
		for i in steps + 1:
			var x := float(i) / steps
			var y := 1.0 if is_gradient else x if _res == null else (_res as Curve).sample(x)
			line.append(Vector2(x, 1.0 - y) * size)
		draw_polyline(line, UITokens.TEXT_MUTED if _res == null or disabled else UITokens.ACCENT)
	for i in _count():
		draw_circle(_place(i), POINT, UITokens.TEXT_PRIMARY)
		draw_arc(_place(i), POINT, 0.0, TAU, 12, UITokens.SURFACE_OPAQUE)
