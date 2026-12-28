class_name HollowGate
extends StaticBody3D

## A gate sector of a hollow asteroid (system-hollow_asteroid.md §6): doors across the entry, with hit
## points and the station's faction. Server: opens while a permitted ship (owner faction, a friendly
## faction, or a ship with a dock goal for this station) is within gate_open_radius_m, closes
## gate_close_delay_sec after, never on a ship in the doorway. Weapon fire takes hit points; at 0 it is
## destroyed and stays open (not saved). State changes go out as hollow_gate_changed; a client replica
## follows them. The door collision is on only while the gate is shut and the doors are closed. The door
## pictures slide (visual nodes only, one line: test/motion_lines.txt needs the user's approval).

const DOOR_TRAVEL := 94.0   # module units a door slides into its pillar (build_hollow_gate.py)

## Sector index on the station ring.
var index: int = 0
var faction: StringName = &""
var hp: float = 0.0
var hp_max: float = 0.0
## &"shut", &"open" or &"destroyed".
var state: StringName = &"shut"
## 0 closed .. 1 open (the doors).
var door_open: float = 0.0
var width: float = 0.0
var height: float = 0.0

var _doors: Array = []   # [node, base transform, side]
var _shape: CollisionShape3D
var _cfg: HollowAsteroidConfig
var _server := true
var _grants: Dictionary = {}   # ship net_id -> true: a dock goal for this station
var _clock := 0.0
var _tick := 0.0
var _last_wanted := -INF


## A gate body at `info.body` (station frame) with a door box; the doors are found in `visual`.
static func attach(st: Station, visual: Node3D, info: Dictionary, hit_points: float) -> HollowGate:
	var g := HollowGate.new()
	g.name = "Gate_%d" % int(info["index"])
	g.index = int(info["index"])
	g.faction = st.definition.faction
	g.hp = hit_points
	g.hp_max = hit_points
	g.width = float(info["width"])
	g.height = float(info["height"])
	g._cfg = HollowRock.config()
	g.transform = info["body"]   # placed once, before it enters the tree
	var box := BoxShape3D.new()
	box.size = Vector3(g.width, g.height, g._cfg.gate_door_depth_m)
	g._shape = CollisionShape3D.new()
	g._shape.name = "Door"
	g._shape.shape = box
	g.add_child(g._shape)
	for side in [-1, 1]:
		var door := visual.find_child("hollow_gate_door_%s" % ("l" if side < 0 else "r"), true, false) as Node3D
		if door != null:
			g._doors.append([door, door.transform, side])
	st.add_child(g)
	return g


func station_key() -> String:
	var st := get_parent() as Station
	return st.station_key if st != null else ""


func _ready() -> void:
	_server = not Session.is_client()
	if _server:
		LocationEventBus.of(self).request_dock_goal.connect(_on_dock_goal)
	else:
		GameEventBus.hollow_gate_changed.connect(_on_gate_changed)


func _physics_process(delta: float) -> void:
	_clock += delta
	if _server:
		_tick -= delta
		if _tick <= 0.0:
			_tick = _cfg.gate_tick_sec
			_decide()
	var was := door_open
	door_open = move_toward(door_open, 0.0 if state == &"shut" else 1.0, delta / maxf(_cfg.gate_door_sec, 0.01))
	var solid := state == &"shut" and door_open <= 0.01
	if _shape.disabled == solid:
		_shape.set_deferred(&"disabled", not solid)
	if door_open != was:
		for d: Array in _doors:
			(d[0] as Node3D).transform = (d[1] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(float(d[2]) * DOOR_TRAVEL * door_open, 0.0, 0.0))


## Server: open for a permitted ship near, shut after the delay when the doorway is clear.
func _decide() -> void:
	if state == &"destroyed":
		return
	var wanted := false
	var in_door := false
	for s in EntityRegistry.of(self).query(&"ship"):
		var p: Vector3 = (s as Node3D).global_position
		if not wanted and p.distance_to(global_position) < _cfg.gate_open_radius_m and permitted(s as Ship):
			wanted = true
		var l := to_local(p)
		if absf(l.x) < width * 0.5 + 30.0 and absf(l.z) < _cfg.gate_door_depth_m + 80.0:
			in_door = true
	if wanted:
		_last_wanted = _clock
	var open := wanted or (state == &"open" and (in_door or _clock - _last_wanted < _cfg.gate_close_delay_sec))
	_set_state(&"open" if open else &"shut")


## Owner faction, a friendly faction, or a ship with a dock goal for this station.
func permitted(ship: Ship) -> bool:
	if ship == null:
		return false
	if _grants.has(ship.net_id) or StringName(ship.faction) == faction:
		return true
	var f := ContentRegistry.get_faction(String(faction))
	return f != null and f.stance_to(String(ship.faction)) == "friendly"


func _on_dock_goal(ship_id: int, goal: Dictionary) -> void:
	if String(goal.get("station_key", "")) == station_key() and station_key() != "":
		_grants[ship_id] = true
	else:
		_grants.erase(ship_id)


## Weapon damage (DamageResolver, server). At 0 hit points the gate is destroyed and stays open.
func apply_damage(amount: float, _owner_id: int = 0) -> void:
	if not _server or state == &"destroyed":
		return
	hp = maxf(hp - amount, 0.0)
	if hp <= 0.0:
		_set_state(&"destroyed")


func _set_state(s: StringName) -> void:
	if s == state:
		return
	state = s
	if s == &"destroyed":
		for d: Array in _doors:
			(d[0] as Node3D).visible = false
	if _server:
		LocationEventBus.of(self).hollow_gate_changed.emit(station_key(), index, state)


## Client replica: the server's state.
func _on_gate_changed(key: String, gate: int, s: StringName) -> void:
	if key == station_key() and gate == index:
		_set_state(s)
