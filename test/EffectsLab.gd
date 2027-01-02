extends Node3D

## Effects lab (docs/spec/system-vfx/system-effects_lab.md): a library of all composite effects, and an editor for one.
##   Godot --path . res://test/EffectsLab.tscn [-- --open <composite>] [-- --shots <dir>]

const Panel_ := preload("res://test/WeaponLabPanel.gd")
const Files := preload("res://test/WeaponLabFiles.gd")
const Stage := preload("res://test/EffectsLabStage.gd")
const Editor := preload("res://test/EffectsLabEditor.gd")
const Timeline := preload("res://test/EffectsLabTimeline.gd")
const CONFIG_PATH := "res://data/effects_lab.tres"
const ASK := "user://effects_lab_open.txt"   # the weapon lab writes the id to open next
const LOOK_S := 1.0
const EDIT_S := 0.25                 # edits in this time make one update of the pools
const OTHER := "other"
const DETAILS_W := 300.0
const PREVIEW_H := 170.0
const INSPECTOR_W := 352.0
const SEARCH_W := 220.0
const TIMELINE_MAX_H := 172.0
const NAMED_USERS := 3
const NAME_DIALOG_W := 400.0
const ATOM_DIALOG := Vector2(640.0, 440.0)
const ATOM_LIST_W := 280.0

var _cfg: EffectsLabConfig
var _files := Files.new()
var _stage: Stage
var _ui: Panel_                      # makes the controls
var _root: VBoxContainer             # the screen
var _dialog: Control = null
var _open := ""                      # composite in the editor; "": the library
var _selected := ""                  # row of the library
var _layer := 0                      # row of the timeline
var _type := ""                      # filter; "": all
var _needle := ""
var _users: Dictionary = {}          # id -> names, until something changes
var _pending := false
# Parts of the present screen that change without a new screen.
var _unsaved: Control
var _conflicts: VBoxContainer
var _rows: VBoxContainer
var _details: VBoxContainer
var _timeline: Timeline
var _editor: Editor
var _play_button: Button
var _roll_text: Label                # in the corner of the preview


func _ready() -> void:
	_cfg = load(CONFIG_PATH)
	get_window().title = "Effects Lab"
	get_viewport().disable_3d = true   # the stage draws the world
	if FileAccess.file_exists(ASK):
		DirAccess.remove_absolute(ASK)
	_files.watch()
	_stage = Stage.new()
	_stage.cfg = _cfg
	add_child(_stage)
	_stage.played.connect(_show_roll)
	var layer := CanvasLayer.new()
	add_child(layer)
	var back := ColorRect.new()
	back.color = UITokens.SURFACE_OPAQUE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(back)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UITokens.SPACE_MD)
	layer.add_child(margin)
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", UITokens.SPACE_MD)
	margin.add_child(_root)
	_ui = Panel_.new()
	_ui.hide()
	_ui.field_w = Editor.AREA_W
	_ui.edited.connect(_apply)
	layer.add_child(_ui)
	var clock := Timer.new()
	clock.wait_time = LOOK_S
	clock.autostart = true
	clock.timeout.connect(_look)
	add_child(clock)
	var args := OS.get_cmdline_user_args()
	_show(_arg(args, "--open"))
	if _arg(args, "--shots") != "":
		_save_shots(_arg(args, "--shots"))


static func _arg(args: PackedStringArray, key: String) -> String:
	var i := args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else ""


func _exit_tree() -> void:
	Engine.time_scale = 1.0


## Another program changed files, or asks for a composite.
func _look() -> void:
	if _files.look():
		_reloaded()
	if FileAccess.file_exists(ASK):
		var id := FileAccess.get_file_as_string(ASK)
		DirAccess.remove_absolute(ASK)
		get_window().grab_focus()
		if ContentRegistry.effect_composites.has(id):
			_show(id)


func _reloaded() -> void:
	EffectsService.rebuild()
	_show(_open, _layer)
	_stage.refresh()


## A value changed: the rows show it at once, the pools a moment later.
func _apply(file: Resource) -> void:
	_files.dirty[file] = true
	EffectsService.forget_values()
	_show_unsaved()
	_show_timeline()
	if _pending:
		return
	_pending = true
	await get_tree().create_timer(EDIT_S, true, false, true).timeout
	_pending = false
	EffectsService.rebuild()
	_stage.refresh()


