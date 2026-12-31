extends Control

## Layers of a composite on one time axis (system-effects_lab.md §3). A row is a layer: drag its bar for the delay, drag the row
## for the order, click to select.

signal selected(layer: int)
signal moved(from: int, to: int)
signal delayed(layer: int, seconds: float)

const ROW_H := 18.0
const NAME_W := 88.0
const DELAY_W := 44.0
const CHANCE_W := 40.0
const STEP_S := 0.01
const GRAB := 4.0
const SPARE := 1.25   # the axis is longer than the effect: room to drag

## One per layer: {name, delay, span: Vector2 (start and end, INF: until stop), fixed: no delay,
## range: ± of the delay, chance: percent}.
var rows: Array = []
var chosen := 0

var _axis := 1.0
var _press := Vector2.ZERO
var _from := -1          # pressed row
var _to := -1            # row under the mouse in a drag for the order
var _bar_delay := -1.0   # delay at the press, in a drag of a bar


func _init() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func show_rows(new_rows: Array, now: int) -> void:
	rows = new_rows
	chosen = now
	custom_minimum_size.y = ROW_H * (rows.size() + 1)
	if _from < 0:   # not in a drag: the bars stay under the mouse
		_axis = 0.0
		for r: Dictionary in rows:
			_axis = maxf(_axis, (r.span.y if is_finite(r.span.y) else r.span.x) + r.range)
		_axis = _axis * SPARE if _axis > 0.0 else 1.0
	queue_redraw()


func _bar_x() -> float:
	return NAME_W + DELAY_W


func _bar(i: int) -> Rect2:
	var w := size.x - _bar_x()
	var span: Vector2 = rows[i].span
	var from := minf(span.x / _axis, 1.0) * w
	var to := minf(span.y / _axis, 1.0) * w
	return Rect2(_bar_x() + from, ROW_H * (i + 1) + UITokens.SPACE_XS, maxf(to - from, UITokens.SPACE_XS), ROW_H - 2.0 * UITokens.SPACE_XS)


func _row_at(y: float) -> int:
	return clampi(floori(y / ROW_H) - 1, 0, rows.size() - 1)


func _gui_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if b != null and b.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if b.pressed and not rows.is_empty() and b.position.y >= ROW_H:
			_press = b.position
			_from = _row_at(b.position.y)
			_to = _from
			_bar_delay = rows[_from].delay if not rows[_from].fixed and _bar(_from).grow(GRAB).has_point(b.position) else -1.0
			chosen = _from
			queue_redraw()
			selected.emit(_from)
		elif not b.pressed and _from >= 0:
			var from := _from
			var to := _to
			_from = -1
			if _bar_delay < 0.0 and to != from:
				moved.emit(from, to)
			show_rows(rows, chosen)
	elif event is InputEventMouseMotion and _from >= 0:
		accept_event()
		if _bar_delay >= 0.0:
			var seconds := maxf(snappedf(_bar_delay + (event.position.x - _press.x) / (size.x - _bar_x()) * _axis, STEP_S), 0.0)
			if seconds != rows[_from].delay:
				delayed.emit(_from, seconds)
		else:
			_to = _row_at(event.position.y)
			queue_redraw()


func _draw() -> void:
	var font := UITokens.get_font_data()
	var line := func(text: String, x: float, row: int, tint: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		draw_string(font, Vector2(x, ROW_H * row + ROW_H - UITokens.SPACE_SM), text, align, width, UITokens.SIZE_DATA_SMALL, tint)
	var w := size.x - _bar_x()
	line.call("LAYERS", 0.0, 0, UITokens.TEXT_MUTED)
	line.call("0 s", _bar_x(), 0, UITokens.TEXT_MUTED)
	line.call("%.2f s" % (_axis * 0.5), _bar_x() + w * 0.25, 0, UITokens.TEXT_MUTED, w * 0.5, HORIZONTAL_ALIGNMENT_CENTER)
	line.call("%.2f s" % _axis, _bar_x() + w * 0.5, 0, UITokens.TEXT_MUTED, w * 0.5, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in rows.size():
		var on := i == chosen
		if on:
			draw_rect(Rect2(0.0, ROW_H * (i + 1), size.x, ROW_H), UITokens.ACCENT_FAINT)
		line.call("%d %s" % [i + 1, rows[i].name], UITokens.SPACE_2XS, i + 1, UITokens.ACCENT if on else UITokens.TEXT_PRIMARY)
		line.call("-" if rows[i].fixed else "%.2f s" % rows[i].delay, NAME_W, i + 1, UITokens.TEXT_SECONDARY if on else UITokens.TEXT_MUTED)
		draw_rect(Rect2(_bar_x(), ROW_H * (i + 1) + UITokens.SPACE_XS, w, ROW_H - 2.0 * UITokens.SPACE_XS), UITokens.FILL_SUBTLE)
		if rows[i].range > 0.0:   # where the start can be
			var from := maxf(rows[i].span.x - rows[i].range, 0.0) / _axis * w
			var to := minf((rows[i].span.x + rows[i].range) / _axis, 1.0) * w
			draw_rect(Rect2(_bar_x() + from, ROW_H * (i + 1) + UITokens.SPACE_2XS, to - from, ROW_H - 2.0 * UITokens.SPACE_2XS), UITokens.BORDER)
		var until_stop := not is_finite(rows[i].span.y)
		draw_rect(_bar(i), (UITokens.ACCENT_DIM if until_stop else UITokens.ACCENT) if on else (UITokens.BORDER if until_stop else UITokens.TEXT_MUTED))
	for i in rows.size():   # over the bars
		if rows[i].chance < 100:
			line.call("%d %%" % rows[i].chance, size.x - CHANCE_W - UITokens.SPACE_XS, i + 1, UITokens.TEXT_PRIMARY, CHANCE_W, HORIZONTAL_ALIGNMENT_RIGHT)
	if _from >= 0 and _bar_delay < 0.0 and _to != _from:   # where the row goes
		var y := ROW_H * (_to + (2 if _to > _from else 1))
		draw_line(Vector2(0.0, y), Vector2(size.x, y), UITokens.ACCENT, UITokens.SPACE_2XS)
