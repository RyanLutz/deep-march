extends Node

## Headless check: seed to ship for the Sol Zenith. PCG32 against the reference outputs, then
## SEEDS seeds: tries used, build time, and each ship built twice must give the same arrays.
## Run: Godot --headless --path . res://test/ShipGenSeedCheck.tscn [-- --seeds N]

const TEMPLATE := "res://content/ships/sol/zenith/template.tres"
const SEEDS := 25
const WATCHDOG_SEC := 600.0
# pcg32 demo: srandom(42, 54), first outputs (O'Neill, pcg-c-basic)
const PCG_REF := [0xa15c02b7, 0x7b47f409, 0xba1d3330, 0x83d2f293, 0xbfa4784b, 0xcbed606e]

var _fail := false


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SEC).timeout.connect(func(): print("SUMMARY FAIL (watchdog)"); get_tree().quit(2))
	var r := ShipGenRng.new(42, 54)
	var got := []
	for i in PCG_REF.size():
		got.append(r.next_u32())
	if got != PCG_REF:
		_fail = true
	print("pcg32 ", "ok" if got == PCG_REF else "FAIL %s" % str(got.map(func(x): return "%x" % x)))

	var count := SEEDS
	var args := OS.get_cmdline_user_args()
	if args.has("--seeds"):
		count = int(args[args.find("--seeds") + 1])
	var raw: Array = []   # --list 101,202: these seeds as they are
	if args.has("--list"):
		raw = Array(args[args.find("--list") + 1].split(",")).map(func(x): return int(x))
		count = raw.size()
	var tpl: ShipGenTemplate = load(TEMPLATE)
	var times: Array[float] = []
	var heroes := 0
	for i in count:
		var seed: int = raw[i] if not raw.is_empty() else ShipGen.variant_seed(1, "test", "sol", "zenith", tpl.version) ^ i
		var t0 := Time.get_ticks_usec()
		var a := ShipGen.build(tpl, seed)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		times.append(ms)
		var b := ShipGen.build(tpl, seed)
		var same := _digest(a) == _digest(b)
		if not same:
			_fail = true
		if a.attempt < 0:
			heroes += 1
		var g: Dictionary = a.genome
		print("seed %d  try %d  %.0f ms  style %s round %.2f thr %d  blades %d legs %s  %s" % [i, a.attempt, ms,
				g.ENGINE_STYLE, g.ENGINE_ROUND, (g.THRUSTERS as Array).size(), g.HALO_BLADES, g.HALO_LEGS,
				"same" if same else "DIFFERENT"])
		print("  genome ", JSON.stringify(g, "", true))
	times.sort()
	print("time ms: median %.0f  max %.0f   base-ship fallbacks %d" % [times[times.size() / 2], times[-1], heroes])
	print("SUMMARY FAIL" if _fail else "SUMMARY PASS")
	get_tree().quit(1 if _fail else 0)


static func _digest(result: Dictionary) -> int:
	var bytes := PackedByteArray()
	var parts: Dictionary = result.parts
	var names := parts.keys()
	names.sort()
	for n: String in names:
		var part: MeshWriter.Part = parts[n]
		bytes.append_array(part.verts.to_byte_array())
		for f in part.faces:
			bytes.append_array(f.to_byte_array())
		bytes.append_array(part.codes)
	return hash(bytes)
