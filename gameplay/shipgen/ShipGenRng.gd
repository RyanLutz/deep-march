class_name ShipGenRng

## Own PRNG for the ship generator (system-shipgen §12): PCG32 (O'Neill, pcg32_random_r) and a
## FNV-1a 32-bit hash. Same numbers on every Godot version, unlike RandomNumberGenerator.
## Method names must not match global functions: inside this class a call to randf() runs
## Godot's global randf(), not a method of the same name.
## GDScript int is signed 64-bit: multiplication wraps, and >> keeps the sign, so _shr masks.

const MULT := 6364136223846793005
const MASK32 := 0xFFFFFFFF
const FNV_OFFSET := 2166136261
const FNV_PRIME := 16777619

var _state := 0
var _inc := 0


## seed: 32-bit value. stream: which sequence (any int); streams with one seed do not overlap.
func _init(seed: int, stream: int = 0) -> void:
	_inc = (stream << 1) | 1
	_next()
	_state += seed
	_next()


## Sub-stream by name, so a new pick in one part does not move the picks of the other parts.
static func named(seed: int, stream_name: String) -> ShipGenRng:
	return ShipGenRng.new(seed, fnv(stream_name))


static func fnv(text: String) -> int:
	var h := FNV_OFFSET
	for b in text.to_utf8_buffer():
		h = ((h ^ b) * FNV_PRIME) & MASK32
	return h


static func _shr(x: int, n: int) -> int:
	return (x >> n) & ((1 << (64 - n)) - 1) if n > 0 else x


func _next() -> int:
	var old := _state
	_state = old * MULT + _inc
	var xs := (_shr(_shr(old, 18) ^ old, 27)) & MASK32
	var rot := _shr(old, 59)
	return ((xs >> rot) | (xs << ((32 - rot) & 31))) & MASK32


func next_u32() -> int:
	return _next()


## [0, 1)
func next_float() -> float:
	return _next() / 4294967296.0


func uniform(a: float, b: float) -> float:
	return a + (b - a) * next_float()


## a..b inclusive.
func int_range(a: int, b: int) -> int:
	return a + _next() % (b - a + 1)


func choice(items: Array) -> Variant:
	return items[_next() % items.size()]


## weights: value -> weight (template CHOICES). Keys are taken in sorted order, so the pick does
## not depend on how the .tres stored them.
func weighted(weights: Dictionary) -> Variant:
	var keys := weights.keys()
	keys.sort()
	var total := 0.0
	for k in keys:
		total += float(weights[k])
	var at := next_float() * total
	for k in keys:
		at -= float(weights[k])
		if at < 0:
			return k
	return keys[-1]