## In the editor: the open composite and the atoms of its layers. In the library: all.
func _save() -> void:
	if _files.look(true):
		_reloaded()
	if _open == "":
		_files.save()
	else:
		for r: Resource in _edited_items():
			_files.save(r)
	_show_unsaved()


func _reset() -> void:
	if _open == "":
		_files.reset()
	else:
		var items := _edited_items()
		_files.reset_one(items.pop_front(), Files.COMPOSITE)
		for r: Resource in items:
			_files.revert(r)
	_reloaded()


## The open composite first, then the atoms of its layers.
func _edited_items() -> Array:
	var effect := ContentRegistry.get_composite(_open)
	var out: Array = [effect]
	for l in effect.layers:
		if not l.atom in out:
			out.append(l.atom)
	return out


func _users_of(id: String) -> PackedStringArray:
	if not _users.has(id):
		_users[id] = _files.users(id)
	return _users[id]


# ─── Screens ─────────────────────────────────────────────────────────────────

## The editor with this composite, or the library ("" or unknown).
func _show(id: String, layer := 0) -> void:
	_close_dialog()
	for c in _root.get_children():
		c.free()
	_users.clear()
	_timeline = null
	_editor = null
	_rows = null
	if not ContentRegistry.effect_composites.has(id):
		id = ""
	if id != _open or id == "":
		Engine.time_scale = 1.0
	_open = id
	if id == "":
		_library()
	else:
		_selected = id
		_edit_screen(ContentRegistry.get_composite(id), layer)
	_files.show_conflicts(_conflicts, _ui, _reloaded)
	_show_unsaved()


func _bar() -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", UITokens.SPACE_MD)
	_root.add_child(bar)
	_conflicts = VBoxContainer.new()
	_root.add_child(_conflicts)
	return bar


func _show_unsaved() -> void:
	if is_instance_valid(_unsaved):
		var waiting := _files.unsaved() if _open == "" else _edited_items().any(_files.waits)
		_unsaved.modulate.a = 1.0 if waiting else 0.0 if _open == "" else UITokens.BUILDER_DIM_ALPHA
		for b: Button in _unsaved.get_children():
			b.disabled = not waiting


static func _space(parent: Control) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(c)


func _accent(b: Button) -> Button:
	UITokens.style_primary(b)
	return b


func _box(parent: Control, raised := false) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UITokens.panel_style(raised)
	style.set_content_margin_all(UITokens.SPACE_MD)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	panel.add_child(box)
	return box


