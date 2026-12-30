extends Node3D
## Test of the plot method: the game's kit join puts each nozzle set, side part, cab and nose part on the test hull's plots.
## Run: Godot --path . res://test/HullPlotCheck.tscn -- --shots <dir>

const DIR := "res://assets/blender/shipgen/hulltest/"

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[-1]
	get_window().size = Vector2i(800, 600)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.12, 0.13, 0.16)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.35
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 25, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	add_child(cam)
	var factory: Node = load("res://gameplay/entities/ShipFactory.gd").new()
	var failed := false
	for id: String in ["A", "B", "C", "D"]:
		var ship := Node3D.new()
		add_child(ship)
		for file: String in ["hull_test.glb", "nozzles.glb", "sides.glb", "cabs.glb", "nose.glb"]:
			ship.add_child(_load(file))
		var parts := {"hull": "Hull", "engine": "Nozzle_" + id, "side_l": "Side_%s_l" % id, "side_r": "Side_%s_r" % id,
				"cab": "Cab_" + id, "nose": "Nose_" + id}
		for mi: Node in ship.find_children("Nozzle_*", "MeshInstance3D", true, false) + ship.find_children("Side_*", "MeshInstance3D", true, false) \
				+ ship.find_children("Cab_*", "MeshInstance3D", true, false) \
				+ ship.find_children("Nose_*", "MeshInstance3D", true, false):
			if not String(mi.name) in parts.values():
				mi.free()
		var offsets: Dictionary = factory._kit_positions(ship, {"parts": parts, "joins": [
			["engine", "hull", "Mount_skirt", "Mount_skirt"],
			["cab", "hull", "Mount_cab", "Mount_cab"],
			["nose", "hull", "Mount_nose", "Mount_nose"],
			["side_l", "hull", "Mount_side_l", "Mount_side_l"],
			["side_r", "hull", "Mount_side_r", "Mount_side_r"]]})
		if offsets.is_empty():
			push_error("join failed for set " + id)
			failed = true
		for category: String in offsets:
			if category == "hull":
				continue
			var part := ship.find_child(parts[category], true, false) as MeshInstance3D
			part.position = offsets[category]
			var points: Array = factory._find_engine_points(part.mesh)
			# an engine point looks out of the nozzle, which is aft (+Z)
			var want: int = {"A": 1, "B": 2, "C": 4, "D": 5}[id] if category == "engine" else 0
			if offsets[category] == Vector3.ZERO or points.size() != want \
					or points.any(func(p: Transform3D) -> bool: return -p.basis.z.z < 0.99):
				push_error("set %s: %s is wrong (%d engine points)" % [id, category, points.size()])
				failed = true
			print("set %s %s at %s, %d engine points" % [id, category, offsets[category], points.size()])
		var guns: Array = factory._discover_hardpoints(ship)
		var ids := guns.map(func(h: Node3D) -> String: return factory._parse_hardpoint_name(h.name)["id"])
		ids.sort()
		# set D carries two fixed hardpoints on the nose and one a side, and all look forward (-Z)
		if ids != (["nose_l", "nose_r", "side_l", "side_r"] if id == "D" else []) \
				or guns.any(func(h: Node3D) -> bool: return -h.global_basis.z.z > -0.99):
			push_error("set %s: hardpoints are wrong %s" % [id, ids])
			failed = true
		for h: Node3D in guns:
			print("hardpoint %s at %s" % [h.name, h.global_position])
		_style(ship)
		for view: Array in [["angle", Vector3(-0.8, 0.75, -1.0), 27.0, Vector3.UP], ["top", Vector3.UP, 30.0, Vector3.RIGHT],
				["rear", Vector3(-0.6, 0.5, 1.0), 23.0, Vector3.UP],
				["side", Vector3(-1.0, 0.8, -0.6), 13.0, Vector3.UP, Vector3(-4.0, 0, 1.1)],
				["sideflat", Vector3(-1, 0, 0), 17.0, Vector3.UP, Vector3(0, 0, 1.5)],
				["nose", Vector3(-0.7, 0.45, -1.0), 5.0, Vector3.UP, Vector3(0, -0.6, -10.3)],
				["cab", Vector3(-0.8, 0.7, -0.8), 8.0, Vector3.UP, Vector3(0, 0.8, -7.6)],
				["cabside", Vector3(-1, 0, 0), 8.0, Vector3.UP, Vector3(0, 0.8, -7.6)],
				["engine", Vector3(-0.55, 0.45, 1.0), 6.0, Vector3.UP, Vector3(0, 0.5, 9.6)],
				["engineside", Vector3(-1, 0, 0), 6.0, Vector3.UP, Vector3(0, 0.5, 9.6)]]:
			cam.size = view[2]
			var centre: Vector3 = view[4] if view.size() > 4 else Vector3.ZERO
			cam.position = centre + (view[1] as Vector3).normalized() * 60.0
			cam.look_at(centre, view[3])
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, id, view[0]])
		ship.free()
	factory.free()
	get_tree().quit(1 if failed else 0)

func _load(file: String) -> Node:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	assert(doc.append_from_file(ProjectSettings.globalize_path(DIR + file), state) == OK)
	return doc.generate_scene(state)

## Grey or dark by material name, with a black line on each hard edge.
func _style(node: Node) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var mat := StandardMaterial3D.new()
			match mi.mesh.surface_get_material(s).resource_name:
				"dark": mat.albedo_color = Color(0.08, 0.09, 0.11)
				"engine":
					mat.albedo_color = Color(0.1, 0.45, 1.0)
					mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				"secondary": mat.albedo_color = Color(0.34, 0.38, 0.46)
				"glow":
					mat.albedo_color = Color(1.0, 0.78, 0.3)
					mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				_: mat.albedo_color = Color(0.55, 0.57, 0.6)
			mi.set_surface_override_material(s, mat)
		var faces := mi.mesh.get_faces()
		var edges := {}
		for i in range(0, faces.size(), 3):
			var normal := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).normalized()
			for k in 3:
				var a := faces[i + k].snappedf(0.001)
				var b := faces[i + (k + 1) % 3].snappedf(0.001)
				var key := [a, b] if a < b else [b, a]
				if not edges.has(key):
					edges[key] = []
				edges[key].append(normal)
		var lines := ImmediateMesh.new()
		var black := StandardMaterial3D.new()
		black.albedo_color = Color.BLACK
		black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lines.surface_begin(Mesh.PRIMITIVE_LINES, black)
		for key: Array in edges:
			var n: Array = edges[key]
			if n.size() != 2 or (n[0] as Vector3).dot(n[1]) < 0.985:
				lines.surface_add_vertex(key[0])
				lines.surface_add_vertex(key[1])
		lines.surface_end()
		var overlay := MeshInstance3D.new()
		overlay.mesh = lines
		mi.add_child(overlay)
