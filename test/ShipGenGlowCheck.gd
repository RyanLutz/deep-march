extends Node

## Headless check of the shader glow data (system-shipgen.md §12 decision 10): every seed gives a
## pattern that fits the shader arrays and has finite points.
## Run: Godot --headless --path . res://test/ShipGenGlowCheck.tscn

const TEMPLATE := "res://content/ships/sol/zenith/template.tres"
const SEEDS := 100


func _ready() -> void:
	var tpl: ShipGenTemplate = load(TEMPLATE)
	var failed := 0
	var most := 0
	for seed in SEEDS:
		var genome: Dictionary = ZenithGenome.pick(tpl, seed, 0)
		var p := ZenithBuilder.prepare(ShipGen.params(tpl, genome))
		var pattern := NoseGlow.pattern(p)
		if pattern.is_empty():
			continue # a try with no shape is re-rolled by ShipGen
		var a: PackedVector4Array = pattern.pattern_a
		var ends: PackedInt32Array = pattern.pattern_end
		most = maxi(most, a.size())
		var ok := a.size() > 0 and a.size() <= NoseGlow.MAX_SEGMENTS \
				and ends[int(pattern.pattern_shapes) - 1] == a.size()
		for v in a:
			ok = ok and v.is_finite()
		if not ok:
			failed += 1
			print("FAIL seed %d: %d segments, ends %s" % [seed, a.size(), ends])
	print("SUMMARY %s  %d seeds, most segments %d" % ["FAIL" if failed else "PASS", SEEDS, most])
	get_tree().quit(1 if failed else 0)