func _scrolled(parent: Control, contents: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UITokens.style_scroll(scroll)
	parent.add_child(scroll)
	contents.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(contents)
	return scroll


func _stage_in(parent: Control) -> TextureRect:
	var rect := TextureRect.new()
	parent.add_child(rect)
	_stage.show_in(rect)
	return rect


func _toggle(parent: Control, caption: String, on: Callable, pressed: Callable) -> Button:
	var b := _ui.button(parent, caption, Callable(func() -> void: pass))
	UITokens.style_button(b, on.call())
	b.pressed.connect(func() -> void:
		pressed.call()
		UITokens.style_button(b, on.call()))
	return b


func _play_tools(parent: Control) -> void:
	_play_button = _ui.button(parent, "PLAY", func() -> void:
		if _stage.is_held():
			_stage.stop()
		else:
			_stage.play())
	_play_button.tooltip_text = "a second press stops an effect that runs on"
	_toggle(parent, "LOOP", func() -> bool: return _stage.loop, func() -> void: _stage.loop = not _stage.loop)


# ─── Library ─────────────────────────────────────────────────────────────────

func _ids() -> Array:
	var ids: Array = ContentRegistry.effect_composites.keys()
	ids.sort()
	return ids


## First word of the id, or `other` for a word with one composite.
func _type_of(id: String) -> String:
	var word := id.get_slice("_", 0)
	return word if _ids().filter(func(o: String) -> bool: return o.get_slice("_", 0) == word).size() > 1 else OTHER


static func _atoms_of(effect: EffectResource) -> String:
	var out: Array = []
	for l in effect.layers:
		if not l.atom.atom_id in out:
			out.append(l.atom.atom_id)
	return " · ".join(out)


func _library() -> void:
	var bar := _bar()
	_ui.text(bar, "EFFECTS LAB", UITokens.TEXT_PRIMARY, UITokens.SIZE_TITLE)
	var search := LineEdit.new()
	search.placeholder_text = "search composites…"
	search.text = _needle
	search.custom_minimum_size.x = SEARCH_W
	UITokens.style_field(search)
	search.text_changed.connect(func(t: String) -> void:
		_needle = t.strip_edges().to_lower()
		_fill_list())
	bar.add_child(search)
	_space(bar)
	_unsaved = HBoxContainer.new()
	bar.add_child(_unsaved)
	_ui.button(_unsaved, "RESET", _reset, true)
	_accent(_ui.button(_unsaved, "SAVE", _save, true))
	_accent(_ui.button(bar, "+ NEW COMPOSITE", _ask_new))
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 0)
	_root.add_child(filters)
	var counts := {}
	for id: String in _ids():
		counts[_type_of(id)] = counts.get(_type_of(id), 0) + 1
	var types: Array = counts.keys().filter(func(t: String) -> bool: return t != OTHER)
	if counts.has(OTHER):
		types.append(OTHER)
	if not _type in types:
		_type = ""
	for t: String in [""] + types:
		var b := _ui.button(filters, "%s %d" % [t.to_upper() if t != "" else "ALL", counts[t] if t != "" else _ids().size()], func() -> void: pass)
		UITokens.style_tab(b, t == _type)
		b.pressed.connect(func() -> void:
			_type = t
			_show(""), CONNECT_DEFERRED)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", UITokens.SPACE_MD)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(body)
	var list := _box(body)
	(list.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 0)
	_scrolled(list, _rows)
	_details = _box(body)
	(_details.get_parent() as Control).custom_minimum_size.x = DETAILS_W
	_fill_list()
	_select(_selected if ContentRegistry.effect_composites.has(_selected) else String(_ids()[0]) if not _ids().is_empty() else "")


func _shown_ids() -> Array:
	return _ids().filter(func(id: String) -> bool:
		var effect := ContentRegistry.get_composite(id)
		return (_type == "" or _type_of(id) == _type) and (_needle == ""
				or ("%s %s %s" % [id, effect.description, _atoms_of(effect)]).to_lower().contains(_needle)))


func _fill_list() -> void:
	for c in _rows.get_children():
		c.free()
	for id: String in _shown_ids():
		_list_row(id)
	if _rows.get_child_count() == 0:
		_ui.text(_rows, "No composite matches.", UITokens.TEXT_MUTED)


func _list_row(id: String) -> void:
	var effect := ContentRegistry.get_composite(id)
	var b := _ui.button(_rows, "", _select.bind(id), true)
	b.name = id
	b.tooltip_text = "double click: edit"
	b.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
			_show.call_deferred(id))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, UITokens.SPACE_XS)
	b.add_child(box)
	var n := _users_of(id).size()
	for line: Array in [["Name", id, "used by %d" % n if n > 0 else "not used"], ["Text", effect.description, _atoms_of(effect)]]:
		var h := HBoxContainer.new()
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(h)
		var left := _ui.text(h, line[1], UITokens.TEXT_SECONDARY, UITokens.SIZE_DATA if line[0] == "Name" else UITokens.SIZE_DATA_SMALL)
		left.name = line[0]
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.clip_text = true
		_ui.text(h, line[2], UITokens.TEXT_MUTED)
	b.custom_minimum_size.y = box.get_combined_minimum_size().y + 2.0 * UITokens.SPACE_XS
	_mark(b, id == _selected)


func _mark(b: Button, on: bool) -> void:
	UITokens.style_list_item(b, on)
	(b.find_child("Name", true, false) as Label).add_theme_color_override("font_color", UITokens.ACCENT if on else UITokens.TEXT_PRIMARY)


