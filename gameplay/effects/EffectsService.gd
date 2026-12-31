extends Node

## Autoload owner of the effects compositor and atom pools. Supersedes VFXManager.
##
## Subscribes to GameEventBus and fires composite EffectResources by driving an
## atom-agnostic compositor: for each layer it waits the delay, takes a node of the atom, places it and plays it.
## It uses only the atom interface (AtomResource) and never asks for the kind.
##
## Local, per-frame, node-attached effects (muzzle flashes, beams, engine plumes)
## are NOT routed here — they are called directly by their owning component.
## See docs/spec/system-vfx/system-effects.md §2, §5.

var _content_registry: Node
var _event_bus: Node
var _perf: Node

var _pools: Dictionary = {}                 # atom_id (String) -> EffectPool
var _colliders: ParticleColliders = null
var _base_values: Dictionary = {}           # CompositeLayerResource -> joined atom and layer values
var _sustained: Array = []                  # active SustainedHandle list (for counting + cleanup)
var _ship_deaths: Dictionary = {}  # int net_id -> {slot: its own explosion, size_class}
## Effects lab: each play draws the roll with this number again, with the same particles. 0: off.
var held_roll := 0
## Number of the last roll.
var last_roll := 0
var _dice := RandomNumberGenerator.new()
var _view := 0   # goes up when another location is shown
var _ship_warp_handles: Dictionary = {}     # int instance_id -> SustainedHandle (warp field)

const _BALANCE = preload("res://core/resources/default_balance.tres")
const RECLAIM_INTERVAL := 0.5
const SHORTEST_S := 0.01        # a random ± goes no lower than this
const SMALLEST_SCALE := 0.05
var _reclaim_accum := 0.0


# ── Sustained handle ─────────────────────────────────────────────────────────
## The nodes of one attached or sustained effect. The owner keeps it and can play it again: no new nodes.
class SustainedHandle extends RefCounted:
	var nodes: Array[Node] = []
	var slot: EffectSlot = null
	var _layers: Array[CompositeLayerResource] = []
	var _anchor: Node3D = null        # null: a fixed place
	var _at: Vector3
	var _towards: Vector3
	var _plays: int = 0               # a timer of an earlier play does nothing

	func play() -> void:
		stop()
		_plays += 1
		var rolls := EffectsService.roll(_layers)
		for i in nodes.size():
			var delay: float = rolls[i].get(&"delay", _layers[i].delay)
			if rolls[i].get(&"skip", false):
				continue
			if delay > 0.0:
				_later(delay, _play_layer.bind(i, rolls[i]))
			else:
				_play_layer(i, rolls[i])

	func _play_layer(i: int, roll: Dictionary) -> void:
		var layer := _layers[i]
		if _anchor != null:
			_at = _anchor.global_position
			_towards = -_anchor.global_basis.z
		EffectsService.play_layer(nodes[i], layer, _at, _towards, slot, _anchor != null, roll)
		if layer.stop_at > 0.0:
			_later(layer.stop_at, nodes[i].stop)

	func _later(seconds: float, what: Callable) -> void:
		var play_nr := _plays
		EffectsService.get_tree().create_timer(seconds).timeout.connect(func() -> void:
			if play_nr == _plays and not nodes.is_empty() and is_instance_valid(nodes[0]):
				what.call())

	func stop() -> void:
		_plays += 1
		for n in nodes:
			if is_instance_valid(n):
				n.stop()

	## Stop, and free each node when its tail is gone.
	func release() -> void:
		stop()
		for n in nodes:
			if is_instance_valid(n):
				if n.is_alive():
					n.connect(&"finished", n.queue_free)
				else:
					n.queue_free()
		nodes.clear()


func _ready() -> void:
	_content_registry = ContentRegistry
	_event_bus = GameEventBus
	_perf = PerformanceMonitor

	_event_bus.effect_requested.connect(_on_effect_requested)
	_event_bus.projectile_hit.connect(_on_projectile_hit)
	_event_bus.shield_hit.connect(_on_shield_hit)
	_event_bus.ship_destroyed.connect(_on_ship_destroyed)
	_event_bus.warp_state_changed.connect(_on_warp_state_changed)
	_event_bus.ship_spawned.connect(_on_ship_spawned)
	_event_bus.shown_location_changed.connect(_on_shown_location_changed)
	_event_bus.tether_attached.connect(_on_tether_attached)
	_event_bus.tether_hook.connect(_on_tether_hook)

	_colliders = ParticleColliders.new()
	add_child(_colliders)
	_build_pools()


