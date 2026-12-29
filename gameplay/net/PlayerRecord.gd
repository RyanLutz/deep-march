extends Node
class_name PlayerRecord

## One peer's server-side state (system-netcode.md §3.1): identity and loadout,
## controlled and owned ships, the instance the peer is in, and the per-player
## fleet data (N-14) as children: EscortQueue, StanceController, FormationController.

const _STANCE := preload("res://gameplay/fleet_command/StanceController.gd")

var peer_id: int = 0
var display_name: String = ""
var ship_class: String = ""
var ship_variant: String = ""
var faction: String = ""
## Same schema as ShipDefinition.default_loadout. Empty → ShipFactory default.
var loadout: Dictionary = {}
## Spare parts, modules, weapons and cores (system-loadout.md §8): station key → {item id: count}.
## In memory until PlayerRecord is saved (system-saving.md §3).
var storage: Dictionary = {}
## Own pilots with no ship (system-ai/system-pilots.md §6). In memory until PlayerRecord is saved.
var pilots: Array[Dictionary] = []
## Goods in station storage (system-mining.md §6, §7): station key → {good id: units}. Apart from
## `storage`, which holds loadout items.
var goods_storage: Dictionary = {}
## station key -> {"name", "at" (msec), "rows"}: the prices seen at the last visit (system-trade.md §3).
var price_memory: Dictionary = {}
## Accepted delivery contracts (system-trade.md §5), each with "ship_id" and "deadline" (msec).
var contracts: Array = []
## Ids of contracts that ended, so a period does not offer them again.
var done_contracts: Array = []

var controlled_id: int = 0
var owned: Dictionary = {}                 # net_id → true
var bus: LocationEventBus = null           # instance the peer is in
var pilot: bool = false                    # latest command was built in Pilot mode
## Forming up before a warp (system-warp_transition.md §2.5): travel heading, ZERO = none.
## Session aims the controlled ship along it (neutral command); FormationController pauses.
var warp_heading: Vector3 = Vector3.ZERO
## Thrust Session applies while warp_heading is set: +1 departure burn, < 0 arrival brake (§2.5, §5).
var warp_thrust: float = 0.0
## Station key while the controlled ship is stored in a station (system-docking.md §3.6).
## Set and cleared only by DockingService. RequestRouter refuses a warp while it is set.
var docked_at: String = ""
## Discovery (system-sites.md §6, S4). In memory only: PlayerRecord is not saved yet.
var discovered_sites: Dictionary = {}     # site key (SiteGenerator.site_key) → true
var visited_locations: Dictionary = {}    # String location id → true
## Ancient gate access codes the player found (system-sites_gate.md §4, S9): code → true. Kept for
## good (never removed); in memory until PlayerRecord is saved.
var known_gate_codes: Dictionary = {}
## Common gates the player found (system-sites_gate.md §3): system id → true. The galaxy map links
## each to its partner. In memory until PlayerRecord is saved (system-saving.md §3).
var found_gates: Dictionary = {}
## Ancient gate code the player chose for the next jump (system-sites_ancient_gate.md §5). Not saved.
var gate_choice: String = ""
## Ancient gates the player woke (system-sites_ancient_gate.md §6.3): system id → true. Not saved.
var woken_gates: Dictionary = {}
## Ancient mystery finds (system-sites_ancient_gate.md §5.1): technology id, lore id, lead place
## (a system id, never a code) → true. Kept for good; in memory until PlayerRecord is saved.
var known_technologies: Dictionary = {}
var known_lore: Dictionary = {}
var known_leads: Dictionary = {}
## Build 10 (system-discovery.md): location pips from the long scan (location id String → true; saved
## state, in memory); hidden flotsam found by a scan in the current instance (net id → true; cleared on
## each entry, not saved); a scan runs; the group (0 = none; no group system sets it yet, not saved).
var location_pips: Dictionary = {}
var scanned_objects: Dictionary = {}
## Scan positions in this location (Vector3): mineable bodies in scan range of one are marked (SiteBody.is_scanned).
var ore_scans: Array = []
var scanning: bool = false
var group_id: int = 0

var escort: EscortQueue
var stance: Node                           # StanceController.gd
var formation: FormationController

var _controlled: Ship = null


## New game identity from the world_config orchestrator block.
func setup(peer: int, cfg: Dictionary) -> void:
	peer_id = peer
	name = "Player%d" % peer
	display_name = "Player %d" % peer
	ship_class = cfg.get("player_ship_class", "axum-fighter-1")
	ship_variant = cfg.get("player_ship_variant", "axum_fighter_patrol")
	faction = cfg.get("player_faction", "independent")
	loadout = cfg.get("player_starting_loadout", {}).duplicate(true)

	escort = EscortQueue.new()
	escort.name = "EscortQueue"
	add_child(escort)
	stance = _STANCE.new()
	stance.name = "StanceController"
	add_child(stance)
	formation = FormationController.new()
	formation.name = "FormationController"
	formation.record = self
	add_child(formation)

	escort.queue_changed.connect(func(ids: Array) -> void:
		stance.on_queue_changed(ids)
		Session.to_peer(peer_id, Session.client_emit, [&"escort_queue_changed", [ids]], true, 4 + 4 * ids.size()))
	escort.stance_changed.connect(func(s: int) -> void:
		stance.on_escort_stance_changed(s)
		Session.to_peer(peer_id, Session.client_emit, [&"escort_stance_changed", [s]], true, 1))


func stored(station_key: String, item_id: String) -> int:
	return int(storage.get(station_key, {}).get(item_id, 0))


## Adds `n` (negative removes) of an item to the storage at a station.
func store(station_key: String, item_id: String, n: int) -> void:
	var items: Dictionary = storage.get(station_key, {})
	items[item_id] = stored(station_key, item_id) + n
	if items[item_id] <= 0:
		items.erase(item_id)
	storage[station_key] = items


func stored_goods(station_key: String, good: String) -> int:
	return int(goods_storage.get(station_key, {}).get(good, 0))


## Adds `n` (negative removes) of a good to the storage at a station.
func store_goods(station_key: String, good: String, n: int) -> void:
	var at: Dictionary = goods_storage.get(station_key, {})
	at[good] = stored_goods(station_key, good) + n
	if at[good] <= 0:
		at.erase(good)
	goods_storage[station_key] = at


func owns(ship_id: int) -> bool:
	return owned.has(ship_id)


func controlled_ship() -> Ship:
	return _controlled if is_instance_valid(_controlled) else null


func set_controlled(ship: Ship) -> void:
	_controlled = ship
	controlled_id = ship.net_id
	ship.tree_exiting.connect(func() -> void:
		if _controlled == ship:
			_controlled = null
			Session.to_peer(peer_id, PlayerState.client_set_controlled, [0], true, 4), CONNECT_ONE_SHOT)


# ─── Events from every instance (through Session) ─────────────────────────────

func on_ship_spawned(ship: Node) -> void:
	stance.on_ship_spawned(ship)


func on_ship_destroyed(ship_id: int) -> void:
	escort.on_ship_destroyed(ship_id)
	stance.on_ship_destroyed(ship_id)
	owned.erase(ship_id)


func on_ship_damaged(victim: Node, attacker: Node) -> void:
	stance.on_ship_damaged(victim, attacker)


func on_order_completed(ship_id: int) -> void:
	escort.on_order_completed(ship_id)


## Every order the router emits (client or server origin).
func note_order(sig: StringName, ids: Array) -> void:
	escort.note_order(sig, ids)
