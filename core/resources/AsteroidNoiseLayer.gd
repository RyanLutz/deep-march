extends Resource
class_name AsteroidNoiseLayer

## One noise layer of an asteroid shell (system-asteroids.md "Noise layers"). Value v = shaped noise x amplitude.
## Read only while meshes build on worker threads: each Field builds its own FastNoiseLite from it.

enum NoiseType { SIMPLEX_SMOOTH, SIMPLEX, PERLIN, CELLULAR, VALUE, VALUE_CUBIC }
enum Fractal { NONE, FBM, RIDGED, PING_PONG }
## billow = 2|n| - 1, ridge = 1 - 2|n|.
enum Shaping { NONE, BILLOW, RIDGE }
## distance2_sub = distance to the cell edge (cracks).
enum CellularReturn { CELL_VALUE, DISTANCE, DISTANCE2, DISTANCE2_SUB }

const _TYPES: Array[int] = [FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.TYPE_SIMPLEX, FastNoiseLite.TYPE_PERLIN,
		FastNoiseLite.TYPE_CELLULAR, FastNoiseLite.TYPE_VALUE, FastNoiseLite.TYPE_VALUE_CUBIC]
const _FRACTALS: Array[int] = [FastNoiseLite.FRACTAL_NONE, FastNoiseLite.FRACTAL_FBM, FastNoiseLite.FRACTAL_RIDGED,
		FastNoiseLite.FRACTAL_PING_PONG]
const _RETURNS: Array[int] = [FastNoiseLite.RETURN_CELL_VALUE, FastNoiseLite.RETURN_DISTANCE,
		FastNoiseLite.RETURN_DISTANCE2, FastNoiseLite.RETURN_DISTANCE2_SUB]

@export var noise_type: NoiseType = NoiseType.SIMPLEX_SMOOTH
@export var fractal: Fractal = Fractal.FBM
## Fractal octaves (ignored with fractal none).
@export_range(1, 6) var octaves: int = 5
@export_range(0.0, 1.0, 0.01) var gain: float = 0.5
@export_range(1.0, 4.0, 0.05) var lacunarity: float = 2.0
@export_range(0.1, 16.0, 0.05) var frequency: float = 1.4
## Size of the displacement (unit asteroid) of this layer. Negative flips it.
@export_range(-0.5, 1.0, 0.005) var amplitude: float = 0.1
@export var shaping: Shaping = Shaping.NONE
## Cellular only.
@export var cellular_return: CellularReturn = CellularReturn.CELL_VALUE
@export_range(0.0, 1.0, 0.01) var cellular_jitter: float = 1.0


func make_noise(noise_seed: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = _TYPES[noise_type] as FastNoiseLite.NoiseType
	n.fractal_type = _FRACTALS[fractal] as FastNoiseLite.FractalType
	n.fractal_octaves = octaves
	n.fractal_gain = gain
	n.fractal_lacunarity = lacunarity
	n.frequency = frequency
	n.seed = noise_seed
	n.cellular_return_type = _RETURNS[cellular_return] as FastNoiseLite.CellularReturnType
	n.cellular_jitter = cellular_jitter
	return n


## Noise clamped to -1..1, then shaped (still -1..1).
func shaped(n: FastNoiseLite, p: Vector3) -> float:
	var v := clampf(n.get_noise_3dv(p), -1.0, 1.0)
	match shaping:
		Shaping.BILLOW:
			return 2.0 * absf(v) - 1.0
		Shaping.RIDGE:
			return 1.0 - 2.0 * absf(v)
	return v


func value(n: FastNoiseLite, p: Vector3) -> float:
	return shaped(n, p) * amplitude
