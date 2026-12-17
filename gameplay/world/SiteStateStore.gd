extends Node
class_name SiteStateStore

## Site state and tick catch-up (system-sites_natural.md §4, Build 1). Server child of Session
## (`Session.site_state`). In memory only (system-saving.md §3): a row `{count, tick}` per key
## `<location id>#<kind>:<key>` (kind "site" + site index, or "flotsam" + flotsam id).
## Idle rows are not simulated: a consumer catches up on instance creation and stores on the
## last player leaving (`location_last_player_left` on the instance bus).

## World clock in seconds. Default: the server process clock, the one the economy Timer runs on.
## Tests replace it so they need not wait a tick.
var clock: Callable = func() -> float: return Time.get_ticks_msec() / 1000.0

var _rows: Dictionary = {}   # row key (String) → {"count": int, "tick": int}
var _tick_sec: float = 600.0


func _ready() -> void:
	_tick_sec = ContentRegistry.get_economy_config().tick_sec


static func key(location_id: StringName, kind: String, k: Variant) -> String:
	return "%s#%s:%s" % [location_id, kind, k]


## floor(world_time / EconomyConfig.tick_sec).
func world_tick() -> int:
	return int(floor(float(clock.call()) / _tick_sec))


## Stored count capped at `max_value`; `start_count` on a first visit (no row).
func get_count(k: String, max_value: int, start_count: int) -> int:
	if not _rows.has(k):
		return start_count
	return mini(max_value, int(_rows[k].count))


## §4 step 2: min(max, count + floor(ticks x per_tick x richness)). Stores nothing.
## Ticks never below 0 (a row from a later clock, e.g. a loaded save, counts 0 ticks).
func catch_up(k: String, max_value: int, per_tick: float, richness: float, start_count: int) -> int:
	if not _rows.has(k):
		return start_count
	var ticks := maxi(0, world_tick() - int(_rows[k].tick))
	return mini(max_value, int(_rows[k].count) + int(floor(ticks * per_tick * richness)))


## Stores `count` stamped with the current world tick.
func store(k: String, count: int) -> void:
	_rows[k] = {"count": count, "tick": world_tick()}


## Registry: when the instance of `bus` loses its last player, store every row of
## `snapshot.call()` ({row key: count}). The connection dies with the bus.
func watch(bus: LocationEventBus, snapshot: Callable) -> void:
	bus.location_last_player_left.connect(func(_id: StringName) -> void:
		var rows: Dictionary = snapshot.call()
		for k: String in rows:
			store(k, int(rows[k])))


## Plain, JSON-safe copy for the future save (no file IO here).
func to_dict() -> Dictionary:
	return _rows.duplicate(true)


func from_dict(d: Dictionary) -> void:
	_rows.clear()
	for k in d:
		var r: Dictionary = d[k]
		_rows[String(k)] = {"count": int(r.get("count", 0)), "tick": int(r.get("tick", 0))}
