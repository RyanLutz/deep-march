extends Node
class_name FormationController

## Per-player formation (server, child of PlayerRecord; N-14). Pushes formation slot
## destinations for escort queue members while the owner pilots (Pilot-mode commands)
## and, in Tactical, while the player ship has a move order (F4, system-fleet_command.md §5.1).
##
## Runs on a timer (~0.25s). Each tick reads the escort queue, skips ships
## that are away on orders, and emits request_formation_destination for each
## active slot. Slot destination = player ship position + offset rotated by
## the formation heading (+X right, +Z behind). The heading changes only after the player ship
## travels formation_reform_distance_m, so turning in place does not swing the escorts.

# ─── Formation data ────────────────────────────────────────────────────────
var _formation_def: FormationData = null
var _slots: Array = []

# ─── Timer ─────────────────────────────────────────────────────────────────
var _tick_timer: Timer
var _tick_interval: float = 0.25

const _BALANCE = preload("res://core/resources/default_balance.tres")

# ─── Owner (server; set by PlayerRecord) ───────────────────────────────────
var record: PlayerRecord

var _perf: Node

# ─── Formation heading (system-fleet_command.md, formation heading) ─────────
var _anchor_ship: int = 0   # 0 = no anchor: the next tick sets it
var _anchor: Vector3 = Vector3.ZERO
var _heading: Vector3 = Vector3.FORWARD
var _cruising: Dictionary = {}   # escort ids that got cruise from the player ship


func _ready() -> void:
	_perf = PerformanceMonitor
	_tick_interval = _BALANCE.formation_tick_interval
	_load_default_formation()

	_tick_timer = Timer.new()
	_tick_timer.wait_time = _tick_interval
	_tick_timer.autostart = true
	_tick_timer.timeout.connect(_formation_tick)
	add_child(_tick_timer)


# ─── Formation Loading ────────────────────────────────────────────────────

func _load_default_formation() -> void:
	var path := "res://content/formations/v_wing/formation.tres"
	if not ResourceLoader.exists(path):   # N-09: works in exports (.remap)
		push_error("[FormationController] Default formation not found: %s" % path)
		return

	var formation_res: FormationData = ResourceLoader.load(path)
	if formation_res == null:
		push_error("[FormationController] Failed to load formation: %s" % path)
		return

	_formation_def = formation_res
	_slots = _formation_def.slots

	if _slots.is_empty():
		push_warning("[FormationController] Formation has no slots")
	else:
		print("[FormationController] Loaded formation '%s' with %d slots" % [
			_formation_def.display_name, _slots.size()])


# ─── Slots ────────────────────────────────────────────────────────────────

func slot_count() -> int:
	return _slots.size()


## Leader-frame offset of slot i (+X right, +Z behind). Past the slot count: the slot
## i mod n, moved back by (i div n) extra rows (group moves, F4).
func slot_offset(i: int) -> Vector3:
	if _slots.is_empty():
		return Vector3(0.0, 0.0, float(i + 1) * _BALANCE.group_extra_row_depth)
	var o: Array = _slots[i % _slots.size()].get("offset", [0.0, 0.0, 0.0])
	return Vector3(o[0], 0.0, float(o[2]) + floorf(float(i) / float(_slots.size())) * _BALANCE.group_extra_row_depth)


## Formation heading: the direction of travel once the ship is more than `reform` from the anchor,
## else the old heading (turning in place does not turn the formation).
static func next_heading(anchor: Vector3, heading: Vector3, pos: Vector3, reform: float) -> Vector3:
	var d := pos - anchor
	d.y = 0.0
	return d.normalized() if d.length() > reform else heading


## Leader-frame rotation for a heading on the play plane.
static func frame(heading: Vector3) -> Basis:
	return Basis(Vector3.UP, atan2(-heading.x, -heading.z))


# ─── Escort cruise (system-cruise.md) ──────────────────────────────────────

## Escorts that are not away use cruise while the player ship does; the rest leave it. Runs every tick,
## also in Tactical with no order and during a warp form-up, so cruise always ends with the leader's.
func _sync_escort_cruise(player_ship: Ship) -> void:
	var bus := LocationEventBus.of(player_ship)
	if bus == null:
		return
	var want := {}
	if player_ship.cruise:
		for id: int in record.escort.get_queue():
			if not record.escort.is_away(id):
				want[id] = true
	for id: int in want:
		if not _cruising.has(id):
			bus.request_escort_cruise.emit(id, true)
	for id: int in _cruising:
		if not want.has(id):
			bus.request_escort_cruise.emit(id, false)
	_cruising = want


# ─── Formation Tick ───────────────────────────────────────────────────────

func _formation_tick() -> void:
	var anchored := _anchor_ship
	_anchor_ship = 0   # a skipped tick resets the heading
	if record == null:
		return
	var player_ship := record.controlled_ship()
	if player_ship == null:
		return
	_sync_escort_cruise(player_ship)
	if record.warp_heading != Vector3.ZERO:
		return   # forming up before a warp: WarpFormUp pushes the slots
	if not record.pilot:   # Tactical: only while the player ship has a move order (F4)
		var pilot := player_ship.get_node_or_null("AIPilot") as AIPilot
		if pilot == null or not pilot.has_tactical_order():
			return

	_perf.begin("FleetCommand.formation_tick")
	var queue := record.escort.get_queue()
	var registry := EntityRegistry.of(player_ship)
	var bus := LocationEventBus.of(player_ship)
	var player_pos := player_ship.global_position
	player_pos.y = 0.0

	if anchored != player_ship.net_id:
		var yaw := -player_ship.global_transform.basis.z
		yaw.y = 0.0
		_heading = yaw.normalized() if yaw.length() > 0.001 else Vector3.FORWARD
		_anchor = player_pos
	_heading = next_heading(_anchor, _heading, player_pos, _BALANCE.formation_reform_distance_m)
	if _anchor.distance_to(player_pos) > _BALANCE.formation_reform_distance_m:
		_anchor = player_pos
	_anchor_ship = player_ship.net_id

	var forward := _heading
	var basis := frame(forward)

	for i in queue.size():
		if i >= _slots.size():
			break    # more ships than slots; surplus ships idle

		var ship_id: int = queue[i]
		if record.escort.is_away(ship_id):
			continue    # slot reserved but empty — no destination push

		var ship := registry.get_entity(ship_id) as Node3D
		if ship == null:
			continue

		# F4 fix: was right = UP × forward (= left) and forward × z, which mirrored every slot
		# through the player ship.
		var destination := player_pos + basis * slot_offset(i)
		destination.y = 0.0

		bus.request_formation_destination.emit(ship_id, destination, forward)   # face the leader heading near the slot (F3)

	_perf.end("FleetCommand.formation_tick")
