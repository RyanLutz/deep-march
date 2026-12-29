extends Resource
class_name Doctrine

## A group behaviour as data (system-ai_commander.md §5): content/doctrines/<id>/doctrine.tres.
## The folder name is the id. FactionData.doctrines maps a group type to a doctrine id.

## The key of a phase order for every ship that no other key of the phase names.
const ANY_ROLE := &"*"
const PRIORITIES: Array[String] = ["nearest", "weakest", "armed", "cargo"]
## Answers to a lost command ship (system-pilots.md §7). "yield" is not built (no surrender interaction).
const RESPONSES: Array[StringName] = [&"succeed", &"scatter", &"flee", &"rage"]

@export var tactics: Array[Tactic] = []
## Role of a ship with no tag that the tactic names.
@export var default_role: StringName = &"line"
## The group withdraws for good when this is true (null = never).
@export var retreat: CommanderCondition
## Target choice, first key first: "nearest", "weakest", "armed", "cargo".
@export var target_priorities: Array[String] = ["nearest"]
@export var think_s: float = 1.0
## A lost contact is kept this long at its last known position.
@export var memory_s: float = 10.0
## A move order is sent again when its goal moved this far.
@export var repath_m: float = 150.0
## A withdrawing ship leaves the location this far from where it started (or at the location edge).
@export var leave_distance_m: float = 6000.0
## content/formations/<id>.
@export var formation: StringName = &"v_wing"
## A ship under a move order fires at a contact ahead of its nose.
@export var fire_on_the_move: bool = false

@export_group("Command")
## Response -> weight when the command ship cannot command.
@export var command_loss: Dictionary = {&"succeed": 1.0}
## "succeed": the time until the next best pilot commands.
@export var succession_s: float = 8.0
## A ship with this role tag is the command ship (a decoy flagship); &"" = the largest.
@export var command_role: StringName = &""

@export_group("Loot")
## The group's ships pick loot flotsam up like a player ship.
@export var collects_loot: bool = false

@export_group("Raid")
## Ships of one raid group: {ship_class, variant, count}. Empty = this doctrine does not raid.
@export var raid_ships: Array[Dictionary] = []
## Chance of a raid per director think and per unsecured system with a player.
@export var raid_chance: float = 0.1
@export var raid_duration_s: float = 180.0
@export var raid_ai_profile: String = "patrol"
## Pilot levels of a raid and its commander's level; empty = the faction's.
@export var raid_skill_mix: Dictionary = {}
@export var raid_commander_skill: StringName = &""


## Data faults, one text each. `known_roles`: the role tags of all ship classes.
func errors(known_roles: Array) -> Array[String]:
	var out: Array[String] = []
	if tactics.is_empty() and raid_ships.is_empty():
		out.append("no tactics")
	for p in target_priorities:
		if not p in PRIORITIES:
			out.append("unknown target priority '%s'" % p)
	for r: StringName in command_loss:
		if not r in RESPONSES:
			out.append("unknown command response '%s'" % r)
	for t in tactics:
		if t == null or t.phases.is_empty():
			out.append("a tactic is missing or has no phases")
			continue
		var ids := t.phases.map(func(p: TacticPhase) -> StringName: return p.id if p != null else &"")
		for c in t.start:
			if c == null:
				out.append("tactic '%s': unknown start condition" % t.id)
		for p in t.phases:
			if p == null:
				out.append("tactic '%s': unknown phase" % t.id)
				continue
			if p.orders.is_empty():
				out.append("tactic '%s' phase '%s': no orders" % [t.id, p.id])
			for role in p.orders:
				if not _known(role, known_roles):
					out.append("tactic '%s': unknown role '%s'" % [t.id, role])
				if not p.orders[role] is CommanderOrder:
					out.append("tactic '%s': unknown order for role '%s'" % [t.id, role])
				elif p.orders[role] is OrderFormUp and not _known((p.orders[role] as OrderFormUp).on_role, known_roles):
					out.append("tactic '%s': unknown role '%s'" % [t.id, (p.orders[role] as OrderFormUp).on_role])
			for e in p.ends:
				if e == null or e.condition == null:
					out.append("tactic '%s' phase '%s': unknown condition" % [t.id, p.id])
				elif e.next != &"" and not e.next in ids:
					out.append("tactic '%s' phase '%s': unknown next phase '%s'" % [t.id, p.id, e.next])
	return out


func _known(role: StringName, known_roles: Array) -> bool:
	return role == ANY_ROLE or role == default_role or role in known_roles
