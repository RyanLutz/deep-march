class_name ZoneField
extends RefCounted

## The field of one hazard zone (system-sites_hazard.md): `intensity(p)` for a radiation zone,
## `density(p)` for a gas cloud. Pure data and maths, no nodes: the server (HazardZone) and the
## client (HazardFeel) build the same field from the same dictionary, so both agree on a point.
## The falloff is stored as samples (a Curve does not travel over the net): x = 1 - d / radius_m.

var center: Vector3 = Vector3.ZERO
var radius_m: float = 1000.0
var warn_factor: float = 1.0
var falloff: PackedFloat32Array = PackedFloat32Array([0.0, 1.0])
var noise: FastNoiseLite = null
var contrast: float = 1.0


## `e`: a zone entry or a mirrored zone dictionary. `falloff` is a Curve or an array of samples.
static func from_dict(e: Dictionary) -> ZoneField:
	var f := ZoneField.new()
	var c = e.get("center", [0.0, 0.0])
	f.center = c if c is Vector3 else Vector3(float(c[0]), 0.0, float(c[1]))
	f.radius_m = float(e.get("radius_m", 1000.0))
	f.warn_factor = float(e.get("warn_factor", 1.0))
	var fo = e.get("falloff")
	if fo is Curve:
		f.falloff = bake(fo as Curve, int(e.get("falloff_samples", 33)))
	elif fo is PackedFloat32Array and (fo as PackedFloat32Array).size() >= 2:
		f.falloff = fo
	var n: Dictionary = e.get("noise", {})
	if not n.is_empty():
		f.noise = FastNoiseLite.new()
		f.noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		f.noise.seed = int(n.get("seed", 0))
		f.noise.frequency = float(n.get("frequency", 0.001))
		f.noise.fractal_octaves = int(n.get("octaves", 3))
		f.contrast = float(n.get("contrast", 1.0))
	return f


static func bake(curve: Curve, samples: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in samples:
		out.append(curve.sample(float(i) / float(samples - 1)))
	return out


## Dictionary for the mirrored signal: the falloff goes as samples.
func to_dict() -> Dictionary:
	return {"center": center, "radius_m": radius_m, "warn_factor": warn_factor, "falloff": falloff}


## Distance on the play plane from the centre.
func distance(p: Vector3) -> float:
	return sqrt(pow(p.x - center.x, 2.0) + pow(p.z - center.z, 2.0))


## 0 outside `radius_m`, 1 at the centre, along the falloff.
func intensity(p: Vector3) -> float:
	var d := distance(p)
	if d >= radius_m:
		return 0.0
	var x := (1.0 - d / radius_m) * float(falloff.size() - 1)
	var i := mini(int(x), falloff.size() - 2)
	return clampf(lerpf(falloff[i], falloff[i + 1], x - float(i)), 0.0, 1.0)


## Gas density 0..1: noise x envelope. Without noise settings the envelope alone.
func density(p: Vector3) -> float:
	var env := intensity(p)
	if noise == null or env <= 0.0:
		return env
	var n := clampf(noise.get_noise_2d(p.x, p.z) * 0.5 + 0.5, 0.0, 1.0)
	return clampf((n - 0.5) * contrast + 0.5, 0.0, 1.0) * env


## True between `radius_m` and `radius_m x warn_factor` (client sound band).
func in_warning(p: Vector3) -> bool:
	var d := distance(p)
	return d >= radius_m and d < radius_m * warn_factor
