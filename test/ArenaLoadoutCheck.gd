extends Node

## Check of the arena loadout screen flow (system-arena.md §7): no spawn before the choice, refusals, fitted
## spawn, save, load and delete. Headless, or windowed with `-- --shots <dir>` for pictures.

var _fails := 0
var _world: ArenaWorld
var _info: Dictionary = {}
var _ui: ArenaUI


func _ready() -> void:
	Session.discovery.set_process(false)
	var cfg := (load(ArenaWorld.CONFIG) as ArenaConfig).duplicate() as ArenaConfig
	cfg.loadout_file = "user://arena_loadouts_check.cfg"
	DirAccess.remove_absolute(cfg.loadout_file)
	cfg.autostart = true   # skip setup, not the loadout screen
	cfg.prematch_s = 0.0
	cfg.players_per_team = 2
	cfg.allowed_sizes = [&"S1", &"S2", &"S3", &"S4"]
	GameEventBus.match_loadouts_changed.connect(func(i: Dictionary) -> void: _info = i)
	_world = ArenaWorld.new()
	_world.config = cfg
	add_child(_world)
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = ArenaUI.new()
	layer.add_child(_ui)
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[ArenaLoadoutCheck] %s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _wait(cond: Callable, sec: float) -> bool:
	for i in int(sec * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _human() -> Dictionary:
	return _world.match_service.pilots[0]


func _run() -> void:
	_check(await _wait(func() -> bool: return not _info.is_empty(), 5.0), "loadouts sent")
	_check(_human()["ship_id"] == 0, "the player has no ship before the choice")

	var hulls := MatchService.bot_hulls(_world.config).filter(ArenaLoadout.editable)
	_check(not hulls.is_empty(), "an editable hull is allowed")
	var choice := ArenaLoadout.default_choice(hulls[0])
	var loadout: Dictionary = choice["loadout"]
	var hp: String = loadout["weapons"].keys()[0]
	loadout["weapons"].erase(hp)   # one mount empty

	var bad := choice.duplicate(true)
	bad["loadout"]["weapons"][hp] = "no_such_weapon"
	GameEventBus.request_match_spawn.emit(bad)
	_check(await _wait(func() -> bool: return _info["reason"] != "", 2.0), "a bad item is refused")
	_check(_human()["ship_id"] == 0, "refused: no ship")

	GameEventBus.request_match_loadout_save.emit("Mine", choice)
	_check(await _wait(func() -> bool: return _info["saved"].has("Mine"), 2.0), "loadout saved")
	_check(not _info["saved"]["Mine"]["loadout"]["weapons"].has(hp), "saved with the empty mount")
	var hangar: ArenaHangar = _ui.get_children().filter(func(n: Node) -> bool: return n is ArenaHangar)[0]
	hangar._choice = choice.duplicate(true)
	GameEventBus.request_match_loadout_save.emit("Kept", hangar._choice)
	await _wait(func() -> bool: return _info["saved"].has("Kept"), 2.0)
	_check(hangar.choice() == choice, "save keeps the loadout on the screen")
	await _shots()

	GameEventBus.request_match_spawn.emit(choice)
	_check(await _wait(func() -> bool: return _human()["ship_id"] != 0, 2.0), "spawn with the choice")
	await get_tree().physics_frame
	var ship := EntityRegistry.of(_world.match_service).get_entity(_human()["ship_id"]) as Ship
	_check(ship != null and ship.class_id == String(hulls[0].ship_class), "the chosen hull flies")
	var armed := 0
	for h: HardpointComponent in ship.get_hardpoints():
		if h.get_weapon() != null:
			armed += 1
	_check(armed == choice["loadout"]["weapons"].size(), "the chosen weapons are fitted (%d)" % armed)

	var hud := PilotHUD.new()
	_ui.get_parent().add_child(hud)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(hud._hull_bar._value_label.text == "100%", "HUD shows the ship")
	ship.apply_damage(1e9)
	await _wait(func() -> bool: return not is_instance_valid(ship), 2.0)
	await get_tree().process_frame
	_check(hud._hull_bar._value_label.text == "0%" and hud._vessel_name_label.text == "---",
			"HUD is clear after death")
	var screen: ArenaHangar = _ui.get_children().filter(func(n: Node) -> bool: return n is ArenaHangar)[0]
	_check(not screen.visible, "no loadout screen right after death")
	_check(await _wait(func() -> bool: return screen.visible, UITokens.ARENA_DEATH_DELAY_SEC + 1.0),
			"loadout screen after the delay")

	GameEventBus.request_match_loadout_delete.emit("Mine")
	_check(await _wait(func() -> bool: return not _info["saved"].has("Mine"), 2.0), "loadout deleted")
	DirAccess.remove_absolute(_world.config.loadout_file)
	print("[ArenaLoadoutCheck] RESULT %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _shots() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i < 0:
		return
	var hangar: ArenaHangar = _ui.get_children().filter(func(n: Node) -> bool: return n is ArenaHangar)[0]
	hangar._choice = ArenaLoadout.default_choice(MatchService.bot_hulls(_world.config).filter(ArenaLoadout.editable)[0])
	for shot: Array in [["loadout", "", ""], ["loadout_hulls", "hulls", ""], ["loadout_saved", "saved", ""], ["loadout_item", "", "weapon:"]]:
		hangar._list = shot[1]
		hangar._place = ""
		if shot[2] != "":
			hangar._place = shot[2] + String(Fit.hardpoints(ContentRegistry.get_ship(hangar.choice()["class_id"]),
					hangar.choice()["loadout"]).keys()[0])
		hangar._build()
		for f in 20:
			await get_tree().process_frame
		if shot[0] == "loadout":   # one part and one hardpoint highlighted
			var preview := hangar.find_children("*", "SubViewportContainer", true, false).filter(
					func(n: ShipPreview) -> bool: return n.interactive)[0] as ShipPreview
			preview.highlight("engine")
			preview.highlight_hardpoint(preview._mounts.keys()[0])
			for f in 5:
				await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args[i + 1], shot[0]])