func _select(id: String) -> void:
	_selected = id
	for b in _rows.get_children():
		if b is Button:
			_mark(b, b.name == id)
	for c in _details.get_children():
		c.free()
	var effect := ContentRegistry.get_composite(id)
	if effect == null:
		return
	_ui.text(_details, id, UITokens.TEXT_PRIMARY, UITokens.SIZE_TITLE)
	_description_field(_details, effect.description, func(t: String) -> void:
		effect.description = t
		_files.dirty[effect] = true
		_show_unsaved()
		var row := _rows.get_node_or_null(NodePath(id))
		if row != null:
			(row.find_child("Text", true, false) as Label).text = t)
	_stage.open(id)
	_stage_in(_details).custom_minimum_size.y = PREVIEW_H
	var tools := HBoxContainer.new()
	_details.add_child(tools)
	_play_tools(tools)
	_stage.play()
	var facts := VBoxContainer.new()
	_scrolled(_details, facts)
	var wrapped := func(caption: String, color: Color) -> void:
		_ui.text(facts, caption, color).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wrapped.call("ATOMS   " + (_atoms_of(effect) if not effect.layers.is_empty() else "none"), UITokens.TEXT_SECONDARY)
	var users := _users_of(id)
	wrapped.call("USED BY   %d" % users.size(), UITokens.TEXT_SECONDARY)
	for u in users.slice(0, NAMED_USERS):
		wrapped.call(u, UITokens.TEXT_MUTED)
	if users.size() > NAMED_USERS:
		wrapped.call("… %d more" % (users.size() - NAMED_USERS), UITokens.TEXT_MUTED)
		(facts.get_child(-1) as Label).tooltip_text = "\n".join(users)
		(facts.get_child(-1) as Label).mouse_filter = Control.MOUSE_FILTER_PASS
	var h := HBoxContainer.new()
	_details.add_child(h)
	_accent(_ui.button(h, "EDIT", _show.bind(id), true))
	_ui.button(h, "DUPLICATE", _ask_copy.bind(effect))
	UITokens.style_danger(_ui.button(h, "DELETE", _ask_delete.bind(id)))
	for b: Button in h.get_children():
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _description_field(parent: Control, text: String, changed: Callable) -> LineEdit:
	var edit := LineEdit.new()
	edit.name = "Description"
	edit.text = text
	edit.placeholder_text = "description (optional)"
	UITokens.style_field(edit)
	edit.text_changed.connect(func(t: String) -> void: changed.call(t.strip_edges()))
	parent.add_child(edit)
	return edit


# ─── Editor ──────────────────────────────────────────────────────────────────

func _edit_screen(effect: EffectResource, layer: int) -> void:
	var id := effect.effect_id
	var bar := _bar()
	UITokens.style_tertiary(_ui.button(bar, "<  LIBRARY", _show.bind(""), true))
	_ui.text(bar, id, UITokens.TEXT_PRIMARY, UITokens.SIZE_TITLE)
	var users := _users_of(id)
	if users.size() > 1:
		_ui.warning(bar, "shared: a save changes all %d users" % users.size())
		var note: Control = bar.get_child(-1)
		(note.get_child(0) as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
		note.tooltip_text = "\n".join(users)
		note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_space(bar)
	_ui.button(bar, "SAVE AS COPY", _ask_save_copy.bind(effect))
	_unsaved = HBoxContainer.new()
	bar.add_child(_unsaved)
	_ui.button(_unsaved, "RESET", _reset, true)
	_accent(_ui.button(_unsaved, "SAVE", _save, true))
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", UITokens.SPACE_MD)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(body)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", UITokens.SPACE_SM)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	if _stage.composite != id:
		_stage.open(id)
		_stage.loop = true
	var view := _stage_in(left)
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_roll_text = _ui.text(view, "", UITokens.TEXT_SECONDARY)
	_roll_text.position = Vector2(UITokens.SPACE_MD, UITokens.SPACE_SM)
	_show_roll()
	var tools := HBoxContainer.new()
	left.add_child(tools)
	_play_tools(tools)
	_toggle(tools, "MOVING SHOT", func() -> bool: return _stage.moving, func() -> void:
		_stage.moving = not _stage.moving
		_stage.fit()
		_stage.play()
		_show_timeline())
	var speeds: Array[Button] = []
	for speed: float in [0.25, 1.0]:
		speeds.append(_ui.button(tools, "%s×" % speed if speed < 1.0 else "1×", func() -> void:
			Engine.time_scale = speed
			for i in 2:
				UITokens.style_button(speeds[i], (i == 1) == (speed == 1.0))))
		UITokens.style_button(speeds[-1], is_equal_approx(Engine.time_scale, speed))
	_toggle(tools, "GRID", _stage.has_grid, func() -> void: _stage.set_grid(not _stage.has_grid()))
	_toggle(tools, "HOLD ROLL", _stage.is_holding, func() -> void:
		_stage.hold(not _stage.is_holding())
		_stage.play()).tooltip_text = "every play repeats the last random result"
	var layers := _box(left)
	_timeline = Timeline.new()
	var scroll := _scrolled(layers, _timeline)
	scroll.size_flags_vertical = Control.SIZE_FILL
	scroll.custom_minimum_size.y = minf(Timeline.ROW_H * (effect.layers.size() + 1), TIMELINE_MAX_H)
	if not get_tree().process_frame.is_connected(_scroll_to_layer):
		get_tree().process_frame.connect(_scroll_to_layer, CONNECT_ONE_SHOT)   # after the layout
	_ui.button(layers, "+ ADD ATOM", _ask_atom.bind(effect)).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var side := _box(body)
	(side.get_parent() as Control).custom_minimum_size.x = INSPECTOR_W
	_editor = Editor.new()
	_editor.setup(_ui, _files)
	_scrolled(side, _editor)
	_editor.reshaped.connect(func(i: int) -> void: _show(id, i), CONNECT_DEFERRED)   # it frees the editor
	_layer = clampi(layer, 0, maxi(effect.layers.size() - 1, 0))
	_show_timeline()
	_editor.show_layer(effect, _layer)
	_timeline.selected.connect(func(i: int) -> void:
		if i != _layer:
			_layer = i
			_editor.show_layer(effect, i)
			_stage.show_range(effect.layers[i]))
	_timeline.delayed.connect(func(i: int, seconds: float) -> void:
		effect.layers[i].delay = seconds
		_apply(effect)
		_editor._show_all())
	_timeline.moved.connect(func(from: int, to: int) -> void:
		var moved: CompositeLayerResource = effect.layers.pop_at(from)
		effect.layers.insert(to, moved)
		_apply(effect)
		_show.call_deferred(id, to))
	if not _stage.is_held():
		_stage.play()


