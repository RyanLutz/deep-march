extends Node

## Pirate behaviors, playable (system-ship_interactions.md, system-jamming.md, system-ai_commander.md §12).
## Main in test_hub; a Corsair group comes for your cargo (demand message), later a Maelstrom group lurks with
## jammers near you (unknown pips, decoys, radar bearings, JAMMED line).
##   Godot --path . res://test/BehaviorLiveTest.tscn -- --start test_hub
## Pictures: Godot --path . res://test/BehaviorLiveTest.tscn --resolution 1280x720 -- --start test_hub --shots <dir>
## Test-only: the groups are spawned near the player ship (spawn placement).

const _MAIN := preload("res://Main.tscn")

var _shots := ""
var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		_shots = args[i + 1]
		DirAccess.make_dir_recursive_absolute(_shots)
	add_child(_MAIN.instantiate())
	_run()


func _group(ship: Ship, faction: String, classes: Array, at: Vector3, doctrine: StringName) -> Array:
	var factory := ShipFactory.new()
	add_child(factory)
	var out: Array = []
	for k in classes.size():
		out.append(factory.spawn_ship(classes[k], classes[k] + "_a", at + Vector3(k * 90.0, 0, 0), faction,
			false, {}, "boarder", ship.get_parent()))
	await _sec(0.5)
	Commander.create(ship.get_parent(), faction, ContentRegistry.get_doctrine(doctrine), out)
	return out


func _run() -> void:
	while PlayerState.get_active_ship() == null:
		await get_tree().physics_frame
	await _sec(3.0)
	var ship := PlayerState.get_active_ship() as Ship
	ship.hull_max *= 20.0
	ship.hull_hp = ship.hull_max
	ship.set_cargo({"circuit_boards": 8, "iron": 10})
	var ahead := ship.get_heading()
	var offered := [false]
	GameEventBus.interaction_offered.connect(func(_s: Node, _g: int, _f: String, _id: StringName, _t: Dictionary, _x: float) -> void: offered[0] = true)
	var corsairs := await _group(ship, "corsair_fleet", ["corsair_cutter", "corsair_sloop", "corsair_skiff"], ship.position + ahead * 900.0, &"corsair_fleet")
	print("[BehaviorLive] Corsair group ahead: answer the demand with JETTISON or REFUSE.")
	var end := Time.get_ticks_msec() + 15000
	while not offered[0] and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	_expect(offered[0], "the Corsair demand message opens")
	if _shots == "":
		return
	await _sec(2.0)
	await _shot("1_cargo_demand")
	GameEventBus.request_answer_interaction.emit(ship.net_id, &"pay")
	await _sec(2.0)
	await _shot("2_demand_paid")
	for s in corsairs:
		if is_instance_valid(s):
			s.queue_free()
	await _group(ship, "maelstrom_syndicate", ["maelstrom_overclock", "maelstrom_gridrunner", "maelstrom_spark"], ship.position - ahead * 1500.0 + ship.global_transform.basis.x * 600.0, &"maelstrom_syndicate")
	end = Time.get_ticks_msec() + 10000
	while PlayerState.jam_level < 1 and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	_expect(PlayerState.jam_level >= 1, "the Maelstrom jammers jam the player ship (level %d)" % PlayerState.jam_level)
	await _sec(1.5)
	await _shot("3_jammed_pilot")
	await _key(KEY_TAB)
	await _sec(1.5)
	await _shot("4_jammed_tactical")
	print("[BehaviorLive] %s" % ("PASS" if _fail == 0 else "FAIL %d" % _fail))
	get_tree().quit(1 if _fail > 0 else 0)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		await _sec(0.1)


func _sec(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[BehaviorLive] %s: %s" % ["ok  " if ok else "FAIL", what])


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, what])
