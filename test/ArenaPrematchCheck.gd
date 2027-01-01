extends Node

## Check of the pre-match countdown (system-arena.md): no ship during it, then everybody spawns.

var _fails := 0
var _world: ArenaWorld
var _ui: ArenaUI


func _ready() -> void:
	Session.discovery.set_process(false)
	var cfg := (load(ArenaWorld.CONFIG) as ArenaConfig).duplicate() as ArenaConfig
	cfg.autostart = true
	cfg.prematch_s = 2.0
	cfg.players_per_team = 2
	_world = ArenaWorld.new()
	_world.config = cfg
	add_child(_world)
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = ArenaUI.new()
	layer.add_child(_ui)
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[ArenaPrematchCheck] %s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _wait(cond: Callable, sec: float) -> bool:
	for i in int(sec * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _flying() -> int:
	return _world.match_service.pilots.filter(func(p: Dictionary) -> bool: return p["ship_id"] != 0).size()


func _run() -> void:
	var screen: ArenaHangar = _ui.get_children().filter(func(n: Node) -> bool: return n is ArenaHangar)[0]
	_check(await _wait(func() -> bool: return screen.visible, 1.5), "loadout screen in the countdown")
	_check(_world.match_service.state == &"prematch", "state is prematch")
	GameEventBus.request_match_spawn.emit(screen.choice())
	await _wait(func() -> bool: return false, 0.2)
	_check(_flying() == 0, "no ship during the countdown")
	_check(await _wait(func() -> bool: return _flying() == 4, 4.0), "all pilots spawn after the countdown")
	_check(await _wait(func() -> bool: return not screen.visible, 1.0), "loadout screen closed")
	print("[ArenaPrematchCheck] RESULT %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)
