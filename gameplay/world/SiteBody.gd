extends Asteroid
class_name SiteBody

## A site entity (system-sites.md §6.1, S12 placeholder): an asteroid-like body whose mesh, collision,
## tint and name label come from the site's `params.entity` (`look`). Registered as an asteroid, so it
## is replicated, an obstacle and damageable like one. Built by LocationSpawner.spawn_asteroid.

## Look data (site params.entity with the site key and name filled in). Replicated as is.
var look: Dictionary = {}
var _label: Label3D
var _gate_sphere: CollisionShape3D
var _gate_ring: CollisionShape3D
## A client replica (spawned with the server's net id): a picture, no server rules (trap, mine).
var _replica: bool = false


func _ready() -> void:
	_replica = net_id != 0   # the server gets its id in register, after this
	spin_enabled = not look.has("field_cell")
	super._ready()
	if bool(look.get("static", false)) and not _replica:   # net_id is set by register in super._ready, so test _replica
		freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		freeze = true
	set_process(false)   # on once a name label exists (setup_mesh)
	var fld := _field()
	if fld != null:
		fld.body_up(int(look["field_cell"]), self)


func _exit_tree() -> void:
	var fld := _field()
	if fld != null:
		fld.body_down(int(look["field_cell"]), self)


## The asteroid field this body is a rock of (system-asteroid_fields.md), or null.
func _field() -> AsteroidField:
	return AsteroidField.of(self, String(look.get("site_key", ""))) if look.has("field_cell") else null


## Derelict §Traps: working on a trapped wreck (a shot, mining) sets off its reactor once. Towing will call this.
func apply_damage(amount: float, attacker_id: int = -1) -> void:
	if look.has("trap") and not _replica:
		var t: Dictionary = look["trap"]
		look.erase("trap")   # once
		blast(t, &"wreck_trap")
	if bool(look.get("destructible", true)):   # natural §3: not destructible = no damage
		super.apply_damage(amount, attacker_id)


## Blast of `c` {blast_radius_m, damage, effect} at this body: ships in the radius take `damage` through
## the DamageResolver (bus `hazard_damage`). Shared by Mine and the wreck trap. Server only.
func blast(c: Dictionary, source: StringName) -> void:
	if _event_bus == null:
		return
	var r2 := pow(float(c.get("blast_radius_m", 0.0)), 2.0)
	for s: Node3D in EntityRegistry.of(self).query(&"ship"):
		if is_instance_valid(s) and not s.is_queued_for_deletion() \
				and _flat(s.global_position - global_position) <= r2:
			_event_bus.hazard_damage.emit(s, float(c.get("damage", 0.0)), false, source)
	_event_bus.effect_requested.emit(String(c.get("effect", "explosion_small")), global_position, {})
	_event_bus.explosion_triggered.emit(global_position, float(c.get("blast_radius_m", 0.0)), 0.6)


static func _flat(v: Vector3) -> float:
	return v.x * v.x + v.z * v.z


## Natural §3: destroying drops `look.drops[tier]` units of `look.good` (a small amount, data).
func _destroy() -> void:
	var fld := _field()
	if fld != null and not _replica:
		fld.rock_destroyed(int(look["field_cell"]))   # stays gone while the instance lives
	var units := 0 if look.get("units", 1) == 0 else drop_units()   # mined out: the ore is in a hold
	if units > 0 and _event_bus != null:
		_event_bus.resource_dropped.emit(global_position, StringName(look.get("good", "")), units,
				String(look.get("site_key", "")))
	super._destroy()


## Units dropped by destroying this body: drops[tier] x (drop_min + (1 - drop_min) x richness)
## (system-asteroids.md). A body without `richness` drops the plain amount.
func drop_units() -> int:
	var base := float((look.get("drops", {}) as Dictionary).get(size_tier, 0))
	if not look.has("richness"):
		return int(base)
	var dm := AsteroidMeshBuilder.config().drop_min
	return roundi(base * (dm + (1.0 - dm) * float(look["richness"])))


## Units a mining beam gets from this body when it is full (more than destroying it, §3; system-mining.md §4.4).
func harvest_units() -> int:
	return int(ceil(float(drop_units()) * float(look.get("harvest_mult", 1.0))))


## Ore units left. `look.units` exists after the first mined unit, so a late joiner gets it with the look.
func units_left() -> int:
	return int(look["units"]) if look.has("units") else harvest_units()


