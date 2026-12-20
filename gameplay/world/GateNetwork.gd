class_name GateNetwork
extends RefCounted

## Galaxy-level gate pass (system-sites_gate.md §3, S9). Deterministic from the galaxy seed;
## reads the catalog and seeded hashes only, never builds a system. Built once per seed and
## kept in memory: common jump gate pairs, ancient gate systems and their access codes.

static var _seed: int = 0
static var _built: bool = false
static var _partner: Dictionary = {}     # StringName system id → StringName partner system id
static var _ancient: Array[StringName] = []
static var _code_of: Dictionary = {}     # StringName ancient system id → String code
static var _system_of: Dictionary = {}   # String code → StringName ancient system id
# Authored test gates (SystemData, 9b): kept apart, so pairs() and ancient_systems() stay the galaxy pass.
static var _a_partner: Dictionary = {}
static var _a_code_of: Dictionary = {}
static var _a_system_of: Dictionary = {}
## Time of the last build (ms), for the report.
static var build_ms: float = 0.0


static func config() -> GatesConfig:
	return SiteGenerator.config().gates


## True when `system_id` holds a gate of `role` ("jump_gate" or "ancient_gate").
static func has_gate(system_id: StringName, role: String, galaxy_seed: int) -> bool:
	_ensure(galaxy_seed)
	if role == "jump_gate":
		return _partner.has(system_id) or _a_partner.has(system_id)
	return role == "ancient_gate" and (_code_of.has(system_id) or _a_code_of.has(system_id))


static func partner_of(system_id: StringName, galaxy_seed: int) -> StringName:
	_ensure(galaxy_seed)
	return _partner.get(system_id, _a_partner.get(system_id, &""))


## The galaxy pass pairs only (authored test pairs are not in it).
static func pairs(galaxy_seed: int) -> Dictionary:
	_ensure(galaxy_seed)
	return _partner


static func ancient_systems(galaxy_seed: int) -> Array[StringName]:
	_ensure(galaxy_seed)
	return _ancient


## Access code of an ancient gate system (system-sites_ancient_gate.md §4), "" when it has none.
static func code_of(system_id: StringName, galaxy_seed: int) -> String:
	_ensure(galaxy_seed)
	return _code_of.get(system_id, _a_code_of.get(system_id, ""))


## Glyph code of a galaxy position (system-sites_ancient_gate.md §4): per axis the cell index in
## `glyphs_per_axis` glyphs, the axes joined by `glyph_group_sep`. "" when the position is off the grid.
static func encode_position(pos: Vector3) -> String:
	var c := config()
	var base := c.glyphs.length()
	var cells := int(pow(base, c.glyphs_per_axis))
	var out: PackedStringArray = []
	var v := (pos - c.glyph_origin) / c.glyph_step
	for a in [v.x, v.y, v.z]:
		var n := floori(a)
		if n < 0 or n >= cells:
			return ""
		var g := ""
		for _i in c.glyphs_per_axis:
			g = c.glyphs[n % base] + g
			n /= base
		out.append(g)
	return c.glyph_group_sep.join(out)


## Inverse of encode_position: [centre of the cell] (Vector3), or [] for a malformed code, a glyph
## outside the alphabet or a wrong group count or length.
static func decode_code(code: String) -> Array:
	var c := config()
	var groups := code.split(c.glyph_group_sep) if c.glyph_group_sep != "" else PackedStringArray([code])
	if groups.size() != 3:
		return []
	var axes: Array[float] = []
	for g in groups:
		if g.length() != c.glyphs_per_axis:
			return []
		var n := 0
		for ch in g:
			var k := c.glyphs.find(ch)
			if k < 0:
				return []
			n = n * c.glyphs.length() + k
		axes.append(n)
	return [c.glyph_origin + Vector3(axes[0] + 0.5, axes[1] + 0.5, axes[2] + 0.5) * c.glyph_step]


static func system_of_code(code: String, galaxy_seed: int) -> StringName:
	_ensure(galaxy_seed)
	var cell := decode_code(code)
	if cell.is_empty():
		return &""
	var key := encode_position(cell[0])
	return _system_of.get(key, _a_system_of.get(key, &""))