## Cable or beam line (system-tethers_and_disruption.md §6, §10). One view per hardpoint: it flies with the hook,
## holds on attach, and frees itself on tether_ended or at the end of a retract.
func _on_tether_attached(ship: Node, hp_id: String, body: Node, anchor: Vector3, point: Vector3, source_id: String) -> void:
	var view := _tether_view(ship, hp_id, source_id)
	if view != null:
		view.attach(body as Node3D, anchor, point)


func _on_tether_hook(ship: Node, hp_id: String, source_id: String, state: StringName, point: Vector3, velocity: Vector3) -> void:
	var view := _tether_view(ship, hp_id, source_id)
	if view != null:
		view.hook(state, point, velocity)


func _tether_view(ship: Node, hp_id: String, source_id: String) -> TetherView:
	if ship == null or DisplayServer.get_name() == "headless":
		return null
	var view := ship.get_node_or_null("Tether_" + hp_id) as TetherView
	if view == null or view.is_queued_for_deletion():
		if view != null:
			view.name = "Tether_old"   # frees this frame; the new view takes the name
		view = TetherView.new()
		view.name = "Tether_" + hp_id
		view.hardpoint_id = hp_id
		view.setup(source_id)
		ship.add_child(view)
	return view


func _process(delta: float) -> void:
	_reclaim_accum += delta
	if _reclaim_accum >= RECLAIM_INTERVAL:
		_reclaim_accum = 0.0
		_perf.begin("EffectsService.pool_reclaim")
		_drop_dead_handles()
		_perf.end("EffectsService.pool_reclaim")

	_perf.set_count("EffectsService.active_atoms", _count_active_atoms())
	_perf.set_count("EffectsService.active_sustained", _sustained.size())


# ── Pool construction ──────────────────────────────────────────────────────────

func _build_pools() -> void:
	_perf.begin("EffectsService.pool_build")
	var built := 0
	var materials: Dictionary = {}   # AtomResource -> materials that layers put on it
	for effect: EffectResource in _content_registry.effect_composites.values():
		for layer in effect.layers:
			if layer != null and layer.override != null and layer.override.has(&"material"):
				materials.get_or_add(layer.atom, []).append(layer.override.value(&"material", null))
	for atom_id in _content_registry.get_all_ids("effect_atoms"):
		var atom: AtomResource = _content_registry.get_atom(atom_id)
		if atom == null:
			continue
		if atom.max_copies <= 0:
			continue   # no pool: _acquire makes a node per spawn
		var pool := EffectPool.new()
		pool.atom_id = atom_id
		pool.build(atom.max_copies, self, atom, materials.get(atom, []))
		if pool.size() > 0:
			_pools[atom_id] = pool
			built += 1
	_perf.end("EffectsService.pool_build")
	print("[EffectsService] Built %d atom pools" % built)


## Join the values again at the next question (weapon lab, at once after an edit; the pools follow with rebuild()).
func forget_values() -> void:
	_base_values.clear()


## An atom or an effect was edited (weapon lab): drop the joined values and build the pools again.
func rebuild() -> void:
	forget_values()
	for pool: EffectPool in _pools.values():
		pool.free_all()
	_pools.clear()
	_build_pools()


# ── Overrides ──────────────────────────────────────────────────────────────────

## Every value that `layer` plays with, and `scale`: atom, the layer's overrides, the slot's (system-effects.md §4).
## The only place that joins the levels. `roll`: what this play drew for the layer.
func layer_values(layer: CompositeLayerResource, slot: EffectSlot = null, roll := {}) -> Dictionary:
	if not _base_values.has(layer):
		var base: Dictionary = layer.atom.values()
		if layer.override != null:
			_replace(base, layer.override)
		base[&"attractor"] = layer.attractor
		base[&"spin"] = layer.spin
		_base_values[layer] = base
	var out: Dictionary = _base_values[layer].duplicate()
	if slot != null and not layer.atom is DistortionAtomResource:   # a slot colours the light, not the picture behind it
		_replace(out, slot)
	out[&"scale"] = layer_scale(layer, slot)
	if not roll.is_empty():
		_add_roll(out, layer, roll)
	return out


static func _add_roll(values: Dictionary, layer: CompositeLayerResource, roll: Dictionary) -> void:
	if layer.scale != 0.0:
		values[&"scale"] *= roll[&"scale"] / layer.scale
	values[&"lifetime"] = maxf(values[&"lifetime"] + roll[&"lifetime"], minf(values[&"lifetime"], SHORTEST_S))
	if values.has(&"particle_count"):
		values[&"particle_max"] = values[&"particle_count"] + absi(layer.count_random)
		values[&"particle_count"] = maxi(1, values[&"particle_count"] + roll[&"count"])
		for f: StringName in [&"speed_min", &"speed_max"]:
			values[f] = maxf(values[f] + roll[&"speed"], 0.0)
	if roll.has(&"seed"):
		values[&"seed"] = roll[&"seed"]


