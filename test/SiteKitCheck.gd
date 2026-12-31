extends Node3D

## Site kits (system-sites_kits.md). Headless: every part that the site and flotsam data can name exists and has a
## hull; wreck rolls repeat and vary; assemblies are the same on two builds; the gate hole is open.
## Windowed with `-- --shots <abs dir>`: one picture per look from the game camera angle, then quits.
## Godot --headless --path . res://test/SiteKitCheck.tscn

var _fail := 0


func _ready() -> void:
	var looks := {}   # name -> look
	for src: Array in [["", ContentRegistry.sites], ["flotsam_", ContentRegistry.flotsam]]:
		for id: String in src[1]:
			var res: Resource = src[1][id]
			var ent: Dictionary = (res as FlotsamDefinition).entity if res is FlotsamDefinition else (res as SiteDefinition).params.get("entity", {})
			if String(ent.get("shape", "")) in ["kit", "rift"]:
				looks[src[0] + id] = ent
	_expect(looks.size() >= 14, "%d sites and flotsam use kits" % looks.size())
	for id: String in looks:
		_names(id, looks[id])
	var roll: Dictionary = looks["derelict_ship"]["kit_roll"]
	var seen := {}
	var same := true
	for i in 200:
		var a := SiteKit.roll(roll, i)
		same = same and a == SiteKit.roll(roll, i) and a.size() >= 1
		seen[str(a)] = true
	_expect(same, "wreck rolls repeat, none is empty")
	_expect(seen.size() > 30, "wreck rolls vary (%d of 200)" % seen.size())
	var a1 := _build(looks["derelict_ship"], 7)
	var a2 := _build(looks["derelict_ship"], 7)
	_expect(_sig(a1) == _sig(a2) and a1.nav_radius > 10.0, "the same seed gives the same wreck (radius %.1f m)" % a1.nav_radius)
	var gate := _build(looks["jump_gate_structure"], 0)
	var clear := INF
	for c in gate.find_children("*", "CollisionShape3D", true, false):
		for p in ((c as CollisionShape3D).shape as ConvexPolygonShape3D).points:
			clear = minf(clear, Vector2(p.x, p.y).length())
	_expect(clear > 220.0 and gate.nav_radius == 0.0, "gate hole is open to %.0f m" % clear)
	var args := OS.get_cmdline_user_args()
	var s := args.find("--shots")
	if s >= 0:
		for b in [a1, a2, gate]:
			b.free()
		await _shots(looks, args[s + 1])
	print("[SiteKitCheck] RESULT %s (%d failed)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit(_fail)


func _names(id: String, ent: Dictionary) -> void:
	var names: Array = []
	for set_: Array in ent.get("kit_sets", []):
		names.append_array(set_)
	var r: Dictionary = ent.get("kit_roll", {})
	for f in ["fore", "mid", "aft"]:
		names.append_array(r.get(f, []))
	names.append_array((ent.get("kit_ring", {}) as Dictionary).get("segments", []))
	for n: Variant in names:
		var kit: String = (n as Dictionary).get("kit", ent.get("kit", "")) if n is Dictionary else String(ent.get("kit", ""))
		var part: String = String((n as Dictionary)["part"]) if n is Dictionary else String(n)
		var p: Dictionary = SiteKit.parts_of(kit).get(part, {})
		if p.is_empty() or (p["hull"] as PackedVector3Array).size() < 4:
			_expect(false, "%s: part %s of %s has a mesh and a hull" % [id, part, kit])
		elif not kit.begins_with("res://") and (p["meshes"][0][0] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR] == null:
			_expect(false, "%s: part %s of %s has its colour codes" % [id, part, kit])
	if not r.is_empty():
		for n: String in r["mid"]:
			var p: Dictionary = SiteKit.parts_of(String(ent["kit"]))[n]
			_expect((p["fore"] as Vector3).z < -5.0 and (p["aft"] as Vector3).z > 5.0, "%s: %s has both mounts" % [id, n])


func _build(ent: Dictionary, seed_: int) -> SiteBody:
	var look := ent.duplicate(true)
	look["static"] = true
	look["label"] = false
	LocationSpawner.kit_parts(look, seed_, seed_, "rust_warlords")
	return LocationSpawner.spawn_asteroid(self, Vector3.ZERO, "medium", ResourceLoader.load("res://data/world_config.tres"), 0, look) as SiteBody


func _sig(b: SiteBody) -> String:
	return var_to_str(b.get_node("Kit").get_children().map(func(m: Node) -> Transform3D: return (m as Node3D).transform))


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
	print("[SiteKitCheck] %s %s" % ["ok  " if ok else "FAIL", what])


func _shots(looks: Dictionary, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.008, 0.01, 0.016)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.35, 0.42, 0.55)
	env.environment.ambient_light_energy = 0.35
	env.environment.glow_enabled = true
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 40, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 3000.0
	add_child(sun)
	var cam := Camera3D.new()
	cam.far = 20000.0
	cam.fov = 40.0
	add_child(cam)
	cam.current = true
	for id: String in looks:
		var ent: Dictionary = looks[id]
		var n := 4 if ent.has("kit_roll") else maxi(1, (ent.get("kit_sets", []) as Array).size())
		var bodies: Array = []
		var span := 0.0
		for i in n:
			var b := _build(ent, i + 3 if ent.has("kit_roll") else i)
			bodies.append(b)
			span = maxf(span, b.nav_radius if b.nav_radius > 0.0 else 150.0 if ent.has("length_m") else 330.0)
		var cols := ceili(sqrt(float(n)))
		var rows := ceili(float(n) / cols)
		for i in n:
			(bodies[i] as Node3D).position = Vector3((i % cols - (cols - 1) * 0.5) * span * 1.7, 0, (i / cols - (rows - 1) * 0.5) * span * 1.7)
			(bodies[i] as Node3D).rotation.y = -0.9 if ent.has("kit_ring") else 0.0 if ent.has("length_m") else -0.7 + i * 0.5
		var h := span * (1.0 + 0.85 * (cols - 1)) * 2.2
		cam.look_at_from_position(Vector3(0, h, h * 0.65), Vector3.ZERO)
		await get_tree().create_timer(0.6 if not ent.has("length_m") else 3.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, id])
		for b in bodies:
			b.free()