func _scroll_to_layer() -> void:
	if _timeline == null:
		return
	var scroll: ScrollContainer = _timeline.get_parent()
	if Timeline.ROW_H * (_layer + 2) > scroll.size.y:
		scroll.scroll_vertical = int(Timeline.ROW_H * (_layer + 2) - scroll.size.y * 0.5)


func _show_timeline() -> void:
	if _timeline == null:
		return
	var effect := ContentRegistry.get_composite(_open)
	_timeline.show_rows(effect.layers.map(func(l: CompositeLayerResource) -> Dictionary:
		return {"name": l.atom.atom_id, "delay": l.delay, "span": Editor.span(effect, l), "fixed": Editor.is_drawn(effect, l),
				"range": 0.0 if Editor.is_drawn(effect, l) else absf(l.delay_random), "chance": 100 if Editor.is_drawn(effect, l) else l.chance}), _layer)
	_stage.show_range(effect.layers[_layer] if _layer < effect.layers.size() else null)


func _show_roll() -> void:
	if not is_instance_valid(_roll_text):
		return
	var effect := ContentRegistry.get_composite(_open)
	var random := effect != null and effect.layers.any(func(l: CompositeLayerResource) -> bool: return l.is_random())
	_roll_text.text = "roll #%d  ·  held" % _stage.roll_nr if _stage.is_holding() else "roll #%d  ·  every play is different" % _stage.roll_nr if random else ""


# ─── Dialogs ─────────────────────────────────────────────────────────────────

func _close_dialog() -> void:
	if _dialog != null:
		_dialog.queue_free()
	_dialog = null


## A box over the dimmed screen.
func _dialog_box(least: Vector2) -> VBoxContainer:
	_close_dialog()
	_dialog = Control.new()
	_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.get_parent().add_child(_dialog)
	var dim := ColorRect.new()
	dim.color = UITokens.SURFACE
	dim.modulate.a = UITokens.BUILDER_DIM_ALPHA
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialog.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialog.add_child(center)
	var box := _box(center, true)
	(box.get_parent() as Control).custom_minimum_size = least
	return box


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_close_dialog()


