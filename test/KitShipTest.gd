extends Node3D
## Spawns the kit-built Zenith and reports what the factory found: parts, hulls, hardpoints, engine points.
## Run windowed to also save pictures:  ... res://test/ZenithKitTest.tscn -- --out /abs/folder/
## Another kit ship: add `--class luminary --variant luminary_sol_c01` (and `--faction <id>`).

@export var class_id: String = "zenith"
@export var variant_id: String = "zenith_sol_c01"
@export var faction: String = "sol"

var _out: String = ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		_out = args[i + 1]
	for j in args.size() - 1:
		if args[j] == "--class":
			class_id = args[j + 1]
		elif args[j] == "--variant":
			variant_id = args[j + 1]
		elif args[j] == "--faction":
			faction = args[j + 1]
	var factory := ShipFactory.new()
	factory.name = "ShipFactory"
	add_child(factory)
	var ship := factory.spawn_ship(class_id, variant_id, Vector3.ZERO, faction, false)
	await get_tree().create_timer(0.5).timeout
	_report(ship)
	if _out != "":
		await _shoot("top", Vector3(0, 40, 0.01), Vector3.ZERO)
		await _shoot("angle", Vector3(16, 14, 26), Vector3.ZERO)
		await _shoot("rear", Vector3(0, 10, 32), Vector3(0, 0, -6))
	get_tree().quit()


func _report(ship: RigidBody3D) -> void:
	if ship == null:
		push_error("ZenithKitTest: spawn failed")
		return
	var visual := ship.get_node("ShipVisual")
	for c in visual.get_children():
		var line := "part %s %s" % [c.name, c.get_class()]
		if c is MeshInstance3D and c.mesh:
			var s: int = c.mesh.get_surface_count()
			var arr: Array = c.mesh.surface_get_arrays(0)
			line += " surfaces=%d verts=%d colors=%s uv=%s tangents=%s aabb=%s mat=%s" % [s,
				(arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), arr[Mesh.ARRAY_COLOR] != null,
				arr[Mesh.ARRAY_TEX_UV] != null, arr[Mesh.ARRAY_TANGENT] != null, c.mesh.get_aabb().size.snapped(Vector3.ONE * 0.1),
				(c.material_override as ShaderMaterial).shader.resource_path.get_file() if c.material_override else "none"]
		print("[ZenithKitTest] ", line)
	for c in ship.get_children():
		if c is CollisionShape3D:
			var sh := (c as CollisionShape3D).shape
			print("[ZenithKitTest] collision %s %s points=%d" % [c.name, sh.get_class(), (sh as ConvexPolygonShape3D).points.size() if sh is ConvexPolygonShape3D else -1])
	var hp: Array[Node] = []
	_find(visual, "HardpointEmpty_", hp)
	for h in hp:
		var hc: Node = null
		for k in h.get_children():
			if k is HardpointComponent:
				hc = k
		var fwd: Vector3 = -(h as Node3D).global_transform.basis.z
		print("[ZenithKitTest] hardpoint %s pos=%s fwd=%s type=%s size=%s arc=%s" % [h.name, (h as Node3D).position.snapped(Vector3.ONE * 0.01), fwd.snapped(Vector3.ONE * 0.01),
			hc.hardpoint_type if hc else "?", hc.size if hc else "?", hc.fire_arc_degrees if hc else 0.0])
	var ep: Array[Node] = []
	_find(visual, "EngineEmpty_", ep)
	print("[ZenithKitTest] engine points: %d" % ep.size())


func _find(n: Node, prefix: String, out: Array[Node]) -> void:
	if n.name.begins_with(prefix):
		out.append(n)
	for c in n.get_children():
		_find(c, prefix, out)


func _shoot(tag: String, from: Vector3, look: Vector3) -> void:
	var cam := $Camera3D as Camera3D
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 50
	cam.global_position = from
	cam.look_at(look, Vector3.UP if absf(from.x) + absf(from.z - 0.01) > 0.5 else Vector3(0, 0, -1))
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [_out, class_id, tag])
