extends Resource
class_name WorldConfig

## Typed resource for world configuration. Replaces raw JSON world_config.

# ─── Asteroid HP & Scale ────────────────────────────────────────────────────────
@export var asteroid_hp: Dictionary = {}
## Diameter range in metres per tier: tier -> [min, max] (system-asteroids.md "Size").
@export var asteroid_size: Dictionary = {}
## Equal steps over the range, ends included (the collision shapes are shared per step).
@export_range(1, 12) var asteroid_size_steps: int = 5
## Health = asteroid_hp[tier] x (diameter / middle of the range) ^ this. 3 = volume.
@export_range(0.0, 4.0, 0.1) var asteroid_hp_exponent: float = 3.0


## Diameter of the asteroid of `tier` with size step hash `pick` (same on every peer).
func asteroid_diameter(tier: String, pick: int) -> float:
	var r: Array = asteroid_size.get(tier, [10.0, 10.0])
	var lo := float(r[0])
	var hi := float(r[1])
	if asteroid_size_steps <= 1:
		return (lo + hi) * 0.5
	return lerpf(lo, hi, float(posmod(hash([pick, 17]), asteroid_size_steps)) / float(asteroid_size_steps - 1))


## Health of an asteroid of `tier` and `diameter`.
func asteroid_health(tier: String, diameter: float) -> float:
	var r: Array = asteroid_size.get(tier, [10.0, 10.0])
	var mid := (float(r[0]) + float(r[1])) * 0.5
	return float(asteroid_hp.get(tier, 100.0)) * pow(diameter / maxf(mid, 0.001), asteroid_hp_exponent)

# ─── Debris (asteroid break-up fragments) ────────────────────────────────────────
@export var debris: Dictionary = {}

# ─── Galaxy Data (procedural generation) ────────────────────────────────────────
@export var galaxy_data: GalaxyDataConfig = null

# ─── Galaxy Scene (3D presentation) ───────────────────────────────────────────────
@export var galaxy_scene: GalaxySceneConfig = null

# ─── Galaxy Map Camera (interaction in map mode only) ─────────────────────────────
@export var galaxy_camera: GalaxyMapCameraConfig = null

# ─── Orchestrator ───────────────────────────────────────────────────────────────
@export var orchestrator: Dictionary = {}

# ─── Locations + warp (system-locations.md §4.2, system-warp_transition.md §6) ───
@export var locations: LocationsConfig = null
@export var warp: WarpConfig = null
## Sites (system-sites.md §4.3).
@export var sites: SitesConfig = null

# ─── Net / command path (system-netcode.md §6) ─────────────────────────────────────
@export var net: NetConfig = null
