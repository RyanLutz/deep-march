extends Node3D

## Visual check: a 5 x 5 grid of generated Zenith ships, grey with wireframe (glow yellow,
## engines orange), as the zenith.py screens. One ship is built per frame.
## Run: Godot --path . res://test/ShipGenTest.tscn [-- --first 0 --grid 5 --shot /abs/path.png]

const TEMPLATE := "res://content/ships/sol/zenith/template.tres"
const GRID_DEFAULT := 5
const SPACING := 34.0          # m between ship centres
const GREY := Color(0.55, 0.55, 0.55)
const WIRE := Color(0.05, 0.05, 0.05)
const GLOW := Color(1, 0.75, 0.03)
const ENGINE := Color(1, 0.39, 0.013)
const VIEW_DIR := Vector3(-1, 0.8, -1)   # zenith.py "angle" view, Godot axes
const ORTHO_SCALE := 0.8     # ortho size per grid width (the view is diagonal)

var grid := GRID_DEFAULT


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var first := int(args[args.find("--first") + 1]) if args.has("--first") else 0
	var shot := args[args.find("--shot") + 1] if args.has("--shot") else ""
	grid = int(args[args.find("--grid") + 1]) if args.has("--grid") else GRID_DEFAULT
	_setup_view()
	var tpl: ShipGenTemplate = load(TEMPLATE)
	var shaded := ShaderMaterial.new()
	shaded.shader = load("res://assets/shaders/ship_colorize.gdshader")
	for slot: String in ["color_primary", "color_secondary"]:
		shaded.set_shader_parameter(slot, GREY)
	shaded.set_shader_parameter("glow_color", GLOW)
	shaded.set_shader_parameter("glow_strength", 1.0)
	shaded.set_shader_parameter("engine_color", ENGINE)
	var wire := StandardMaterial3D.new()
	wire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wire.albedo_color = WIRE
	for i in grid * grid:
		var seed := first + i
		var result := ShipGen.build(tpl, seed)
		var at := Vector3((i % grid - (grid - 1) / 2.0) * SPACING, 0, (i / grid - (grid - 1) / 2.0) * SPACING)
		for name: String in result.parts:
			var part: MeshWriter.Part = result.parts[name]
			var mi := MeshInstance3D.new()
			mi.mesh = MeshWriter.commit(part, ShipGen.COLORS)
			if not part.glow_pattern.is_empty():
				mi.set_meta("glow_pattern", part.glow_pattern)
			mi.material_override = FactionMaterial.for_mesh(shaded, mi)
			mi.position = at
			add_child(mi)
			var w := MeshInstance3D.new()
			w.mesh = _wire(part)
			w.material_override = wire
			w.position = at
			add_child(w)
		var label := Label3D.new()
		label.text = "seed %d  %s  try %d" % [seed, result.genome.ENGINE_STYLE, result.attempt]
		label.pixel_size = 0.04
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = WIRE
		label.position = at + Vector3(0, 0, 14)
		add_child(label)
		await get_tree().process_frame
	if not shot.is_empty():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
		print("saved ", shot)
		get_tree().quit()


func _setup_view() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.92, 0.92, 0.92)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.45, 0.45)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.look_at_from_position(Vector3.ZERO, Vector3(-0.4, -1, -0.6))
	add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = grid * SPACING * ORTHO_SCALE
	cam.look_at_from_position(VIEW_DIR.normalized() * 300.0, Vector3.ZERO)
	add_child(cam)


## Face edges (quads stay quads, as in Blender's wireframe), Godot axes.
static func _wire(part: MeshWriter.Part) -> ArrayMesh:
	var seen := {}
	var pts := PackedVector3Array()
	for f in part.faces:
		for k in f.size():
			var a := f[k]
			var b := f[(k + 1) % f.size()]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if seen.has(key):
				continue
			seen[key] = true
			pts.append(MeshWriter.to_godot(part.verts[a]))
			pts.append(MeshWriter.to_godot(part.verts[b]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return mesh
