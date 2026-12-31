extends Node

## Headless check of the effect data (system-effects.md §4): the merge order atom, layer, slot; override fields exist on
## the atoms; each slot names a composite that exists; overrides survive a save, also 0 and false.
## Godot --headless --path . res://test/EffectDataCheck.tscn

var _fails := 0


func _ready() -> void:
	_merge()
	_sustained()
	_save_load()
	await _api()
	_material_swap()
	_content()
	_death()
	_weapon_explosions()
	_lab_files()
	print("[EffectDataCheck] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	get_tree().quit(mini(_fails, 1))


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("[EffectDataCheck] FAIL %s" % what)


func _merge() -> void:
	var atom := ParticleAtomResource.new()
	atom.color = Color.RED
	atom.lifetime = 1.0
	atom.particle_count = 7
	var layer := CompositeLayerResource.new()
	layer.atom = atom
	layer.override = EffectOverride.new()
	layer.override.set(&"lifetime", 2.0)
	layer.override.set(&"color", Color.GREEN)
	var slot := EffectSlot.new()
	slot.set(&"color", Color.BLUE)
	var v := EffectsService.layer_values(layer, slot)
	_expect(v[&"particle_count"] == 7, "atom value")
	_expect(v[&"lifetime"] == 2.0, "the layer wins over the atom")
	_expect(v[&"color"] == Color.BLUE, "the slot wins over the layer")
	_expect(EffectsService.layer_values(layer)[&"color"] == Color.GREEN, "a slot does not change the next play")
	layer.atom = DistortionAtomResource.new()
	EffectsService.rebuild()
	_expect(EffectsService.layer_values(layer, slot)[&"color"] == Color.GREEN, "a slot does not colour a distortion")


## A composite is sustained when one of its layers is; a layer with stop_at ends by itself.
func _sustained() -> void:
	var effect := EffectResource.new()
	for i in 2:
		var layer := CompositeLayerResource.new()
		layer.atom = ParticleAtomResource.new()
		effect.layers.append(layer)
	_expect(not EffectsService.is_sustained(effect), "no sustained layer: one-shot")
	effect.layers[1].override = EffectOverride.new()
	effect.layers[1].override.set(&"sustained", true)
	EffectsService.rebuild()
	_expect(EffectsService.is_sustained(effect), "one layer overrides sustained: sustained")
	effect.layers[1].stop_at = 1.0
	_expect(not EffectsService.is_sustained(effect), "a layer with stop_at ends by itself")
	effect.layers[1].stop_at = 0.0
	effect.layers[1].atom.sustained = true
	effect.layers[1].override.set(&"sustained", false)
	EffectsService.rebuild()
	_expect(not EffectsService.is_sustained(effect), "a layer can switch the atom value off")


func _save_load() -> void:
	var o := EffectOverride.new()
	o.set(&"brightness", 0.0)
	o.set(&"follow_source", false)
	o.set(&"size_over_life", Curve.new())
	var path := "user://effect_data_check.tres"
	ResourceSaver.save(o, path)
	var back: EffectOverride = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	_expect(back.has(&"brightness") and back.value(&"brightness", 9.0) == 0.0, "0 survives a save")
	_expect(back.has(&"follow_source") and back.value(&"follow_source", true) == false, "false survives a save")
	_expect(back.value(&"size_over_life", null) is Curve, "a curve survives a save")
	_expect(not back.has(&"color"), "a field that is not set stays not set")
	back.clear(&"brightness")
	_expect(not back.has(&"brightness"), "clear")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Every kind has the same API, and `finished` gives a node back to its pool (§3).
func _api() -> void:
	for atom: AtomResource in [ParticleAtomResource.new(), MeshAtomResource.new(), LightAtomResource.new(), DistortionAtomResource.new()]:
		atom.lifetime = 0.05
		var kind: String = atom.get_script().get_global_name()
		var pool := EffectPool.new()
		pool.build(2, self, atom)
		var values := atom.values()
		values[&"scale"] = 1.0
		var first := pool.acquire()
		for m: String in ["setup", "play", "stop", "is_alive", "is_sustained"]:
			_expect(first.has_method(m), "%s: %s()" % [kind, m])
		first.play(Vector3.ZERO, Vector3.RIGHT, values)
		_expect((-first.global_basis.z).normalized().is_equal_approx(Vector3.RIGHT), "%s: -Z is the direction" % kind)
		_expect(pool.count_active() == 1, "%s: one active" % kind)
		await get_tree().create_timer(0.3).timeout
		_expect(pool.count_active() == 0 and not first.is_alive(), "%s: back in the pool after its life" % kind)
		values[&"sustained"] = true
		first = pool.acquire()
		first.play(Vector3.ZERO, Vector3.UP, values)
		await get_tree().create_timer(0.3).timeout
		_expect(first.is_alive(), "%s: sustained lives until stop()" % kind)
		first.stop()
		await get_tree().create_timer(0.3).timeout
		_expect(pool.count_active() == 0, "%s: back in the pool after stop()" % kind)
		pool.free_all()


## Layers with other materials share the nodes of one atom: each play gets its material, and a play makes no new one.
func _material_swap() -> void:
	var square: Material = load("res://content/effects/materials/additive_square.tres")
	for atom: AtomResource in [ParticleAtomResource.new(), MeshAtomResource.new()]:
		var kind: String = atom.get_script().get_global_name()
		atom.set(&"material", load("res://content/effects/materials/soft_dot.tres"))
		var pool := EffectPool.new()
		pool.build(1, self, atom, [square])
		var node := pool.acquire()
		var used := func() -> Material:
			return node.draw_pass_1.material if node is ParticleAtomNode else node.material_override
		var values := atom.values()
		values[&"scale"] = 1.0
		var other := values.duplicate()
		other[&"material"] = square
		other[&"color"] = Color.RED
		var made: int = node._materials.size()
		node.play(Vector3.ZERO, Vector3.UP, values)
		var dot: Material = used.call()
		_expect(dot is ShaderMaterial, "%s: the atom material" % kind)
		node.play(Vector3.ZERO, Vector3.UP, other)
		_expect(used.call() is StandardMaterial3D and used.call().albedo_color == Color.RED, "%s: the layer material" % kind)
		_expect(square.albedo_color == Color.WHITE, "%s: the shared material keeps its colour" % kind)
		node.play(Vector3.ZERO, Vector3.UP, values)
		_expect(used.call() == dot, "%s: back to the atom material" % kind)
		_expect(node._materials.size() == made and made == 2, "%s: no new material at a play" % kind)
		pool.free_all()


func _content() -> void:
	for e: EffectResource in ContentRegistry.effect_composites.values():
		for layer in e.layers:
			_expect(layer != null and layer.atom != null, "%s: a layer without an atom" % e.effect_id)
			if layer == null or layer.atom == null:
				continue
			_expect(layer.attractor == null or layer.atom is ParticleAtomResource, "%s: an attractor without particles" % e.effect_id)
			if layer.override == null:
				continue
			for f: StringName in layer.override.values():
				_expect(f in layer.atom, "%s: %s has no field %s" % [e.effect_id, layer.atom.atom_id, f])
	for p: ProjectileDefinition in ContentRegistry.projectiles.values():
		var slots: Array = [p.muzzle_flash, p.trail, p.beam]
		for t in p.triggers:
			for r in t.results:
				slots.append(r.effect)
		for s: EffectSlot in slots:
			_expect(s == null or s.id == "" or ContentRegistry.get_composite(s.id) != null, "%s: no effect %s" % [p.id, s.id if s != null else ""])


## The death explosion (§6): the pick, a size for each ship class, and a client event for a ship that is gone.
func _death() -> void:
	var sizes: Dictionary = (load("res://core/resources/default_balance.tres") as GameplayBalance).death_size_by_class
	for def: ShipDefinition in ContentRegistry.ships.values():
		_expect(sizes.has(def.size_class), "%s: no death size for size class %s" % [def.resource_path, def.size_class])
	for type: String in ContentRegistry.get_all_ids("damage_types"):
		for size: String in sizes.values():
			_expect(EffectsService.death_effect(type, size) != "", "%s %s: no death composite" % [type, size])
	for c: Array in [["ballistic", "small", "death_explosion_small"], ["missile", "large", "death_explosion_large"],
			["energy", "large", "death_energy"], ["heat", "small", "death_heat"], ["emp", "medium", "death_emp"],
			["ballistic", "no_such_size", ""], ["", "small", ""], ["no_such_type", "small", ""]]:
		_expect(EffectsService.death_effect(c[0], c[1]) == c[2], "death_effect %s" % [c])
	# As on a client: the event has only the net_id. Only the death composites use `glow`.
	set_meta(EntityRegistry.INSTANCE_META, EntityRegistry.new())
	var glows: EffectPool = EffectsService._pools["glow"]
	for type: String in ["", "ballistic"]:
		EffectsService._ship_deaths[999] = {"slot": EffectSlot.of("explosion"), "size_class": &"corvette"}
		InstanceRelay.receive(&"ship_destroyed", [999, Vector3.ZERO, "rust_warlords", type], 1)
		_expect(glows.count_active() == (0 if type == "" else 1), "relayed death, damage type '%s'" % type)
		_expect(not EffectsService._ship_deaths.has(999), "the death record is dropped")
	(get_meta(EntityRegistry.INSTANCE_META) as Node).free()


## The default explosion of each weapon that explodes (§6), the override, and the composites that code asks for.
func _weapon_explosions() -> void:
	for c: Array in [["rocket-omf120", "explosion_small"], ["missile-omf120", "explosion_small"], ["rocket-omf160", "explosion_small"],
			["missile-omf160", "explosion_small"], ["missile-omf200", "explosion_medium"], ["rocket-omf250", "explosion_medium"],
			["missile-omf320", "explosion_medium"], ["torpedo-c4", "explosion_large"], ["torpedo-c0", "explosion_large"],
			["plasma_ball-omf200", "explosion_energy_medium"], ["plasma_ball-omf320", "explosion_energy_medium"],
			["plasma_ball-c4", "explosion_energy_large"], ["plasma_ball-c2", "explosion_energy_large"]]:
		var p := ContentRegistry.get_projectile(c[0])
		var seen := 0
		for t in p.triggers:
			for r in t.results:
				if r.kind == "effect" and t.has_result("explode"):
					seen += 1
					var got := ContentRegistry.default_effect(p, t, "hull")
					_expect((r.effect == null or r.effect.id == "") and got == c[1], "%s: explosion %s, not %s" % [c[0], got, c[1]])
		_expect(seen > 0, "%s: no exploding trigger with an effect" % c[0])
	_expect(ContentRegistry.default_explosion("rocket-omf120", "heat") == "explosion_heat_small", "heat, small")
	_expect(ContentRegistry.default_explosion("torpedo-c0", "emp") == "explosion_emp_small", "emp has only small: the family wins")
	_expect(ContentRegistry.default_explosion("no_such_projectile", "") == "explosion_small", "no weapon, no type: small")
	for p: ProjectileDefinition in ContentRegistry.projectiles.values():
		for t in p.triggers:
			if t.has_result("effect") and not t.has_result("explode"):
				_expect(ContentRegistry.default_effect(p, t, "shield") == "impact_shield", "%s: no blast, the surface default" % p.id)
	for tier: String in ["small", "medium", "large"]:
		_expect(ContentRegistry.get_composite("explosion_" + tier) != null, "asteroid explosion " + tier)
	# The relay path of an asteroid or a mine: the effect shows.
	var before: int = EffectsService._pools["ring"].count_active()
	EffectsService._on_effect_requested("explosion_medium", Vector3.ZERO, {})
	_expect(EffectsService._pools["ring"].count_active() == before + 1, "effect_requested plays explosion_medium")


## Composite edits of the weapon lab, without files.
func _lab_files() -> void:
	const Files := preload("res://test/WeaponLabFiles.gd")
	var files := Files.new()
	_expect(Files.refusal("Bad id") != "" and Files.refusal("explosion") != "" and Files.refusal("zz_check") == "", "ids")
	var from := ContentRegistry.get_composite("death_heat")
	var copy := files.create("zz_check", from)
	_expect(copy.layers.size() == from.layers.size() and ContentRegistry.get_composite("zz_check") == copy, "copy")
	for i in from.layers.size():
		var a := from.layers[i]
		var b := copy.layers[i]
		_expect(a != b and a.atom == b.atom and a.override != b.override and a.override.values() == b.override.values()
				and a.delay == b.delay and a.offset == b.offset, "layer %d is copied" % i)
	copy.layers[0].override.set(&"lifetime", 9.0)
	_expect(from.layers[0].override.value(&"lifetime", 0.0) != 9.0, "an edit of the copy stays in the copy")
	var glow := copy.layers[1]
	_expect(glow.override.has(&"material"), "the glow has a material")
	Files.set_atom(glow, ContentRegistry.get_atom("sparks"))
	_expect(not glow.override.has(&"material") and glow.override.has(&"color"), "another kind of atom: no old material")
	Files.set_atom(glow, ContentRegistry.get_atom("light"))
	for f: StringName in glow.override.values():
		_expect(f in glow.atom, "set_atom leaves %s" % f)
	_expect("torpedo-c2" in files.users("explosion_large") and "asteroids" in files.users("explosion_large"), "users: %s" % [files.users("explosion_large")])
	_expect("site minefield" in files.users("explosion_small"), "users in data: %s" % [files.users("explosion_small")])
	files.delete("death_heat")
	files.delete("zz_check")
	_expect(EffectsService.death_effect("heat", "small") == "", "deleted at once")
	files.reset()
	_expect(ContentRegistry.get_composite("death_heat") == from and ContentRegistry.get_composite("zz_check") == null, "reset")