## `done` gets the name and the description. `text`: the present description, or null for no such field.
func _ask_name(title: String, preset: String, text: Variant, ok: String, done: Callable) -> void:
	var box := _dialog_box(Vector2(NAME_DIALOG_W, 0.0))
	_ui.text(box, title, UITokens.TEXT_PRIMARY, UITokens.SIZE_DATA)
	_ui.text(box, "name", UITokens.TEXT_MUTED)
	var field := LineEdit.new()
	field.name = "NewId"
	field.text = preset
	UITokens.style_field(field)
	box.add_child(field)
	var description: LineEdit = null
	if text != null:
		_ui.text(box, "description", UITokens.TEXT_MUTED)
		description = _description_field(box, text, func(_t: String) -> void: pass)
		description.placeholder_text = "optional"
	var note := _ui.text(box, "", UITokens.STATUS_WARNING)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var finish := func(_t := "") -> void:
		var id := field.text.strip_edges()
		note.text = Files.refusal(id)
		if note.text == "":
			done.call(id, description.text.strip_edges() if description != null else "")
	field.text_submitted.connect(finish, CONNECT_DEFERRED)
	var h := _dialog_buttons(box)
	_accent(_ui.button(h, ok, finish, true))
	field.grab_focus()
	field.select_all()


func _dialog_buttons(box: VBoxContainer) -> HBoxContainer:
	var h := HBoxContainer.new()
	box.add_child(h)
	_space(h)
	_ui.button(h, "CANCEL", _close_dialog, true)
	return h


func _ask_new() -> void:
	_ask_name("NEW COMPOSITE", "", "", "CREATE", func(id: String, text: String) -> void:
		_files.create(id).description = text
		_show(id))


func _ask_copy(from: EffectResource) -> void:
	_ask_name("DUPLICATE " + from.effect_id, from.effect_id + "_copy", from.description, "CREATE", func(id: String, text: String) -> void:
		_files.create(id, from).description = text
		EffectsService.rebuild()
		_show(id))


## The edits go to a new file; the first composite goes back to its own.
func _ask_save_copy(from: EffectResource) -> void:
	_ask_name("SAVE AS COPY", from.effect_id + "_copy", from.description, "SAVE", func(id: String, text: String) -> void:
		var copy := _files.create(id, from)
		copy.description = text
		_files.save(copy)
		_files.revert(from)
		EffectsService.rebuild()
		_show(id))


func _ask_delete(id: String) -> void:
	var box := _dialog_box(Vector2(NAME_DIALOG_W, 0.0))
	_ui.text(box, "DELETE " + id, UITokens.TEXT_PRIMARY, UITokens.SIZE_DATA)
	var users := _users_of(id)
	_ui.warning(box, "Nothing uses it." if users.is_empty()
			else "Used by %d: %s. They do not change, and lose this effect." % [users.size(), ", ".join(users)])
	_ui.text(box, "SAVE moves its folder to the trash. RESET brings it back until then.", UITokens.TEXT_MUTED).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var h := _dialog_buttons(box)
	UITokens.style_danger(_ui.button(h, "DELETE", func() -> void:
		_stage.stop()
		_files.delete(id)
		EffectsService.rebuild()
		_show(""), true))


