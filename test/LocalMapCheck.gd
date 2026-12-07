extends Node3D

## Local map (system-local_map.md §8). Headless: view transform, orders per right-click target,
## boundary clamp, and the Tactical switch for the controlled ship.
## Godot --headless --path . res://test/LocalMapCheck.tscn

class StubTarget extends Node3D:
	var size_tier: String = "small"
	var nav_radius: float = 10.0   # GroupPath reads it for the move order

var _fail: int = 0
var _sent: Array = []


func _ready() -> void:
	await get_tree().physics_frame
	GameEventBus.request_tactical_move.connect(func(ids: Array, d: Vector3, _m: String) -> void: _sent.append(["move", ids, d]))
	GameEventBus.request_tactical_attack.connect(func(ids: Array, t: int, _m: String) -> void: _sent.append(["attack", ids, t]))
	GameEventBus.request_tactical_mine.connect(func(ids: Array, t: int, _m: String) -> void: _sent.append(["mine", ids, t]))
	var factory := ShipFactory.new()
	add_child(factory)
	var ship := factory.spawn_ship("axum-fighter-1", "axum_fighter_interceptor", Vector3.ZERO, "independent", true, {}, "default", self) as Ship
	await get_tree().physics_frame
	await get_tree().physics_frame
	ship.add_to_group("player_fleet")
	PlayerState.set_active_ship(ship)
	var reg := EntityRegistry.of(self)
	var enemy := _target(Vector3(2000, 0, 0), "enemies")
	var rock := _target(Vector3(-2000, 0, 0), "asteroids")
	reg.register(enemy, &"ship")
	reg.register(rock, &"asteroid")

	var map := LocalMapView.new()
	add_child(map)
	map.size = Vector2(800, 600)
	map.open(10000.0)
	var id := EntityRegistry.id_of(ship)
	_expect(map.selected() == [id], "open selects the own ship")

	map.zoom_at(Vector2(100, 100), 0.5)
	map.pan(Vector2(30, -20))
	var p := Vector3(1234, 0, -567)
	_expect(map.view_to_world(map.world_to_view(p)).distance_to(p) < 0.1, "world / view round trip after zoom and pan")
	var under := map.view_to_world(Vector2(100, 100))
	map.zoom_at(Vector2(100, 100), 1.25)
	_expect(map.view_to_world(Vector2(100, 100)).distance_to(under) < 0.1, "zoom keeps the point under the cursor")

	map.open(10000.0)
	PlayerState.request_mode("pilot")
	map.right_click(map.world_to_view(Vector3(0, 0, 1500)))
	_expect(_sent.size() == 1 and _sent[0][0] == "move" and _sent[0][1] == [id], "empty space: move order")
	_expect(PlayerState.game_mode == "tactical", "an order for the controlled ship switches to Tactical")
	_sent.clear()
	map.right_click(map.world_to_view(enemy.position))
	_expect(_sent == [["attack", [id], EntityRegistry.id_of(enemy)]], "hostile: attack order")
	_sent.clear()
	map.right_click(map.world_to_view(rock.position))
	_expect(_sent == [["mine", [id], EntityRegistry.id_of(rock)]], "asteroid: mine order")
	_sent.clear()
	map.right_click(map.world_to_view(Vector3(0, 0, 50000)))
	_expect(_sent.size() == 1 and absf((_sent[0][2] as Vector3).length() - 10000.0) < 0.1, "move point clamped to the boundary")
	_sent.clear()
	map.left_click(map.world_to_view(Vector3(0, 0, 3000)), false)
	map.right_click(map.world_to_view(Vector3(0, 0, 1500)))
	_expect(_sent.is_empty(), "no selection: no order")
	map.box_select(Rect2(Vector2.ZERO, map.size), false)
	_expect(map.selected() == [id], "box select takes own ships only")

	print("[LocalMapCheck] %s" % ("PASS" if _fail == 0 else "FAIL (%d)" % _fail))
	get_tree().quit(_fail)


func _target(at: Vector3, group: String) -> StubTarget:
	var n := StubTarget.new()
	n.position = at
	n.add_to_group(group)
	add_child(n)
	return n


func _expect(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fail += 1
