extends Resource
class_name ProjectileDefinition

## Projectile data (system-projectile_data.md): everything after a shot starts. A beam is a projectile that
## hits at once. One folder per projectile: content/projectiles/<id>/projectile.tres.

@export_group("Identity")
## Equal to the folder name.
@export var id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var faction: String = ""
@export var tier: int = 1
## Empty: only for a weapon that cannot change its projectile.
@export var ammo_type: String = ""
## Price, hold space and mass of one round.
@export var price: int = 0
@export var volume: float = 0.0
@export_file("*.glb") var model: String = ""
@export_file("*.png") var icon: String = ""

@export_group("Movement")
@export_enum("instant", "coast", "thrust", "arc") var movement: String = "coast"
## The ship speed is added.
@export var launch_speed: float = 0.0
## Instant: length of the beam. Coast and thrust: useful range for the AI; it does not end the projectile.
@export var range: float = 500.0
## Instant only: width of the beam (m), for the hit and the look. 0: a line hit; the look uses `beam.width`.
@export var beam_width: float = 0.0
## Coast and thrust: the push on a hit comes from mass and speed. A round in the hold has this mass.
@export var mass: float = 0.0
## Instant only: push of the beam (N; one shot pushes for one physics tick).
@export var impact_force: float = 0.0
@export var thrust: float = 0.0
@export var burn_time: float = 0.0
@export var turn_torque: float = 0.0
## Limit under thrust.
@export var max_speed: float = 0.0

@export_group("Arc")
## Start speed of the two ends (m/s). The middle has `launch_speed`.
@export var arc_end_speed: float = 0.0
## Full angle (degrees) between the directions of the ends.
@export var arc_degrees: float = 90.0
## How fast all points slow down (1/s). 0: constant speed.
@export var arc_drag: float = 0.0
## Thickness of the band (m) at the start and at the end of its life.
@export var arc_thickness: float = 0.0
@export var arc_thickness_end: float = 0.0
## Share of its life after which the look fades.
@export_range(0.0, 1.0) var arc_fade_start: float = 0.5
## Straight pieces of the curve.
@export_range(2, 64) var arc_segments: int = 24
## Places along the band that play the `trail` effect (visual only).
@export_range(2, 32) var arc_effect_points: int = 5

@export_group("Guidance")
@export_enum("none", "cursor", "target") var guidance: String = "none"
## Full angle (degrees) around the flight direction in which a target can be found.
@export var lock_cone: float = 60.0
@export var guidance_delay: float = 0.0
@export_enum("straight", "reacquire", "self-destruct") var lost_target: String = "straight"
## Chance to keep the guidance against a jammer. 1: cannot be jammed.
@export_range(0.0, 1.0) var jam_resistance: float = 0.0

@export_group("Triggers")
@export var triggers: Array[ProjectileTrigger] = []

@export_group("Defense")
## 0: cannot be hit.
@export var hit_points: float = 0.0
@export var hit_radius: float = 0.0
## How easy turrets and sensors see it. Nothing reads it yet.
@export var signature: float = 0.0
## Its impact and proximity triggers also act on projectiles.
@export var hits_projectiles: bool = false
## Damage type id -> multiplier of the damage it takes. Missing: 1.
@export var damage_multipliers: Dictionary[String, float] = {}

@export_group("Ammunition and Cost")
## False for energy projectiles.
@export var uses_ammo: bool = false
@export var power_multiplier: float = 1.0
@export var heat_multiplier: float = 1.0
@export var pellet_count: int = 1
@export var pellet_spread: float = 0.0

@export_group("Effects")
## Diameter (m) of the glow at the muzzle at full charge. 0: none.
@export var charge_glow: float = 0.0
@export var charge_glow_color: Color = Color(1.0, 0.85, 0.3)
## Effect slots: a composite and the values that this projectile overrides (system-effects.md §4).
@export var beam: BeamSlot = null
## The projectile itself; not for `instant`. Empty: nothing to see.
@export var body: EffectSlot = null
@export var trail: EffectSlot = null
@export var muzzle_flash: EffectSlot = null
@export var fire_sound: AudioStream = null

@export_group("")
## Content for tests and the weapon lab only: placeholder numbers, no shop.
@export var test_data: bool = false


