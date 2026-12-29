class_name Boarding
extends RefCounted

## Pure crew and boarding rules (system-crew/system-crew_and_boarding.md §3, §4). Shared by Ship, the
## server BoardingService, DockingService (hire) and the commander's OrderBoard. Writes no motion.

const CFG: BoardingConfig = preload("res://data/boarding_config.tres")


## {capacity, marines, required} from resolved ship stats and the size class.
static func limits(stats: Dictionary, size_class: StringName) -> Dictionary:
	var cap := int(CFG.crew_by_size.get(size_class, 0)) + int(stats.get("crew_capacity", 0))
	return {"capacity": cap, "marines": int(stats.get("marines", 0)),
		"required": maxi(ceili(cap * CFG.required_share), 1) if cap > 0 else 0}


## Full crew for `lim`.
static func full(lim: Dictionary) -> Dictionary:
	return {"sailors": int(lim.get("capacity", 0)), "marines": int(lim.get("marines", 0))}


static func heads(crew: Dictionary) -> int:
	return int(crew.get("sailors", 0)) + int(crew.get("marines", 0))


## `crew` cut to the limits (whole, non-negative heads).
static func clamp_crew(crew: Dictionary, lim: Dictionary) -> Dictionary:
	return {"sailors": clampi(int(crew.get("sailors", 0)), 0, int(lim.get("capacity", 0))),
		"marines": clampi(int(crew.get("marines", 0)), 0, int(lim.get("marines", 0)))}


## Reload and disruption recovery factor: 1 at crew_required or more, crew_effect_min near 0 crew.
static func factor(crew: Dictionary, lim: Dictionary) -> float:
	var req := int(lim.get("required", 0))
	var n := heads(crew)
	if req <= 0 or n >= req:
		return 1.0
	return lerpf(CFG.crew_effect_min, 1.0, float(n) / req)


## Crew 0 on a ship that has quarters.
static func derelict(crew: Dictionary, lim: Dictionary) -> bool:
	return int(lim.get("capacity", 0)) > 0 and heads(crew) == 0


## Default boarding party: every marine and every sailor above crew_required; one sailor when that is none.
static func default_party(crew: Dictionary, lim: Dictionary) -> Dictionary:
	var s := maxi(int(crew.get("sailors", 0)) - int(lim.get("required", 0)), 0)
	var m := int(crew.get("marines", 0))
	if s + m == 0 and int(crew.get("sailors", 0)) > 0:
		s = 1
	return {"sailors": s, "marines": m}


## "" when `ship` may board `target` now (the link is checked by the service), else the refusal reason.
static func boardable(ship: Ship, target: Ship) -> String:
	if target == null or int(target.crew_limits.get("capacity", 0)) <= 0 or target.faction == ship.faction:
		return "not_boardable"
	if target.active_shield() > 0.0:
		return "shielded"
	var engines := target.systems.state(&"engines")
	if engines == SystemDisruption.NORMAL and not target.is_derelict() \
			and (ship.linear_velocity - target.linear_velocity).length() >= CFG.max_relative_speed_mps:
		return "moving"
	return ""


static func strength(side: Dictionary) -> float:
	return int(side.get("sailors", 0)) * CFG.sailor_strength + int(side.get("marines", 0)) * CFG.marine_strength


## One fight round. Mutates `att` and `def` ({sailors, marines}); `rng` gives the chances.
static func fight_round(att: Dictionary, def: Dictionary, rng: RandomNumberGenerator) -> void:
	var casualties := maxi(1, roundi(CFG.round_loss_share * mini(heads(att), heads(def))))
	for i in casualties:
		if heads(att) == 0 or heads(def) == 0:
			return
		var sa := strength(att)
		var sd := strength(def) * CFG.defender_bonus
		_lose(def if rng.randf() < sa / (sa + sd) else att, rng)


static func _lose(side: Dictionary, rng: RandomNumberGenerator) -> void:
	var m := int(side.get("marines", 0))
	var key := "marines" if rng.randf() < float(m) / heads(side) else "sailors"
	if int(side.get(key, 0)) <= 0:
		key = "sailors" if key == "marines" else "marines"
	side[key] = int(side[key]) - 1
