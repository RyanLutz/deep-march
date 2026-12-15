extends Node

## Station view UI (system-docking.md §12.3). Headless: builds a real generated trade hub, feeds
## dock_state_changed events and checks the directory, outlines, picking, module window, tabs, INFO,
## overview request, UNDOCK, and the camera fit math (system-camera.md §Station View).
## Godot --headless --path . res://test/StationScreenCheck.tscn

var _fail: int = 0


static func build_station(parent: Node3D, role_id: StringName, key: String, seed_value: int = 7) -> Station:
	var mods: Array[StationModuleDefinition] = []
	for m in ContentRegistry.station_modules.values():
		mods.append(m)
	mods.sort_custom(func(a: StationModuleDefinition, b: StationModuleDefinition) -> bool: return String(a.id) < String(b.id))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var gen: Dictionary = StationGenerator.generate_station(rng, ContentRegistry.station_roles[role_id], &"independent",
			ContentRegistry.get_station_config(), mods)
	var st := Station.build(parent, gen["definition"], Vector3(500.0, 0.0, -200.0))
	st.station_key = key
	st.role = role_id
	return st


func _ready() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var st := build_station(holder, &"trade_hub", "test#1")
	var screen := StationScreen.new()
	add_child(screen)
	await get_tree().process_frame
	var sent: Array = []
	var toggles: Array = []
	var rects: Array = []
	GameEventBus.request_undock.connect(func(ids: Array) -> void: sent.append(ids))
	GameEventBus.station_window_toggled.connect(func(open: bool) -> void: toggles.append(open))
	GameEventBus.station_overview_requested.connect(func(r: Rect2) -> void: rects.append(r))
	var docked := {"controlled": true, "station_key": "test#1", "station_name": "Alpha", "role": "trade_hub",
			"services": st.services(ContentRegistry.get_station_config().service_functions), "fleet_docked": 2, "waiting": false}
	var sf: Array = ContentRegistry.get_station_config().service_functions

	_expect(not screen.is_open(), "closed at start")
	GameEventBus.dock_state_changed.emit(1, &"docked", {"controlled": false, "services": []})
	_expect(not screen.is_open(), "escort event ignored")
	GameEventBus.dock_state_changed.emit(1, &"approaching", {"controlled": true})
	_expect(not screen.is_open(), "approaching: closed")

	GameEventBus.dock_state_changed.emit(1, &"docked", docked)
	_expect(screen.is_open() and not screen.window_open() and screen._column.visible, "docked: overview, no window")

	# Directory: exactly the clickable modules, in module order.
	var want: Array[int] = []
	for i in st.layout.modules.size():
		if StationScreen.is_clickable(st.layout.modules[i]["def"], sf):
			want.append(i)
	_expect(screen.directory_modules() == want and not want.is_empty(), "directory = clickable modules (%s)" % [want])
	var texts := screen.directory_texts()
	_expect(texts.any(func(t: String) -> bool: return t.begins_with("MARKET HUB")), "directory lists the market hub (%s)" % [texts])
	var names: Array = screen._names.values()
	var unique := {}
	for n in names:
		unique[n] = true
	_expect(unique.size() == names.size(), "directory names are unique (suffix 2, 3)")
	var core := -1
	for i in st.layout.modules.size():
		if st.layout.modules[i]["def"].role == "core":
			core = i
	_expect(core >= 0 and not want.has(core), "core (command only) is not clickable")

	# Outlines: clickable modules have the overlay, others do not.
	var outlined := screen._meshes(want[0]).all(func(m: MeshInstance3D) -> bool: return m.material_overlay != null)
	screen._station = st
	var core_bare := screen._meshes(core).all(func(m: MeshInstance3D) -> bool: return m.material_overlay == null)
	_expect(outlined and core_bare, "outline overlay on clickable modules only")

	# Picking: the centre of a module's first cell maps back to it.
	var unit: float = ContentRegistry.get_station_config().grid_unit
	var ok_pick := true
	for i in want:
		var m: Dictionary = st.layout.modules[i]
		var c: Vector3i = StationLayout.placed_cells(m["def"], m["cell"], m["rotation"])[0]
		var world := st.to_global(Vector3((c.x + 0.5) * unit, 0.0, (c.z + 0.5) * unit))
		if st.module_at(world) != i:
			ok_pick = false
	_expect(ok_pick, "module_at: a cell centre picks its module")
	_expect(st.module_at(st.nav_center() + Vector3(st.nav_radius * 3.0, 0.0, 0.0)) == -1, "module_at: outside the station is -1")

	# Hover outline level.
	screen._set_hover(want[0])
	_expect(screen.hovered_module() == want[0], "hover set")
	screen._set_hover(-1)

	# Module window.
	screen.open_service(&"market")
	var market_i := screen.open_module_index()
	_expect(screen.window_open() and screen.current_tab() == &"market" and screen.content_lines().is_empty(), "open_service market: window, MARKET tab")
	_expect(screen.tabs()[0] == &"info" and screen.tabs().has(&"market") and not screen.tabs().has(&"landing"), "tabs: INFO + services, no landing (%s)" % [screen.tabs()])
	_expect(toggles == [true], "window open: station_window_toggled(true)")
	screen.select_tab(&"info")
	var lines := screen.content_lines()
	_expect(lines == StationScreen.info_lines(st.layout.modules[market_i]["def"], true) and lines.has(UITokens.STATION_INFO_PERSONNEL), "INFO lines (%s)" % [lines])
	screen.select_tab(&"nothing")
	_expect(screen.current_tab() == &"info", "unknown tab ignored")
	screen.close_module()
	_expect(not screen.window_open() and toggles == [true, false], "BACK closes: station_window_toggled(false)")

	# INFO of a module with production lines.
	var prod_def: StationModuleDefinition = null
	for d in ContentRegistry.station_modules.values():
		if not (d as StationModuleDefinition).production.is_empty():
			prod_def = d
			break
	var pl := StationScreen.info_lines(prod_def, false)
	_expect(pl.has(UITokens.STATION_INFO_PRODUCTION) and pl[1] == UITokens.STATION_INFO_CONDITION % UITokens.STATION_INFO_NOT_WORKING and pl.size() >= 5, "INFO with production lines (%s)" % [pl])

	# Overview request: a rect right of the column.
	screen.request_overview()
	_expect(rects.size() == 1 and (rects[0] as Rect2).position.x > 0.0, "OVERVIEW sends station_overview_requested (%s)" % [rects])

	screen._undock.pressed.emit()
	_expect(sent == [[]], "UNDOCK button sends request_undock([])")

	GameEventBus.dock_state_changed.emit(1, &"undocking", {"controlled": true})
	_expect(not screen.is_open() and not screen._column.visible, "undocking: closed")
	screen._station = st
	_expect(screen._meshes(want[0]).all(func(m: MeshInstance3D) -> bool: return m.material_overlay == null), "undocking: outlines removed")
	screen._station = null

	# Camera math (system-camera.md §Station View).
	var screen_px := Vector2(1920.0, 1080.0)
	var t := tan(deg_to_rad(30.0))
	var fit := GameCamera.overview_fit(Vector3.ZERO, 100.0, Rect2(Vector2.ZERO, screen_px), screen_px, 60.0)
	_expect(is_equal_approx(fit["height"], 100.0 / t) and (fit["look"] as Vector3).is_equal_approx(Vector3.ZERO), "overview fit: full screen (%s)" % [fit])
	var half := GameCamera.overview_fit(Vector3(10.0, 0.0, 20.0), 100.0, Rect2(960.0, 0.0, 960.0, 1080.0), screen_px, 60.0)
	var h: float = half["height"]
	var w := 2.0 * h * t * screen_px.x / screen_px.y
	_expect(is_equal_approx(h, 100.0 / (0.5 * (screen_px.x / screen_px.y) * t)), "overview fit: right half sets the height by width (%.1f)" % h)
	_expect((half["look"] as Vector3).is_equal_approx(Vector3(10.0 - 0.25 * w, 0.0, 20.0)), "overview fit: station centred in the right half (%s)" % [half["look"]])
	_expect(GameCamera.clamp_look(Vector3(500.0, 0.0, 0.0), Vector3.ZERO, 200.0).is_equal_approx(Vector3(200.0, 0.0, 0.0)), "pan limit clamps the look point")

	print("[StationScreenCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[StationScreenCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