func is_mineable() -> bool:
	return look.has("ore_type") and units_left() > 0


## A mining beam gives ore only when its `mine_tier` is not lower (system-projectile_data.md §9).
func hardness() -> int:
	return int(look.get("hardness", ContentRegistry.get_mining_config().hardness.get(String(look.get("asteroid_type", "")), 1)))


func ore_good() -> StringName:
	return Mining.ore_good(String(look.get("ore_type", "")), String(look.get("grade", "")))


## Server: takes `n` units (at most units_left). At 0 the body is destroyed without a drop, also a body
## that weapons cannot destroy (system-mining.md §4.4).
func take_ore(n: int) -> void:
	var left := maxi(0, units_left() - n)
	look["units"] = left
	var fld := _field()
	if fld != null:
		fld.set_units(int(look["field_cell"]), left)
	if left == 0:
		_destroy()


## True when a scan from one of `centres` (positions in the location) marked this body: mineable and in
## scan range (system-mining.md §4.6). Server: PlayerRecord.ore_scans. Client: PlayerState.ore_scans.
func is_scanned(centres: Array) -> bool:
	if not is_mineable():
		return false
	var r2 := pow(SiteGenerator.config().scan_range_m, 2.0)
	for c: Vector3 in centres:
		if _flat(position - c) <= r2:
			return true
	return false


## "Metallic Ore (High)   12 units": hover text of a marked body.
func ore_text() -> String:
	var g: GoodDefinition = ContentRegistry.goods.get(String(ore_good()))
	return "%s   %d units" % [g.display_name if g != null else String(ore_good()), units_left()]


## The shared mesh: by site key and object index, the same on every peer.
func _mesh_pick() -> int:
	return hash([String(look.get("site_key", "")), int(look.get("obj_index", 0))]) if look.has("site_key") \
			else super._mesh_pick()


func _process(_delta: float) -> void:
	_label.visible = PlayerState.knows_site(String(look.get("site_key", "")))


## Builds mesh and collision from `look.shape`. `scale_factor`: the asteroid tier scale (spheres).
func setup_mesh(scale_factor: float) -> void:
	var s := scale_factor * float(look.get("scale", 1.0))
	var shape := String(look.get("shape", "sphere"))
	var mesh: Mesh
	var col: Shape3D
	match shape:
		"sphere":
			if look.has("asteroid_type") and not (look.has("tint") or look.has("glow")):
				_build_generated(s, Mining.look_type(look), float(look.get("richness", 0.5)),
						String(look.get("site_key", "")) if bool(look.get("unique_mesh", false)) else "")
			else:
				_build_sphere(s)
		"box":
			var size := _vec3(look.get("size", [1.0, 1.0, 1.0])) * s
			mesh = BoxMesh.new()
			(mesh as BoxMesh).size = size
			col = BoxShape3D.new()
			(col as BoxShape3D).size = size
			nav_radius = Vector2(size.x, size.z).length() * 0.5
		"cylinder":
			var r := float(look.get("radius_m", 1.0)) * s
			var h := float(look.get("height_m", 1.0)) * s
			mesh = CylinderMesh.new()
			(mesh as CylinderMesh).top_radius = r
			(mesh as CylinderMesh).bottom_radius = r
			(mesh as CylinderMesh).height = h
			col = CylinderShape3D.new()
			(col as CylinderShape3D).radius = r
			(col as CylinderShape3D).height = h
			nav_radius = r
		"torus":   # upright ring facing the body's yaw; ships at Y = 0 pass through the hole
			mesh = TorusMesh.new()
			(mesh as TorusMesh).inner_radius = float(look.get("inner_m", 1.0)) * s
			(mesh as TorusMesh).outer_radius = float(look.get("outer_m", 2.0)) * s
			col = mesh.create_trimesh_shape()
			nav_radius = 0.0   # the hole is open; group paths do not avoid the gate
		"kit":   # hand-made parts (system-sites_kits.md)
			nav_radius = SiteKit.build(self, look)
			if look.has("folds"):   # collapsed ancient gate (system-sites_ancient_gate.md §6.4)
				var fold := AncientFold.new()
				fold.name = "Fold"
				add_child(fold)
				fold.setup(self, look)
		"rift":   # picture only (system-exploration.md)
			var rift := SpatialRift.new()
			rift.name = "Rift"
			add_child(rift)
			rift.setup(look)
		"husk":
			_build_husk()
		"gate_orb":
			_build_gate_orb(s)
	if mesh != null:
		_mesh = MeshInstance3D.new()
		_mesh.name = "MeshInstance3D"
		_mesh.mesh = mesh
		add_child(_mesh)
		var c := CollisionShape3D.new()
		c.name = "CollisionShape3D"
		c.shape = col
		add_child(c)
		if shape == "torus":
			_mesh.rotation.x = PI * 0.5
			c.rotation.x = PI * 0.5
	if look.has("tint") or look.has("glow"):
		var m := StandardMaterial3D.new()
		m.albedo_color = look.get("tint", Color(0.5, 0.5, 0.5))
		m.roughness = 0.9
		if look.has("glow"):
			m.emission_enabled = true
			m.emission = look["glow"]
		for mi in find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = m
	mass = float(look.get("mass", 10.0 * s * s))
	if bool(look.get("label", false)):
		_label = Label3D.new()
		_label.name = "NameLabel"
		_label.text = String(look.get("name", ""))
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.fixed_size = true
		_label.no_depth_test = true
		_label.pixel_size = float(look.get("label_pixel_size", 0.002))
		_label.position.y = float(look.get("label_height_m", 0.0))
		_label.visible = false
		add_child(_label)
		set_process(true)


