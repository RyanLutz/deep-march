extends Node3D
class_name SpatialRift

## The spatial rift picture (system-exploration.md "Spatial rift: look"): a jagged tear with a window on
## warped stars, shards and dust drawn into it. Picture only; all motion runs on the GPU (no _process).
## The camera never yaws (it looks to -Z), so the tear faces +Z and leans back toward it.

const _TEAR_SHADER := preload("res://gameplay/world/spatial_rift.gdshader")
const _SHARD_SHADER := preload("res://gameplay/world/spatial_rift_shard.gdshader")
const _DUST_SHADER := preload("res://gameplay/world/spatial_rift_dust.gdshader")
## Lean back from upright; the game camera looks 53-67 deg down, so the tear stays readable.
const LEAN_DEG := 36.0


func setup(look: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var length := float(look.get("length_m", 240.0))
	var width := float(look.get("width_m", 50.0))
	var edge: Color = look.get("edge_color", Color(0.52, 0.2, 1.0))
	var core: Color = look.get("core_color", Color(0.9, 0.8, 1.0))
	var glow := float(look.get("glow_strength", 1.0))
	var spin := deg_to_rad(float(look.get("spin_deg_sec", 4.0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(look.get("seed", 1))

	var tear := Node3D.new()
	tear.name = "Tear"
	tear.rotation_degrees.x = -LEAN_DEG
	add_child(tear)

	var mat := _shader_material(_TEAR_SHADER, {
		"half_length": length * 0.5, "half_width": width * 0.5,
		"edge_color": edge, "core_color": core, "glow_strength": glow,
		"spin": spin, "seed": rng.randf() * 500.0,
	})
	var quad := QuadMesh.new()
	quad.size = Vector2(width * 3.6, length * 1.4)
	_add_mesh(tear, quad, mat)
	_build_shards(tear, rng, int(look.get("shard_count", 36)), length, width, edge, spin)
	_build_dust(tear, rng, int(look.get("dust_count", 320)), length, width, edge.lerp(core, 0.3) * glow)


func _ready() -> void:
	global_rotation = Vector3.ZERO   # the parent body's yaw must not turn the tear edge-on


func _shader_material(shader: Shader, params: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	for key: String in params:
		mat.set_shader_parameter(key, params[key])
	return mat


func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## One irregular splinter (a jittered octahedron, flat shaded), about 1 m half length.
func _shard_mesh(rng: RandomNumberGenerator) -> ArrayMesh:
	var v: Array[Vector3] = []
	for axis: Vector3 in [Vector3.RIGHT * 0.45, Vector3.UP, Vector3.BACK * 0.38]:
		v.append(axis * rng.randf_range(0.6, 1.3) + _jitter(rng, 0.18))
		v.append(-axis * rng.randf_range(0.5, 1.1) + _jitter(rng, 0.18))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for x in [0, 1]:
		for y in [2, 3]:
			for z in [4, 5]:
				var tri: Array[Vector3] = [v[x], v[y], v[z]]
				# Front faces are clockwise: the normal (b-a)x(c-a) must point inward.
				if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(tri[0] + tri[1] + tri[2]) > 0.0:
					tri.reverse()
				for p in tri:
					st.add_vertex(p)
	st.generate_normals()
	return st.commit()


func _jitter(rng: RandomNumberGenerator, amount: float) -> Vector3:
	return Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * amount


func _build_shards(parent: Node3D, rng: RandomNumberGenerator, count: int, length: float, width: float,
		edge: Color, spin: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _shard_mesh(rng)
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)   # the shader places and sizes it
		# start angle, start radius (0..1), depth (m), life phase
		mm.set_instance_custom_data(i, Color(rng.randf() * TAU, rng.randf_range(0.45, 1.0),
				rng.randf_range(-25.0, 35.0), rng.randf()))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _shader_material(_SHARD_SHADER, {
		"reach": Vector2(width * 1.7, length * 0.56), "rim_color": edge, "spin": spin,
	})
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-width * 2.0, -length * 0.6, -50), Vector3(width * 4.0, length * 1.2, 100))
	parent.add_child(mmi)


func _build_dust(parent: Node3D, rng: RandomNumberGenerator, count: int, length: float, width: float,
		color: Color) -> void:
	if count <= 0:
		return
	var p := GPUParticles3D.new()
	p.amount = count
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.use_fixed_seed = true
	p.seed = rng.randi()
	p.local_coords = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-width * 2.0, -length * 0.7, -50), Vector3(width * 4.0, length * 1.4, 100))
	p.process_material = _shader_material(_DUST_SHADER, {
		"reach": Vector2(width * 1.8, length * 0.58), "half_length": length * 0.5,
	})
	var grad := Gradient.new()
	grad.set_color(0, Color.WHITE)
	grad.set_color(1, Color(1, 1, 1, 0))
	var dot := GradientTexture2D.new()
	dot.gradient = grad
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 32
	dot.height = 32
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = dot
	m.albedo_color = color
	m.render_priority = 1   # over the tear sheet
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 7.0)
	q.material = m
	p.draw_pass_1 = q
	parent.add_child(p)
