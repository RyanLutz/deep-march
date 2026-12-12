extends Node3D

## Ship.set_cargo (system-economy.md §4.7): mass and inertia only, no motion write. Headless.
## Godot --headless --path . res://test/CargoMassCheck.tscn

var _fail: int = 0


func _ready() -> void:
	var factory := ShipFactory.new()
	add_child(factory)
	var ship := factory.spawn_ship("axum-fighter-1", "axum_fighter_interceptor", Vector3(100, 0, 50), "independent",
			true, {}, "default", self) as Ship
	await get_tree().physics_frame
	await get_tree().physics_frame
	var def := ContentRegistry.get_ship("axum-fighter-1")
	_expect(is_equal_approx(ship.cargo_volume, float(def.base_stats.get("cargo_volume", -1.0))) and ship.cargo_volume == 20.0, "hold of the fighter is 20 vu from base_stats (%s)" % ship.cargo_volume)
	var corv := factory.stats_of("corvette_patrol", "corvette_patrol_standard")
	_expect(float(corv.get("cargo_volume", 0.0)) > ship.cargo_volume, "the corvette has the bigger hold (%s)" % corv.get("cargo_volume"))
	var mass0 := ship.mass
	var inertia0 := ship.inertia
	var pos0 := ship.global_position
	var vel0 := ship.linear_velocity
	var rot0 := ship.rotation
	var acc0 := ship.thruster_force / ship.mass
	ship.set_cargo({"iron_ore": 4, "circuit_boards": 5})   # 4 x 3.0 + 5 x 0.4 = 14
	_expect(is_equal_approx(ship.mass, mass0 + 14.0), "mass grows by the cargo mass (%.1f -> %.1f)" % [mass0, ship.mass])
	var g := ship.mass / mass0
	_expect(ship.inertia.is_equal_approx(inertia0 * g), "inertia scales with the mass")
	_expect(ship.thruster_force / ship.mass < acc0, "same thrust, lower acceleration")
	_expect(ship.global_position == pos0 and ship.linear_velocity == vel0 and ship.rotation == rot0, "no position, velocity or rotation write")
	ship.set_cargo({"iron_ore": 12})
	_expect(is_equal_approx(ship.mass, mass0 + 36.0), "a new cargo replaces the old one (not added)")
	ship.set_cargo({})
	_expect(is_equal_approx(ship.mass, mass0) and ship.inertia.is_equal_approx(inertia0), "empty hold: stats mass and inertia again")
	ship.set_cargo({"iron_ore": 1})
	var copy := ship.cargo
	_expect(copy == {"iron_ore": 1}, "cargo is readable")
	# A rebuilt ship keeps its hold (transfer record key; a record with no key means an empty hold).
	var rec := ShipTransfer.capture(ship, ship)
	_expect(rec["cargo"] == {"iron_ore": 1}, "the transfer record keeps the cargo")
	var again := ShipTransfer.rebuild(factory, _without_node(rec), self, Vector3(0, 0, 500), 0.0, Vector3.ZERO)
	_expect(again != null and again.cargo == {"iron_ore": 1} and is_equal_approx(again.mass, mass0 + 3.0), "rebuild restores cargo and mass")
	var old_rec := _without_node(rec)
	old_rec.erase("cargo")
	var empty := ShipTransfer.rebuild(factory, old_rec, self, Vector3(0, 0, 900), 0.0, Vector3.ZERO)
	_expect(empty != null and empty.cargo.is_empty() and is_equal_approx(empty.mass, mass0), "a record with no cargo key means an empty hold")
	print("[CargoMassCheck] RESULT %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _without_node(r: Dictionary) -> Dictionary:
	var c := r.duplicate()
	c.erase("node")
	c["net_id"] = 0
	return c


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[CargoMassCheck] %s: %s" % ["ok  " if ok else "FAIL", what])
