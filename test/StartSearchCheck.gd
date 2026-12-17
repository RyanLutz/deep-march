extends Node

## Start search, population density map and start reach (system-sites.md §7, §8, S8;
## system-start_systems.md). Headless, prints [StartSearchCheck] lines and quits.
## Checks: density in [density_min, density_max] and not flat; the search is deterministic,
## returns a populated system with start_reach_min..max reachable systems for several seeds,
## a harder difficulty gives a lower populated chance; in search mode the start system gets a
## hub and the start location holds it. Prints timings and reach min / median / max from
## sol_start and 20 sampled systems; reach is symmetric over 500 pairs.
## Godot --headless --path . res://test/StartSearchCheck.tscn

@export var reach_samples: int = 20

var _ok := true


func _ready() -> void:
	var cfg := SiteGenerator.config()
	var gs := StarField.get_galaxy_seed()
	var cat := StarField.get_destinations()

	# Density map.
	var t := Time.get_ticks_usec()
	var lo := 9.0
	var hi := -9.0
	for star in cat:
		var d := SiteGenerator.density_at(star.galaxy_position, gs)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	_log("density: %d systems in %.1f ms, min %.3f max %.3f" % [cat.size(), (Time.get_ticks_usec() - t) / 1000.0, lo, hi])
	_check("density in range", lo >= cfg.density_min - 0.0001 and hi <= cfg.density_max + 0.0001, "")
	_check("density not flat", hi - lo > 0.5, "")

	# Search: deterministic, timed, populated, reach.
	for seed in [gs, 1, 2]:
		t = Time.get_ticks_usec()
		var easy := SiteGenerator.find_start(seed, 0.0)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		var hard := SiteGenerator.find_start(seed, 1.0)
		_check("seed %d deterministic" % seed, SiteGenerator.find_start(seed, 0.0) == easy, "")
		var ce := _chance(easy, seed)
		var ch := _chance(hard, seed)
		_log("seed %d: easy %s (chance %.4f, reach %d) in %.0f ms; hard %s (chance %.4f, reach %d)" % [
			seed, easy, ce.y, SiteGenerator.reach_count(StarField.record_for(easy)), ms,
			hard, ch.y, SiteGenerator.reach_count(StarField.record_for(hard))])
		for id in [easy, hard]:
			var n := SiteGenerator.reach_count(StarField.record_for(id))
			_check("seed %d %s populated" % [seed, id], _chance(id, seed).x < _chance(id, seed).y, "")
			_check("seed %d %s reach in range" % [seed, id], n >= cfg.start_reach_min and n <= cfg.start_reach_max, "%d" % n)
		_check("seed %d harder start has a lower chance" % seed, ch.y < ce.y, "")

	# Search mode: forced populated, hub, start location.
	var saved := SiteGenerator._orch.duplicate()
	SiteGenerator._orch["start_mode"] = "search"
	var start := SiteGenerator.start_system(gs)
	_check("search start populated (rule 9)", SiteGenerator.is_populated(String(start), gs,
		String(StarField.record_for(start).star_type)), String(start))
	var loc := LocationDirectory.get_definition(SiteGenerator.start_location(start))
	var hub := loc != null and loc.sites.any(_is_hub)
	_check("search start location has a hub", hub, String(loc.id) if loc else "none")
	_check("hub location has an owner", loc != null and loc.faction != &"", String(loc.faction) if loc else "")
	# Several starts (start_systems.md): count, spacing, reach, populated, determinism, hubs with the role.
	var starts := SiteGenerator.start_systems(gs)
	t = Time.get_ticks_usec()
	_log("starts: %s in %.0f ms" % [starts, (Time.get_ticks_usec() - t) / 1000.0])
	_check("start count 3 to 6", starts.size() >= 3 and starts.size() <= 6, "%d" % starts.size())
	_check("first start is start_system", starts[0] == start and starts[0] == SiteGenerator.find_start(gs, 0.0), "")
	SiteGenerator._start_cache.clear()
	_check("starts deterministic", SiteGenerator.start_systems(gs) == starts, "")
	var spaced := true
	for a in starts.size():
		var ra := StarField.record_for(starts[a])
		var n := SiteGenerator.reach_count(ra)
		_check("start %s reach and populated" % starts[a], n >= cfg.start_reach_min and n <= cfg.start_reach_max
			and SiteGenerator.is_populated(String(starts[a]), gs, String(ra.star_type)), "%d" % n)
		for b in range(a + 1, starts.size()):
			spaced = spaced and ra.galaxy_position.distance_to(StarField.record_for(starts[b]).galaxy_position) >= cfg.start_min_spacing
		var hl := LocationDirectory.get_definition(SiteGenerator.start_location(starts[a]))
		var role := SiteGenerator.start_hub_role(hl)
		_check("start %s hub location has the market and repair role" % starts[a],
			role != &"" and ContentRegistry.station_roles.has(role) and not LocationSpawner.tables_of(hl).filter(
				func(e: Dictionary) -> bool: return e.get("first_role", &"") == role).is_empty(), String(role))
	_check("starts spaced apart", spaced, "")
	# Crowded fallback.
	var lim := cfg.start_crowded_limit
	_check("assign: empty goes to the first", SiteGenerator.assign_start(gs, {}) == starts[0], "")
	_check("assign: first crowded goes to the second", SiteGenerator.assign_start(gs, {starts[0]: lim}) == starts[1], "")
	_check("assign: below the limit stays", SiteGenerator.assign_start(gs, {starts[0]: lim - 1}) == starts[0], "")
	var full := {}
	for id in starts:
		full[id] = lim
	full[starts[2]] = lim - 0   # all crowded: the least crowded wins, first on a tie
	full[starts[1]] = lim
	_check("assign: all crowded gives the first", SiteGenerator.assign_start(gs, full) == starts[0], "")
	full[starts[1]] = lim - 0
	full[starts[3 if starts.size() > 3 else 2]] = lim + 1
	full[starts[0]] = lim + 2
	_check("assign: all crowded gives the least crowded", SiteGenerator.assign_start(gs, full) == starts[1], "")
	# Authored mode: one start, the authored system.
	SiteGenerator.set_start_mode("authored")
	_check("authored mode has one start", SiteGenerator.start_systems(gs) == [&"sol_start"], "")
	# Friend join: the joiner spawns in the host ship's location (LocationManager._on_peer_joined); no code
	# picks a start for it, so a friend's system is kept by construction (live check: HostedSessionTest).
	SiteGenerator._orch = saved
	SiteGenerator._start_cache.clear()

	# Forced hub: a populated system's locations with their large stations removed get one back.
	var locs: Array[LocationDefinition] = []
	for d in LocationDirectory.get_system(SiteGenerator.find_start(gs, 1.0)):
		var c: LocationDefinition = d.duplicate()
		c.sites = d.sites.filter(func(st: Dictionary) -> bool:
			return not _is_hub(st))
		locs.append(c)
	SiteGenerator._ensure_start_hub(locs, gs, cfg)
	var hubs := 0
	for c in locs:
		hubs += c.sites.filter(_is_hub).size()
	_check("forced hub added once", hubs == 1, "%d" % hubs)

	# Reach from sol_start and sampled systems (report).
	var counts: Array = [SiteGenerator.reach_count(StarField.record_for(&"sol_start"))]
	var rng := RandomNumberGenerator.new()
	rng.seed = gs
	for i in reach_samples:
		counts.append(SiteGenerator.reach_count(cat[rng.randi_range(0, cat.size() - 1)]))
	_log("reach: sol_start %d; %d systems min %d median %d max %d" % [counts[0], counts.size(),
		counts.min(), _median(counts), counts.max()])
	_check("sol_start reach 3 to 6", counts[0] >= cfg.start_reach_min and counts[0] <= cfg.start_reach_max, "%d" % counts[0])

	# Reach is symmetric (system-galaxy_map.md §11): 500 pairs, B a random catalog star or a point
	# at 0.5 to 1.5 jump ranges from A (so about half the pairs are near the edge and in range).
	var asym := 0
	var in_range := 0
	for i in 500:
		var a := cat[rng.randi_range(0, cat.size() - 1)]
		var b := cat[rng.randi_range(0, cat.size() - 1)]
		if i % 2 == 0:
			b = SFStarRecord.new()
			var dir := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			b.galaxy_position = a.galaxy_position + dir * StarField.jump_range_for(a) * rng.randf_range(0.5, 1.5)
		asym += 1 if a.can_reach(b) != b.can_reach(a) else 0
		in_range += 1 if a.can_reach(b) else 0
	_check("reach symmetric over 500 pairs (%d in range)" % in_range, asym == 0 and in_range > 0, "%d asymmetric" % asym)

	_log("RESULT %s" % ("PASS" if _ok else "FAIL"))
	get_tree().quit()


func _chance(id: StringName, seed: int) -> Vector2:
	var rec := StarField.record_for(id)
	return SiteGenerator._roll_chance(String(id), seed, String(rec.star_type),
		SiteGenerator.density_at(rec.galaxy_position, seed))


func _is_hub(st: Dictionary) -> bool:
	var d: SiteDefinition = ContentRegistry.sites.get(String(st.site_id))
	return d != null and d.category == "station" and d.size_class == "large"


func _median(a: Array) -> int:
	var s := a.duplicate()
	s.sort()
	return s[s.size() / 2]


func _check(name: String, ok: bool, detail: String) -> void:
	_ok = _ok and ok
	_log("%s %s %s" % ["PASS" if ok else "FAIL", name, detail])


func _log(msg: String) -> void:
	print("[StartSearchCheck] ", msg)