## The mystery of the ancient gate in `system_id` (system-sites_ancient_gate.md §5.1): {kind, xp, tech |
## lore | lead}. Seeded and own stream; {} when there is no gate or no data.
static func mystery_of(system_id: StringName, galaxy_seed: int) -> Dictionary:
	_ensure(galaxy_seed)
	var c := config()
	if not (_code_of.has(system_id) or _a_code_of.has(system_id)) or c.mysteries.is_empty():
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(galaxy_seed) + String(system_id) + "/mystery")
	var total := 0.0
	for m: Dictionary in c.mysteries:
		total += float(m.get("weight", 0.0))
	var roll := rng.randf() * total
	var pick: Dictionary = c.mysteries[c.mysteries.size() - 1]
	for m: Dictionary in c.mysteries:
		roll -= float(m.get("weight", 0.0))
		if roll < 0.0:
			pick = m
			break
	var out := {"kind": String(pick.kind), "xp": int(pick.get("xp", 0))}
	match out.kind:
		"vault":
			var techs: Array = []
			var tl: Dictionary = ResourceLoader.load("res://data/wreck_config.tres").technologies
			var keys := tl.keys()
			keys.sort()
			for k in keys:
				techs.append_array(tl[k])
			out["tech"] = String(techs[rng.randi_range(0, techs.size() - 1)]) if not techs.is_empty() else ""
		"artifact":
			out["lore"] = String(c.lore[rng.randi_range(0, c.lore.size() - 1)]) if not c.lore.is_empty() else ""
		"lead":
			var others := _ancient.filter(func(a: StringName) -> bool: return a != system_id)
			out["lead"] = String(others[rng.randi_range(0, others.size() - 1)]) if not others.is_empty() else ""
	return out


## Code an ancient ruin gives (§4): one ancient gate, fixed by the ruin's location and index.
static func ruin_code(location_id: StringName, index: int, galaxy_seed: int) -> String:
	_ensure(galaxy_seed)
	if _ancient.is_empty():
		return ""
	var h := hash(str(galaxy_seed) + String(location_id) + "/ruin/" + str(index))
	return _code_of[_ancient[posmod(h, _ancient.size())]]


## The gate location of a system (kind with a galaxy_pass), else &"".
static func gate_location(system_id: StringName) -> StringName:
	for d in LocationDirectory.get_system(system_id):
		var k: LocationKind = ContentRegistry.get_location_kind(d.kind)
		if k != null and k.galaxy_pass != "none":
			return d.id
	return &""


## Index of the gate site (category gate) in `def.sites`, else -1.
static func gate_site_index(def: LocationDefinition) -> int:
	for i in def.sites.size():
		var sd: SiteDefinition = ContentRegistry.sites.get(String((def.sites[i] as Dictionary).get("site_id", "")))
		if sd != null and sd.category == "gate":
			return i
	return -1


## Credit toll of the common gate in `system_id` (system-sites_gate.md §3): 0 for no toll or no gate.
## Per gate, from the seed: toll_share of the gates have one; the amount rises with the pair distance.
static func toll_of(system_id: StringName, galaxy_seed: int) -> int:
	var to := partner_of(system_id, galaxy_seed)
	if to == &"":
		return 0
	var c := config()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(galaxy_seed) + String(system_id) + "/gate_toll")
	if rng.randf() >= c.toll_share:
		return 0
	var d := StarField.record_for(system_id).galaxy_position.distance_to(StarField.record_for(to).galaxy_position)
	return roundi(c.toll_base_cr + c.toll_per_unit_cr * d)


## Use distance (m) of the gate of a location of `kind`: an ancient gate is closer
## (system-sites_ancient_gate.md §6.2).
static func use_radius(kind: LocationKind) -> float:
	var c := config()
	return c.ancient_radius_m if kind != null and kind.galaxy_pass == "ancient_gate" else c.use_radius_m


## The ring of the gate site of `def` (location-local): {pos, axis (unit, XZ: the hole faces it),
## hole (hole radius, m)}; {} when `def` has no gate site. The ring stands at the site with its
## heading (LocationSpawner: yaw = heading_deg; SiteBody torus: hole axis = local +Z).
static func ring_of(def: LocationDefinition) -> Dictionary:
	var i := gate_site_index(def) if def != null else -1
	if i < 0:
		return {}
	var s: Dictionary = def.sites[i]
	var sd: SiteDefinition = ContentRegistry.sites.get(String(s.get("site_id", "")))
	var ent: Dictionary = sd.params.get("entity", {})
	var p: Vector3 = s.get("position", Vector3.ZERO)
	p.y = 0.0
	return {"pos": p, "axis": Basis(Vector3.UP, deg_to_rad(float(s.get("heading_deg", 0.0)))) * Vector3.BACK,
		"hole": float(ent.get("inner_m", 0.0))}


## Found common gates as galaxy links (system-sites_gate.md §3): [[a, b]] once per pair, a < b.
## `found`: system id → true (PlayerState.found_gates). Ancient gates have no partner: no link.
static func known_links(found: Dictionary, galaxy_seed: int) -> Array:
	var out: Array = []
	var seen := {}
	for a: StringName in found:
		var b := partner_of(a, galaxy_seed)
		if b == &"":
			continue
		var pair := [a, b] if String(a) < String(b) else [b, a]
		var key := "%s|%s" % pair
		if not seen.has(key):
			seen[key] = true
			out.append(pair)
	return out


static func _ensure(galaxy_seed: int) -> void:
	if _built and _seed == galaxy_seed:
		return
	_seed = galaxy_seed
	_built = true
	var t := Time.get_ticks_usec()
	_build(galaxy_seed)
	build_ms = (Time.get_ticks_usec() - t) / 1000.0
	print("[GateNetwork] seed %d: %d jump gates (%d pairs), %d ancient gates in %.0f ms" % [
		galaxy_seed, _partner.size(), _partner.size() / 2, _ancient.size(), build_ms])


