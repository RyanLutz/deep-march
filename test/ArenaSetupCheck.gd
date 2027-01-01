extends Node

## Check of the arena setup flow (system-arena.md §14.4): setup, refusals, presets, start, back to setup.
## Headless, or windowed with `-- --shots <dir>` for pictures of the two setup screens and the preset list.

var _fails := 0
var _world: ArenaWorld
var _info: Dictionary = {}


func _ready() -> void:
	Session.discovery.set_process(false)
	var cfg := (load(ArenaWorld.CONFIG) as ArenaConfig).duplicate() as ArenaConfig
	cfg.prematch_s = 0.0
	cfg.preset_file = "user://arena_presets_check.cfg"
	DirAccess.remove_absolute(cfg.preset_file)
	GameEventBus.match_state_changed.connect(func(i: Dictionary) -> void: _info = i)
	_world = ArenaWorld.new()
	_world.config = cfg
	add_child(_world)
	var layer := CanvasLayer.new()
	add_child(layer)
	var ui := ArenaUI.new()
	ui.name = "UI"
	layer.add_child(ui)
	_run.call_deferred(ui)


func _check(ok: bool, what: String) -> void:
	print("[ArenaSetupCheck] %s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _wait(cond: Callable, sec: float) -> bool:
	for i in int(sec * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _state() -> String:
	return String(_info.get("state", ""))


func _run(ui: ArenaUI) -> void:
	_check(await _wait(func() -> bool: return _state() == "setup", 5.0), "opens on the setup screen")
	_check(_world.match_service.pilots.is_empty(), "no ships during setup")
	await _shots(ui)

	var setup: Dictionary = _info["setup"].duplicate(true)
	setup.merge({"mode": "death_match", "players_total": 500, "duration_s": 5.0, "friendly_fire": false}, true)
	GameEventBus.request_match_preset_save.emit("Duel", setup)
	_check(await _wait(func() -> bool: return _info["presets"].has("Duel"), 2.0), "preset saved")
	var saved: Dictionary = _info["presets"]["Duel"]
	_check(saved["players_total"] == 32 and saved["duration_s"] == 60.0, "preset numbers are clamped")

	var bad := setup.duplicate(true)
	bad["allowed_sizes"] = [&"S7"]
	GameEventBus.request_match_start.emit(bad)
	_check(await _wait(func() -> bool: return _info["error"] != "", 2.0) and _state() == "setup", "start refused: no armed hull")
	bad = setup.duplicate(true)
	bad["arena"] = "nowhere"
	GameEventBus.request_match_start.emit(bad)
	_check(await _wait(func() -> bool: return _info["error"] == "unknown arena", 2.0), "start refused: unknown arena")

	GameEventBus.request_match_preset_delete.emit("Duel")
	_check(await _wait(func() -> bool: return _info["presets"].is_empty(), 2.0), "preset deleted")

	setup["players_total"] = 4
	GameEventBus.request_match_start.emit(setup)
	_check(await _wait(func() -> bool: return _state() == "active", 5.0), "match starts from setup")
	var m := _world.match_service
	_check(m.pilots.size() == 4 and m.mode.teams == 0 and not m.cfg.friendly_fire and m.time_left > 50.0,
			"the setup is used")
	GameEventBus.request_match_spawn.emit({})
	_check(await _wait(func() -> bool: return PlayerState.get_active_ship() != null, 3.0), "human has a ship")
	GameEventBus.request_match_setup.emit()
	_check(_state() == "active", "no setup during a match")
	m.time_left = 0.5
	_check(await _wait(func() -> bool: return _state() == "score", 3.0), "match ends")
	GameEventBus.request_match_setup.emit()
	_check(await _wait(func() -> bool: return _state() == "setup", 5.0), "score screen goes back to setup")
	_check(_info["setup"]["mode"] == "death_match", "setup keeps the last match")

	DirAccess.remove_absolute("user://arena_presets_check.cfg")
	print("[ArenaSetupCheck] RESULT %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _shots(ui: ArenaUI) -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i < 0:
		return
	var screen: ArenaSetup = ui._setup
	for shot: Array in [["setup", false, false], ["advanced", true, false], ["presets", false, true]]:
		screen._advanced = shot[1]
		screen._loading = shot[2]
		screen._build()
		for f in 10:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args[i + 1], shot[0]])
		if shot[0] == "advanced":   # the columns below the fold
			var scroll: ScrollContainer = null
			for c in screen.get_child(screen.get_child_count() - 1).get_children():
				if c is ScrollContainer:
					scroll = c
			scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
			for f in 10:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(args[i + 1] + "/advanced_bottom.png")
	screen._show_advanced(false)
