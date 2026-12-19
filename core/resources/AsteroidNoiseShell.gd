extends Resource
class_name AsteroidNoiseShell

## Two noise layers and a blend for one asteroid shell (system-asteroids.md "Noise layers").
## Field and the lab both call value(), so there is one code path.

enum Blend { ADD, MULTIPLY, MAX, MIN }

@export var layer_a: AsteroidNoiseLayer = AsteroidNoiseLayer.new()
@export var layer_b: AsteroidNoiseLayer = AsteroidNoiseLayer.new()
## add: a + s b. multiply: a x lerp(1, 0.5 + 0.5 n_b, s) (b is a 0..1 mask, its amplitude is not used).
## max / min: lerp(a, max(a, b), s).
@export var blend: Blend = Blend.ADD
@export_range(0.0, 1.0, 0.01) var blend_strength: float = 1.0


## Shell with the two layers set (used for the defaults that reproduce the first asteroid look).
static func make(a: AsteroidNoiseLayer, b: AsteroidNoiseLayer) -> AsteroidNoiseShell:
	var s := AsteroidNoiseShell.new()
	s.layer_a = a
	s.layer_b = b
	return s


static func layer(freq: float, amp: float, octaves: int = 5, fractal_type: AsteroidNoiseLayer.Fractal = AsteroidNoiseLayer.Fractal.FBM) -> AsteroidNoiseLayer:
	var l := AsteroidNoiseLayer.new()
	l.frequency = freq
	l.amplitude = amp
	l.fractal = fractal_type
	l.octaves = octaves
	return l


## Most the shell can move the surface: |amp_a| + |amp_b| (a bound for every blend).
func bound() -> float:
	return absf(layer_a.amplitude) + absf(layer_b.amplitude)


## Shell result at p with the two noise objects made by the layers' make_noise().
func value(p: Vector3, noise_a: FastNoiseLite, noise_b: FastNoiseLite) -> float:
	var va := layer_a.value(noise_a, p)
	var s := blend_strength
	match blend:
		Blend.ADD:
			if layer_b.amplitude == 0.0 or s == 0.0:
				return va
			return va + s * layer_b.value(noise_b, p)
		Blend.MULTIPLY:
			return va * lerpf(1.0, 0.5 + 0.5 * layer_b.shaped(noise_b, p), s)
		Blend.MAX:
			return lerpf(va, maxf(va, layer_b.value(noise_b, p)), s)
		Blend.MIN:
			return lerpf(va, minf(va, layer_b.value(noise_b, p)), s)
	return va