## Ancient gate (system-sites_ancient_gate.md §6.2): a mirror sphere that becomes a toroid. Collision: the sphere
## while closed, the toroid (hole axis +Z, turned to the ship by set_gate_facing) once open; AncientGateOrb
## flips it through set_gate_open.
func _build_gate_orb(s: float) -> void:
	var outer := float(look.get("outer_m", 2.0)) * s
	var inner := float(look.get("inner_m", 1.0)) * s
	var sph := SphereShape3D.new()
	sph.radius = outer
	_gate_sphere = CollisionShape3D.new()
	_gate_sphere.name = "ClosedShape"
	_gate_sphere.shape = sph
	add_child(_gate_sphere)
	var tor := TorusMesh.new()
	tor.inner_radius = inner
	tor.outer_radius = outer
	_gate_ring = CollisionShape3D.new()
	_gate_ring.name = "OpenShape"
	_gate_ring.shape = tor.create_trimesh_shape()
	_gate_ring.rotation.x = PI * 0.5
	_gate_ring.disabled = true
	add_child(_gate_ring)
	nav_radius = 0.0   # the open hole must stay open to group paths; the closed sphere is avoided by physics
	var orb := AncientGateOrb.new()
	orb.name = "Orb"
	add_child(orb)
	orb.setup(self, outer, inner)


## The toroid's yaw (local to the body): its hole axis turns to the ship.
func set_gate_facing(yaw: float) -> void:
	if _gate_ring != null:
		_gate_ring.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5)


## Open: the ring shape, closed: the sphere (server physics; every peer has both).
func set_gate_open(open: bool) -> void:
	if _gate_sphere != null:
		_gate_sphere.set_deferred("disabled", open)
		_gate_ring.set_deferred("disabled", not open)


func is_replica() -> bool:
	return _replica


## Parts of a ship's parts file with their `-hitbox` collision (system-sites_derelict.md). Not scaled:
## physics shapes do not take a scale.
func _build_husk() -> void:
	var path := String(look.get("husk_parts_path", ""))
	var packed: PackedScene = load(path) if ResourceLoader.exists(path) else null
	if packed == null:
		push_warning("[SiteBody] husk parts '%s' not found" % path)
		return
	var root := packed.instantiate()
	var visual := Node3D.new()
	visual.name = "Husk"
	add_child(visual)
	for part_name: String in look.get("parts", []):
		var part := root.find_child(part_name, true, false)
		if part != null:
			visual.add_child(part.duplicate())
		var hit := root.find_child(part_name + "-hitbox", true, false)
		for c in (hit.find_children("*", "CollisionShape3D", true, false) if hit != null else []):
			var cs := (c as CollisionShape3D).duplicate() as CollisionShape3D
			add_child(cs)
			nav_radius = maxf(nav_radius, cs.shape.get_debug_mesh().get_aabb().get_longest_axis_size() * 0.5)
	root.free()


static func _vec3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a.size() >= 3 else Vector3.ONE