## Triggers of an impact on `surface`: its own ones, else the "any" ones.
func impact_triggers(surface: String) -> Array[ProjectileTrigger]:
	var own: Array[ProjectileTrigger] = []
	var any: Array[ProjectileTrigger] = []
	for t in triggers:
		if t != null and t.condition == "impact":
			if t.surface == surface:
				own.append(t)
			elif t.surface == "any":
				any.append(t)
	return any if own.is_empty() else own


## The first impact result of `kind` on `surface`, or null.
func impact_result(kind: String, surface: String) -> ProjectileResult:
	for t in impact_triggers(surface):
		for r in t.results:
			if r.kind == kind:
				return r
	return null


## Damage points of one hit on `surface`, each scaled by `scale_of.call(damage type id)`.
func impact_damage(surface: String, scale_of: Callable) -> float:
	var sum := 0.0
	for t in impact_triggers(surface):
		for r in t.results:
			if r.kind == "damage":
				sum += r.amount * float(scale_of.call(r.damage_type))
	return sum


## What a hit on `surface` does to the shot: "cable", "attach", "reflect", "pierce" or "end".
func fate(surface: String) -> String:
	if cable() != null:
		return "cable"   # TetherService flies a hook on from here
	for kind: String in ["attach", "reflect", "pierce"]:
		if impact_result(kind, surface) != null:
			return kind
	return "end"


## The cable of a hook, or null.
func cable() -> CableData:
	for t in triggers:
		for r in t.results:
			if r.kind == "attach" and r.cable != null:
				return r.cable
	return null


## The first `mine` result, or null.
func mining() -> ProjectileResult:
	for t in triggers:
		for r in t.results:
			if r.kind == "mine":
				return r
	return null


## Seconds until a `time` trigger ends it (INF: none).
func life() -> float:
	var out := INF
	for t in triggers:
		if t.condition == "time" and t.has_result("end"):
			out = minf(out, t.value)
	return out


## Place of point `u` (-1 to 1: from end to end) of an arc after `age` seconds, from its start; forward is -Z.
func arc_point(u: float, age: float) -> Vector3:
	var gone := (1.0 - exp(-arc_drag * age)) / arc_drag if arc_drag > 0.0 else age
	return Vector3.FORWARD.rotated(Vector3.UP, u * deg_to_rad(arc_degrees) * 0.5) * lerpf(launch_speed, arc_end_speed, u * u) * gone


func arc_thickness_at(age: float) -> float:
	return lerpf(arc_thickness, arc_thickness_end, clampf(age / life(), 0.0, 1.0))


## Data errors (system-projectile_data.md §5 rules).
func errors() -> Array[String]:
	var out: Array[String] = []
	if movement != "instant" and life() == INF:
		out.append("a %s projectile needs a time trigger with end" % movement)
	if movement == "thrust" and (mass <= 0.0 or thrust <= 0.0):
		out.append("a thrust projectile needs mass and thrust")
	if movement == "arc":
		if launch_speed <= 0.0 or minf(arc_thickness, arc_thickness_end) <= 0.0:
			out.append("an arc projectile needs launch_speed and thickness")
		if triggers.any(func(t: ProjectileTrigger) -> bool: return t.condition != "impact" and not (t.condition == "time" and t.has_result("end"))):
			out.append("an arc projectile uses only impact triggers and a time trigger with end")
	for t in triggers:
		if t.condition in ["time", "distance", "proximity", "interval"] and t.value <= 0.0:
			out.append("%s trigger needs a value" % t.condition)
		if t.condition == "impact" and t.surface != "any" and ContentRegistry.get_surface(t.surface) == null:
			out.append("unknown surface '%s'" % t.surface)
		for r in t.results:
			if r.kind in ["damage", "explode"] and r.damage_type != "" and ContentRegistry.get_damage_type(r.damage_type) == null:
				out.append("unknown damage type '%s'" % r.damage_type)
			if r.kind == "spawn" and ContentRegistry.get_projectile(r.projectile) == null:
				out.append("unknown projectile '%s'" % r.projectile)
			if r.kind in ["attach", "reflect", "pierce"] and t.condition != "impact":
				out.append("%s needs an impact" % r.kind)
	return out