func _ask_atom(effect: EffectResource, chosen := "glow") -> void:
	var box := _dialog_box(ATOM_DIALOG)
	var top := HBoxContainer.new()
	box.add_child(top)
	_ui.text(top, "ADD ATOM", UITokens.TEXT_PRIMARY, UITokens.SIZE_DATA).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui.icon_button(top, UITokens.ICON_CLOSE, "CLOSE", _close_dialog, true)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", UITokens.SPACE_LG)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	_scrolled(body, list).custom_minimum_size.x = ATOM_LIST_W
	for id: String in Editor.atom_ids():
		var b := _ui.button(list, id, _ask_atom.bind(effect, id), true)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		UITokens.style_list_item(b, id == chosen)
		if id == chosen:
			b.add_theme_color_override("font_color", UITokens.ACCENT)
		var short := _ui.text(b, ContentRegistry.get_atom(id).description, UITokens.TEXT_MUTED)
		short.mouse_filter = Control.MOUSE_FILTER_IGNORE
		short.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		short.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		short.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		short.offset_right = -UITokens.SPACE_SM
	var atom := ContentRegistry.get_atom(chosen)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	_ui.text(right, chosen, UITokens.TEXT_PRIMARY, UITokens.SIZE_TITLE)
	_ui.text(right, atom.description, UITokens.TEXT_SECONDARY)
	var table := GridContainer.new()
	table.columns = 2
	table.add_theme_constant_override("h_separation", UITokens.SPACE_LG)
	_scrolled(right, table)
	var layer := CompositeLayerResource.new()
	layer.atom = atom
	for caption: String in ["MEMBER", "DEFAULT"]:
		_ui.text(table, caption, UITokens.TEXT_MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var trial := EffectResource.new()   # the members that work in this composite with the new layer
	trial.layers.assign(effect.layers + [layer])
	for f: StringName in _editor.working(trial, layer):
		_ui.text(table, String(f).replace("_", " "), UITokens.TEXT_SECONDARY)
		var v: Variant = atom.get(f)
		if v is Color:
			var swatch := Control.new()
			swatch.draw.connect(func() -> void: _ui.ColorField.draw_color(swatch, Rect2(Vector2.ZERO, Vector2(UITokens.SPACE_XL * 2, swatch.size.y)), v))
			table.add_child(swatch)
		else:
			_ui.text(table, _value_text(v), UITokens.TEXT_PRIMARY)
	var add := _accent(_ui.button(right, "ADD", func() -> void:
		effect.layers.append(layer)
		_apply(effect)
		_show(_open, effect.layers.size() - 1), true))
	add.size_flags_horizontal = Control.SIZE_SHRINK_END


static func _value_text(v: Variant) -> String:
	if v == null:
		return "none"
	if v is Resource:
		return "gradient" if v is Gradient else "curve" if v is Curve else v.resource_path.get_file().get_basename() if v.resource_path.contains("/materials/") else "own"
	if v is bool:
		return "on" if v else "off"
	return str(snappedf(v, 0.0001)) if v is float else str(v)


# ─── Pictures ────────────────────────────────────────────────────────────────

func _picture(dir: String, shot: String, wait := 0.15) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("effects_lab_%s.png" % shot))
	print("[EffectsLab] saved ", shot)


func _save_shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	_select("explosion_small")
	await _picture(dir, "library", 0.1)
	_ask_new()
	await _picture(dir, "new_composite")
	_ask_delete("explosion_small")
	await _picture(dir, "delete")
	_show("explosion_medium", 1)
	await _picture(dir, "editor")
	_ask_atom(ContentRegistry.get_composite("explosion_medium"), "flame")
	await _picture(dir, "add_atom")
	_close_dialog()
	_show("death_explosion_large", 9)
	_stage.loop = false
	_stage.play()
	await _picture(dir, "random_a", 1.0)
	_stage.play()
	await _picture(dir, "random_b", 1.0)
	for b: Button in _root.find_children("*", "Button", true, false):
		if b.text == "HOLD ROLL":
			b.pressed.emit()
	for shot: String in ["held_a", "held_b"]:
		_stage.play()
		await _picture(dir, shot, 1.0)
	var debris := ContentRegistry.get_composite("explosion_medium").layers[3]
	debris.chance = 80
	debris.delay = 0.3
	debris.delay_random = 0.15
	debris.offset_random = 8.0
	debris.count_random = 4
	debris.speed_random = 5.0
	debris.spin = true
	_apply(ContentRegistry.get_composite("explosion_medium"))
	_show("explosion_medium", 3)
	await _picture(dir, "random_particles", 0.9)
	(_editor.get_parent() as ScrollContainer).scroll_vertical = 10000
	await _picture(dir, "random_motion", 0.2)
	_reset()
	_show("explosion_small")
	var layer := ContentRegistry.get_composite("explosion_small").layers[0]
	if layer.override == null:
		layer.override = EffectOverride.new()
	layer.override.set(&"color", Color(2.5, 1.6, 0.4, 1.0))
	_apply(ContentRegistry.get_composite("explosion_small"))
	_editor.build()
	await get_tree().create_timer(EDIT_S * 2.0).timeout
	for field: Button in _editor.find_children("*", "Button", true, false):
		if field is Panel_.ColorField:
			field.pressed.emit()
			break
	_stage.play()
	await _picture(dir, "color", 0.05)
	_reset()
	for id: String in ["body_plasma", "trail_ballistic", "trail_missile_exhaust", "beam_fusion", "arc_solar_flare", "body_flare"]:
		_show(id)
		_stage.play()
		await _picture(dir, "shot_" + id, 0.3 if _stage.shot().movement == "arc" else 0.9)
	get_tree().quit()