# ── Random per play (system-effects.md §4) ─────────────────────────────────────

## For each layer the first layer of its burst: they roll together. Its own index: it rolls alone or is the first.
static func bursts(layers: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var copies := {}
	var first := {}
	for i in layers.size():
		var l: CompositeLayerResource = layers[i]
		if l == null:
			out.append(i)
			continue
		var place := [l.chance, l.delay, l.delay_random, l.offset, l.offset_random]
		var nr: int = copies.get([place, l.atom], 0)
		copies[[place, l.atom]] = nr + 1
		out.append(first.get_or_add([place, nr], i))
	return out


## What one play draws for each layer: skip, delay, offset, scale (instead of the layer's), and what to add to lifetime, count and
## speed. {}: nothing random there.
func roll(layers: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.resize(layers.size())
	if held_roll == 0 and not layers.any(func(l: CompositeLayerResource) -> bool: return l != null and l.is_random()):
		return out
	last_roll = held_roll if held_roll != 0 else randi() | 1
	_dice.seed = last_roll
	var first := bursts(layers)
	var shared: Array[Array] = []
	for i in layers.size():
		var own: Array = range(8).map(func(_n: int) -> float: return _dice.randf())   # always as many: an edit keeps the other dice
		var burst: Array = shared[first[i]] if first[i] < i else own
		shared.append(burst)
		var l: CompositeLayerResource = layers[i]
		if l == null or (held_roll == 0 and not l.is_random()):
			continue
		out[i] = {
			&"skip": burst[0] * 100.0 > l.chance,
			&"delay": maxf(l.delay + _around(burst[1]) * l.delay_random, 0.0),
			&"offset": l.offset + Vector3.RIGHT.rotated(Vector3.UP, burst[2] * TAU) * sqrt(burst[3]) * l.offset_random,
			&"scale": maxf(l.scale + _around(burst[4]) * l.scale_random, minf(l.scale, SMALLEST_SCALE)),
			&"lifetime": _around(own[5]) * l.lifetime_random,
			&"count": roundi(_around(own[6]) * l.count_random),
			&"speed": _around(own[7]) * l.speed_random,
		}
		if held_roll != 0:
			out[i][&"seed"] = (last_roll + i) & 0xffffffff
	return out


## 0..1 to -1..1.
static func _around(dice: float) -> float:
	return dice * 2.0 - 1.0


## A composite runs until it is stopped when one of its layers does. A layer with `stop_at` ends by itself.
func is_sustained(effect: EffectResource, slot: EffectSlot = null) -> bool:
	return effect.layers.any(func(layer: CompositeLayerResource) -> bool:
		return layer != null and layer.atom != null and layer.stop_at <= 0.0 and layer_values(layer, slot).get(&"sustained", false))


func _replace(values: Dictionary, by: EffectOverride) -> void:
	var over := by.values()
	for f: StringName in over:
		if values.has(f):   # the atom has this value
			values[f] = over[f]


func layer_scale(layer: CompositeLayerResource, slot: EffectSlot = null) -> float:
	return layer.scale * (float(slot.value(&"scale", 1.0)) if slot != null else 1.0)


## The body of a projectile: {length, width, core_color, rim_color}, or {} for none (§6 Projectile body).
func body_look(slot: EffectSlot) -> Dictionary:
	return _drawn_look(slot, BodyAtomResource)


## The streak behind a coast shot: {length, width, color}, or {} for none (§6 Shell trail).
func trail_look(slot: EffectSlot) -> Dictionary:
	return _drawn_look(slot, StreakAtomResource)


func _drawn_look(slot: EffectSlot, kind: GDScript) -> Dictionary:
	var effect := _resolve(slot.id) if slot != null and slot.id != "" else null
	var layer := drawn_layer(effect, kind)
	if layer == null:
		return {}
	var v := layer_values(layer, slot)
	v[&"length"] *= v[&"scale"]
	v[&"width"] *= v[&"scale"]
	return v


## The layer that the projectile code draws: the first one with an atom of this kind, or null.
static func drawn_layer(effect: EffectResource, kind: GDScript) -> CompositeLayerResource:
	for layer in effect.layers if effect != null else []:
		if layer != null and is_instance_of(layer.atom, kind):
			return layer
	return null


# ── Public compositor API ────────────────────────────────────────────────────

## Fire a composite at a world position. It faces `direction` (no direction: up). Returns null for a one-shot
## composite, a SustainedHandle for a sustained one. `slot` overrides values on all layers.
func spawn(effect_or_id: Variant, position: Vector3, direction := Vector3.UP, slot: EffectSlot = null) -> Variant:
	var effect := _resolve(effect_or_id)
	if effect == null:
		return null
	if is_sustained(effect, slot):
		return _make_handle(effect, null, position, direction, slot)

	_perf.begin("EffectsService.composite_spawn")
	var rolls := roll(effect.layers)
	for i in effect.layers.size():
		var layer := effect.layers[i]
		var rolled := rolls[i]
		if layer == null or layer.atom == null or rolled.get(&"skip", false):
			continue
		var delay: float = rolled.get(&"delay", layer.delay)
		if delay > 0.0:
			var view := _view
			get_tree().create_timer(delay).timeout.connect(func() -> void:
				if view == _view:   # another location is shown now: not its effect
					_fire_layer(layer, position, direction, slot, rolled))
		else:
			_fire_layer(layer, position, direction, slot, rolled)
	_perf.end("EffectsService.composite_spawn")
	return null


## Play a composite on `parent`: it follows and faces -Z of the parent. The caller keeps the handle.
func spawn_attached(effect_or_id: Variant, parent: Node3D, slot: EffectSlot = null) -> SustainedHandle:
	var effect := _resolve(effect_or_id)
	if effect == null or parent == null:
		return null
	return _make_handle(effect, parent, Vector3.ZERO, Vector3.UP, slot)


# ── Internal firing ────────────────────────────────────────────────────────────

func _fire_layer(layer: CompositeLayerResource, position: Vector3, direction: Vector3, slot: EffectSlot, rolled: Dictionary) -> void:
	var node := _acquire(layer.atom)
	if node == null:
		return
	play_layer(node, layer, position, direction, slot, false, rolled)
	# A sustained atom inside a one-shot composite with stop_at lives briefly.
	if node.is_sustained() and layer.stop_at > 0.0:
		get_tree().create_timer(layer.stop_at).timeout.connect(
			func() -> void: if is_instance_valid(node): node.stop())


## Place one atom node and play it. `attached`: the height comes from the owner, else the play plane (Y = 0).
func play_layer(node: Node, layer: CompositeLayerResource, position: Vector3, direction: Vector3, slot: EffectSlot, attached: bool, rolled := {}) -> void:
	var off: Vector3 = EffectsUtils.facing(position, direction).basis * rolled.get(&"offset", layer.offset) * (float(slot.value(&"scale", 1.0)) if slot != null else 1.0)
	var at := Vector3(position.x + off.x, position.y if attached else 0.0, position.z + off.z)
	node.play(at, direction, layer_values(layer, slot, rolled))


func _make_handle(effect: EffectResource, parent: Node3D, position: Vector3, direction: Vector3, slot: EffectSlot) -> SustainedHandle:
	var handle := SustainedHandle.new()
	handle.slot = slot
	handle._anchor = parent
	handle._at = position
	handle._towards = direction
	for layer: CompositeLayerResource in effect.layers:
		var node: Node3D = layer.atom.make_node() if layer != null and layer.atom != null else null
		if node == null:
			continue
		(parent if parent != null else self).add_child(node)
		handle.nodes.append(node)
		handle._layers.append(layer)
	handle.play()
	_sustained.append(handle)
	return handle


func _acquire(atom: AtomResource) -> Node:
	if atom == null:
		return null
	if atom.atom_id != "" and _pools.has(atom.atom_id):
		return _pools[atom.atom_id].acquire()
	# Inline atom, or no copies: a node for this play only.
	var n := atom.make_node()
	if n == null:
		return null
	add_child(n)
	n.connect(&"finished", n.queue_free)
	return n


# ── Signal handlers (carried over from VFXManager) ─────────────────────────────

func _on_effect_requested(effect_id: String, position: Vector3, overrides: Dictionary) -> void:
	spawn(effect_id, position, Vector3.FORWARD, EffectSlot.of(overrides, effect_id))   # no direction: flat on the play plane


## `_sound` is not played yet: the line that places the player needs an entry in test/motion_lines.txt.
func _on_projectile_hit(position: Vector3, normal: Vector3, effect_id: String, overrides: Dictionary, _sound: String) -> void:
	spawn(effect_id, position, normal if normal.length_squared() > 0.0001 else Vector3.FORWARD, EffectSlot.of(overrides, effect_id))


func _on_shield_hit(_ship: Node3D, _hit_position_local: Vector3) -> void:
	# ShieldEffectPlayer subscribes to shield_hit directly and filters by its own
	# ship — no cross-system node traversal needed here.
	pass


func _on_ship_destroyed(ship: Node, position: Vector3, _faction: String, damage_type: String) -> void:
	# Keyed by net_id: with network lag the ship may be gone when the event arrives
	# (InstanceRelay.event_net_ids, system-netcode.md §5.1.1).
	var nid: int = EntityRegistry.id_of(ship) if ship != null else \
		(int(InstanceRelay.event_net_ids[0]) if not InstanceRelay.event_net_ids.is_empty() else 0)
	var death: Dictionary = _ship_deaths.get(nid, {})
	_ship_deaths.erase(nid)
	if ship != null:
		_ship_warp_handles.erase(ship.get_instance_id())
	if not death.is_empty():
		play_death(position, -(ship as Node3D).global_basis.z if ship != null else Vector3.FORWARD, damage_type,
				_BALANCE.death_size_by_class.get(death["size_class"], ""), death["slot"])


## The explosion of a ship (system-effects.md §6 Death explosion). `nose`: its forward direction. `own`: its `explosion`
## slot; it plays when no death composite fits, and its scale sizes a death composite.
func play_death(position: Vector3, nose: Vector3, damage_type: String, size: String, own: EffectSlot) -> void:
	var id := death_effect(damage_type, size)
	if id.is_empty():
		if not own.id.is_empty():
			spawn(own.id, position, Vector3.UP, own)
		return
	spawn(id, position, nose, EffectSlot.of({"id": id, "scale": own.value(&"scale", 1.0)}))


## death_<family>_<size>, else death_<family>, else "" (the ship's own explosion).
func death_effect(damage_type: String, size: String) -> String:
	var dt: DamageTypeData = _content_registry.get_damage_type(damage_type) if not damage_type.is_empty() else null
	if dt == null or dt.explosion_family.is_empty():
		return ""
	for id: String in ["death_%s_%s" % [dt.explosion_family, size], "death_" + dt.explosion_family]:
		if _content_registry.effect_composites.has(id):
			return id
	return ""


func _on_warp_state_changed(ship: Node, _old_state: String, new_state: String) -> void:
	if ship == null:
		return
	var id := ship.get_instance_id()
	var warping := new_state == "CHARGING"   # warp field shows while the drive charges
	if warping and not _ship_warp_handles.has(id):
		var slot := _ship_effect_slot(ship, "warp_field")
		if slot.id.is_empty():
			return
		var handle := spawn_attached(slot.id, ship as Node3D, slot)
		if handle != null:
			_ship_warp_handles[id] = handle
	elif not warping and _ship_warp_handles.has(id):
		var handle: SustainedHandle = _ship_warp_handles[id]
		handle.release()
		_sustained.erase(handle)
		_ship_warp_handles.erase(id)


## Another instance is shown: stop the warp fields (system-instance_isolation.md §5).
## Engine plumes belong to their ships; pooled one-shot atoms expire on their own.
func _on_shown_location_changed(_location_id: StringName) -> void:
	_view += 1
	for handle: SustainedHandle in _ship_warp_handles.values():
		handle.release()
		_sustained.erase(handle)
	_ship_warp_handles.clear()
	_colliders.clear()


func _on_ship_spawned(ship: Node) -> void:
	# Cache them now: the ship's class is gone by the time it's destroyed.
	if ship is Ship:
		var def: ShipDefinition = _content_registry.get_ship((ship as Ship).class_id)
		_ship_deaths[EntityRegistry.id_of(ship)] = {"slot": _ship_effect_slot(ship, "explosion"),
				"size_class": def.size_class if def != null else &""}


# ── Helpers ────────────────────────────────────────────────────────────────────

func _resolve(effect_or_id: Variant) -> EffectResource:
	if effect_or_id is EffectResource:
		return effect_or_id as EffectResource
	if effect_or_id is String:
		return _content_registry.get_composite(effect_or_id)
	return null


## ShipDefinition.effects[key]; an empty id for none.
func _ship_effect_slot(ship: Node, key: String) -> EffectSlot:
	var class_data: ShipDefinition = _content_registry.get_ship((ship as Ship).class_id) if ship is Ship else null
	return EffectSlot.of(class_data.effects.get(key, "") if class_data != null else "")


## Handles whose nodes went with their owner (a missile that hit).
func _drop_dead_handles() -> void:
	_sustained = _sustained.filter(func(h: SustainedHandle) -> bool: return h.nodes.any(is_instance_valid))


func _count_active_atoms() -> int:
	var n := 0
	for atom_id in _pools:
		n += (_pools[atom_id] as EffectPool).count_active()
	return n
