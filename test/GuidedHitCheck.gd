extends Node3D

## Headless check: a guided missile flies by force, turns to a ship beside its launch direction, hits it once and
## deals damage (system-guided_missiles.md). Prints [GuidedHitCheck] and quits.

@export var projectile_id: String = "test_missile_seeker"
@export var target_at: Vector3 = Vector3(150, 0, -800)
@export var wait_sec: float = 12.0


func _ready() -> void:
	var factory := ShipFactory.new()
	add_child(factory)
	var a := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", Vector3.ZERO, "independent",
		false, {}, "default", self)
	var b := factory.spawn_ship("axum-fighter-1", "axum_fighter_patrol", target_at, "rust_warlords",
		false, {}, "default", self)
	for s in [a, b]:
		s.set_physics_process(false)   # no AI flight: keep the geometry fixed
		for c in s.get_children():
			if c is AIController:
				c.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(0.5).timeout
	b.shield_max = 1.0e6
	b.shield_hp = 1.0e6
	var hits := []
	var bus := LocationEventBus.of(self)
	bus.projectile_impact.connect(func(_p: Vector3, _id: String, _o: int, target: Node, _n: Vector3, _v: Vector3, _s: float, _d: int) -> void:
		hits.append(target))
	var seen := [null, 0.0]   # missile, highest |Y|
	bus.missile_launched.connect(func(m: Node) -> void: seen[0] = m)
	bus.request_spawn_guided.emit(Vector3(0, 0, -30), Vector3.ZERO, 0, projectile_id, EntityRegistry.id_of(a), Vector3.FORWARD, 1.0)
	for i in int(wait_sec * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		if not is_instance_valid(seen[0]):
			break
		seen[1] = maxf(seen[1], absf((seen[0] as Node3D).global_position.y))
	var damage: float = 1.0e6 - b.shield_hp
	var ok: bool = hits == [b] and damage > 0.0 and seen[1] < 0.001
	print("[GuidedHitCheck] hits %d, damage %.1f, max |Y| %.4f -> %s" % [hits.size(), damage, seen[1], "PASS" if ok else "FAIL"])
	get_tree().quit(0 if ok else 1)