static func _build(galaxy_seed: int) -> void:
	var c := config()
	_partner = {}
	_ancient = []
	_code_of = {}
	_system_of = {}
	_a_partner = {}
	_a_code_of = {}
	_a_system_of = {}
	var cat: Array[SFStarRecord] = StarField.get_destinations()
	var natural := PackedByteArray()
	natural.resize(cat.size())
	# Step 1: candidate pool, ranked by populated roll / chance (naturally populated first).
	var pool: Array = []   # [ratio, catalog index]
	for i in cat.size():
		var s := cat[i]
		var rc := SiteGenerator._roll_chance(String(s.system_id), galaxy_seed, String(s.star_type),
			SiteGenerator.density_at(s.galaxy_position, galaxy_seed))
		natural[i] = 1 if rc.x < rc.y else 0
		if rc.y > 0.0 and rc.x < rc.y * c.pool_ratio_max:
			pool.append([rc.x / rc.y, i])
	pool.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	# Step 2: pair in rank order with the best-ranked free partner in the distance window.
	var cell := maxf(c.pair_distance_max, 1.0)
	var grid: Dictionary = {}   # Vector2i → Array of ranks
	for r in pool.size():
		var key := _cell(cat[pool[r][1]].galaxy_position, cell)
		if not grid.has(key):
			grid[key] = []
		grid[key].append(r)
	var taken := PackedByteArray()
	taken.resize(pool.size())
	if c.pair_distance_min <= StarField.get_config().base_jump_range:
		push_warning("[GateNetwork] pair_distance_min must exceed base_jump_range (system-sites_gate.md §3)")
	var lo2 := c.pair_distance_min * c.pair_distance_min
	var hi2 := c.pair_distance_max * c.pair_distance_max
	var made := 0
	for r in pool.size():
		if made >= c.jump_gate_pairs:
			break
		if taken[r]:
			continue
		var p := cat[pool[r][1]].galaxy_position
		var k := _cell(p, cell)
		var best := -1
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for o: int in grid.get(k + Vector2i(dx, dz), []):
					if o == r or taken[o] or (best >= 0 and o > best):
						continue
					var d2 := p.distance_squared_to(cat[pool[o][1]].galaxy_position)
					if d2 >= lo2 and d2 <= hi2:
						best = o
		if best < 0:
			continue
		taken[r] = 1
		taken[best] = 1
		var a := cat[pool[r][1]].system_id
		var b := cat[pool[best][1]].system_id
		_partner[a] = b
		_partner[b] = a
		made += 1
	# Step 3: ancient gates in unpopulated systems, at least ancient_min_separation apart.
	var start := SiteGenerator.start_systems(galaxy_seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(galaxy_seed) + "/ancient_gates")
	var sep2 := c.ancient_min_separation * c.ancient_min_separation
	var at: Array[Vector3] = []
	for _t in c.ancient_tries:
		if _ancient.size() >= c.ancient_gates or cat.is_empty():
			break
		var i := rng.randi_range(0, cat.size() - 1)
		var s := cat[i]
		if natural[i] or _partner.has(s.system_id) or s.system_id in start:
			continue
		if at.any(func(q: Vector3) -> bool: return q.distance_squared_to(s.galaxy_position) < sep2):
			continue
		at.append(s.galaxy_position)
		_ancient.append(s.system_id)
		# Code (system-sites_ancient_gate.md §4): the position in glyphs; unique by the step (checked in the tests).
		var code := encode_position(s.galaxy_position)
		if code == "" or _system_of.has(code):
			push_warning("[GateNetwork] ancient gate code clash or out of grid: %s %s" % [s.system_id, code])
		_code_of[s.system_id] = code
		_system_of[code] = s.system_id
	_add_authored()


## Authored systems with a gate (SystemData.jump_gate_partner / ancient_gate, system-start_systems.md 9b):
## added after the galaxy pass in their own tables, so a test pairing is seed independent and the
## generated counts keep.
static func _add_authored() -> void:
	var ids: Array = ContentRegistry.systems.keys()
	ids.sort()
	for id: String in ids:
		var d: SystemData = ContentRegistry.systems[id]
		var sid := StringName(id)
		if d.jump_gate_partner != "":
			_a_partner[sid] = StringName(d.jump_gate_partner)
			_a_partner[StringName(d.jump_gate_partner)] = sid
		if d.ancient_gate:
			var pos := Vector3(float(d.galaxy_position[0]), float(d.galaxy_position[1]), float(d.galaxy_position[2]))
			var code := encode_position(pos)
			if code == "" or _system_of.has(code) or _a_system_of.has(code):
				push_warning("[GateNetwork] authored ancient gate code clash or out of grid: %s %s" % [id, code])
				continue
			_a_code_of[sid] = code
			_a_system_of[code] = sid


static func _cell(p: Vector3, size: float) -> Vector2i:
	return Vector2i(floori(p.x / size), floori(p.z / size))
