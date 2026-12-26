extends Node
class_name FormationController

## Per-player formation (server, child of PlayerRecord; N-14). Pushes formation slot
## destinations for escort queue members while the owner pilots (Pilot-mode commands)
## and, in Tactical, while the player ship has a move order (F4, system-fleet_command.md §5.1).
##
## Runs every physics frame while engaged (system-cruise.md, escort formation): engaged after the
## controlled ship has thrust or strafe input for formation_engage_delay_s in a row; it stays engaged
## until the thrust input is 0 and the speed is under formation_rest_speed_mps. Each push reads the
## escort queue, skips ships that are away on orders, and emits request_formation_destination for each
## active slot. Slot destination = player ship position + offset rotated by
## the formation heading (+X right, +Z behind). The heading is the player ship's yaw while it moves at
## formation_turn_speed_mps or more, else unchanged, so turning in place does not swing the escorts.

# ─── Formation data ────────────────────────────────────────────────────────
var _formation_def: FormationData = null
var _slots: Array = []

# ─── Engage state (Pilot mode) ─────────────────────────────────────────────
var _input_t: float = 0.0   # seconds of thrust / strafe input in a row
var _engaged: bool = false

const _BALANCE = preload("res://core/resources/default_balance.tres")

# ─── Owner (server; set by PlayerRecord) ───────────────────────────────────
var record: PlayerRecord

var _perf: Node

# ─── Formation heading (system-fleet_command.md, formation heading) ─────────
var _anchor_ship: int = 0   # 0 = no anchor: the next tick sets it
var _heading: Vector3 = Vector3.FORWARD
var _cruising: Dictionary = {}   # escort ids that got cruise from the player ship


func _ready() -> void:
	_perf = PerformanceMonitor
	_load_default_formation()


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
	return offset_in(_slots, i)


## slot_offset for any slot list (the AI Commander reads a formation too).
static func offset_in(slots: Array, i: int) -> Vector3:
	if slots.is_empty():
		return Vector3(0.0, 0.0, float(i + 1) * _BALANCE.group_extra_row_depth)
	var o: Array = slots[i % slots.size()].get("offset", [0.0, 0.0, 0.0])
	return Vector3(o[0], 0.0, float(o[2]) + floorf(float(i) / float(slots.size())) * _BALANCE.group_extra_row_depth)


## Formation heading: the ship's yaw while it moves at `min_speed` or more, else the old heading
## (turning in place does not turn the formation).
static func next_heading(yaw: Vector3, heading: Vector3, speed: float, min_speed: float) -> Vector3:
	return yaw if speed >= min_speed and yaw.length() > 0.001 else heading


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


# ─── Formation push ───────────────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	var anchored := _anchor_ship
	_anchor_ship = 0   # a frame with no push resets the heading
	if record == null:
		return
	var player_ship := record.controlled_ship()
	if player_ship == null:
		_input_t = 0.0
		_engaged = false
		return
	_sync_escort_cruise(player_ship)
	if record.warp_heading == Vector3.ZERO:   # else forming up before a warp: WarpFormUp pushes the slots
		if not record.pilot:   # Tactical: only while the player ship has a move order (F4)
			_input_t = 0.0
			_engaged = false
			var pilot := player_ship.get_node_or_null("AIPilot") as AIPilot
			if pilot == null or not pilot.has_tactical_order():
				return
		else:
			var thrust := player_ship.input_forward != 0.0 or player_ship.input_strafe != 0.0
			_input_t = _input_t + delta if thrust else 0.0
			if not _engaged and _input_t >= _BALANCE.formation_engage_delay_s:
				_engaged = true
			elif _engaged and not thrust and player_ship.linear_velocity.length() < _BALANCE.formation_rest_speed_mps:
				_engaged = false
			if not _engaged:
				return
		_push(player_ship, anchored)
	else:
		_input_t = 0.0
		_engaged = false


func _push(player_ship: Ship, anchored: int) -> void:
	_perf.begin("FleetCommand.formation_tick")
	var queue := record.escort.get_queue()
	var registry := EntityRegistry.of(player_ship)
	var bus := LocationEventBus.of(player_ship)
	var player_pos := player_ship.global_position
	player_pos.y = 0.0

	var yaw := -player_ship.global_transform.basis.z
	yaw.y = 0.0
	yaw = yaw.normalized() if yaw.length() > 0.001 else Vector3.ZERO
	if anchored != player_ship.net_id:   # first push: start from the ship's yaw
		_heading = yaw if yaw != Vector3.ZERO else Vector3.FORWARD
	_heading = next_heading(yaw, _heading, Vector3(player_ship.linear_velocity.x, 0.0, player_ship.linear_velocity.z).length(),
			_BALANCE.formation_turn_speed_mps)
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
