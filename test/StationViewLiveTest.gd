extends Node

## Live station view test (system-docking.md §12.3, system-camera.md §Station View): Main.tscn, the
## player ship docks at the nearest station, then the real input path is used: hover a module (mouse
## warp), F overview, click a module (window INFO), MARKET tab, Esc back, WASD pan, G undock.
## Logs the camera pose and screen state and saves screenshots. Not headless (needs a renderer).
## Godot --path . res://test/StationViewLiveTest.tscn --resolution 1920x1080 -- [--shots <dir>]

const _MAIN := preload("res://Main.tscn")

var _t := 0.0
var _sent := false
var _docked_t := -1.0
var _step := 0
var _shots := "user://station_view_live"
var _screen: StationScreen
var _target := -1   # module to hover and click (the market hub if any)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
	DirAccess.make_dir_recursive_absolute(_shots)
	SiteGenerator.set_start_mode("authored")   # sol_start stays the authored test start
	TestFleet.add_escorts()
	add_child(_MAIN.instantiate())
	GameEventBus.dock_state_changed.connect(func(_id: int, state: StringName, info: Dictionary) -> void:
		if info.get("controlled", false):
			print("[StationViewLive] t %.1f dock state %s" % [_t, state])
			if state == &"docked" and _docked_t < 0.0:
				_docked_t = _t)


func _process(delta: float) -> void:
	_t += delta
	if not _sent and _t > 3.0:
		var ship := PlayerState.get_active_ship()
		if ship != null:
			_sent = true
			var key := DockPanel.nearest_station_key(ship.global_position, EntityRegistry.of(ship).query(&"station"))
			print("[StationViewLive] dock request '%s'" % key)
			GameEventBus.request_dock.emit(key)
	if _t > 180.0:
		print("[StationViewLive] TIMEOUT step %d" % _step)
		get_tree().quit(1)
	if _docked_t < 0.0:
		return
	var since := _t - _docked_t
	match _step:
		0:
			if since > 0.4:
				_step = 1
				_find_screen()
				_report("blending")
				_shot("0_blend")
		1:
			if since > 2.5:
				_step = 2
				_report("docked")
				_shot("1_docked")
				_pick_target(true)
				_warp_to_target()
		2:
			if since > 3.5:
				_step = 3
				_report("hover")
				var lbl: Label = _screen._hover_label
				var lv: Array = []
				if _target >= 0:
					for m in _screen._meshes(_target):
						lv.append(m.get_instance_shader_parameter(&"level"))
				print("[StationViewLive] hover detail: label visible %s in tree %s text '%s' pos %s; target levels %s" % [
					lbl.visible, lbl.is_visible_in_tree(), lbl.text, lbl.position, lv])
				_shot("2_hover")
				_action(&"station_overview")
		3:
			if since > 6.5:
				_step = 4
				_report("overview")
				var c3 := get_viewport().get_camera_3d()
				var look := Vector3(c3.global_position.x, 0.0, c3.global_position.z)
				print("[StationViewLive] units: visible rect %s window %s scale %s unproject(look) %s col rect %s" % [
					get_viewport().get_visible_rect(), get_window().size, get_tree().root.content_scale_factor,
					c3.unproject_position(look), _screen._column.get_global_rect()])
				_pick_target()
				_shot("3_overview")
				_warp_to_target()
		4:
			if since > 7.0:
				_step = 5
				var click := InputEventMouseButton.new()
				click.button_index = MOUSE_BUTTON_LEFT
				click.pressed = true
				# parse_input_event takes window pixels; the viewport is scaled by UITokens.UI_SCALE.
				click.position = get_viewport().get_mouse_position() * get_tree().root.content_scale_factor
				click.global_position = click.position
				Input.parse_input_event(click)
				var up := click.duplicate()
				up.pressed = false
				Input.parse_input_event(up)
		5:
			if since > 8.5:
				_step = 6
				_report("window")
				_shot("4_window_info")
				if _screen != null and _screen.tabs().has(&"market"):
					_screen.select_tab(&"market")
		6:
			if since > 10.0:
				_step = 7
				_report("market")
				_shot("5_market")
				_action(&"ui_cancel")
		7:
			if since > 10.5:
				_step = 8
				_report("back")
				Input.action_press(&"move_right")
		8:
			if since > 11.5:
				_step = 9
				Input.action_release(&"move_right")
		9:
			if since > 12.5:
				_step = 10
				_report("panned")
				_shot("6_panned")
				_action(&"dock")
		10:
			if since > 17.0:
				_step = 11
				_report("undocked")
				_shot("7_undocked")
				print("[StationViewLive] DONE")
				get_tree().quit(0)


func _find_screen() -> void:
	var found := get_tree().root.find_children("*", "StationScreen", true, false)
	_screen = found[0] as StationScreen if not found.is_empty() else null


## The market hub, or (near = true) the on-screen clickable module nearest the screen centre.
func _pick_target(near: bool = false) -> void:
	_target = -1
	if _screen == null or _screen._station == null:
		return
	var mods := _screen.directory_modules()
	var rect := get_viewport().get_visible_rect()
	var cam := get_viewport().get_camera_3d()
	var best := INF
	for i in mods:
		if near:
			var p := cam.unproject_position(_module_centre(i))
			var d := p.distance_to(rect.get_center())
			if rect.grow(-40.0).has_point(p) and p.x > _screen._column.get_global_rect().end.x and d < best:
				best = d
				_target = i
		elif (_screen._station.layout.modules[i]["def"] as StationModuleDefinition).functions.has(&"market"):
			_target = i


## Centre of a module's footprint (world, y = 0).
func _module_centre(i: int) -> Vector3:
	var st := _screen._station
	var m: Dictionary = st.layout.modules[i]
	var unit: float = ContentRegistry.get_station_config().grid_unit
	var sum := Vector3.ZERO
	var cells := StationLayout.placed_cells(m["def"], m["cell"], m["rotation"])
	for c in cells:
		sum += Vector3(c.x + 0.5, 0.0, c.z + 0.5) * unit
	return st.to_global(sum / cells.size())


func _warp_to_target() -> void:
	if _target < 0:
		print("[StationViewLive] no target module")
		return
	var cam := get_viewport().get_camera_3d()
	var p := cam.unproject_position(_module_centre(_target))
	get_viewport().warp_mouse(p)
	print("[StationViewLive] mouse to module %d (%s) at %s; viewport mouse now %s" % [_target, _screen._names.get(_target, "?"), p, get_viewport().get_mouse_position()])


func _action(name: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = name
	up.pressed = false
	Input.parse_input_event(up)


func _report(what: String) -> void:
	var cam := get_viewport().get_camera_3d()
	if _screen == null:
		print("[StationViewLive] %s: no StationScreen" % what)
		return
	print("[StationViewLive] %s: mouse %s open %s window %s module %d hover %d tab %s tabs %s mode %s cam pos %s rot %s header '%s'" % [
		what, get_viewport().get_mouse_position(), _screen.is_open(), _screen.window_open(), _screen.open_module_index(), _screen.hovered_module(),
		_screen.current_tab(), _screen.tabs(), PlayerState.game_mode,
		cam.global_position.snapped(Vector3.ONE * 0.1), cam.rotation_degrees.snapped(Vector3.ONE * 0.1), _screen.header_text()])


func _shot(name: String) -> void:
	var path := "%s/%s.png" % [_shots, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("[StationViewLive] shot %s" % path)
