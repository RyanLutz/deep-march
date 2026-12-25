class_name EconomyService
extends Node

## Server economy (system-economy.md §4.5 to §7, §9). Child of Session, server only: wallets,
## markets and the ledger live here, outside any location instance (an instance sleeps and is freed).
## The market maths is static and pure so tests can run it with no node. Owner events go out through
## Session.to_peer (same path as dock_state_changed).

## account key (String) -> balance (int, never < 0)
var wallets: Dictionary = {}
## reason (StringName) -> signed credits moved since server start (faucet +, sink -)
var ledger: Dictionary = {}
## station key (String) -> {"role": StringName, "targets": {good: int}, "lines": Array, "stock": {good: int}}
var markets: Dictionary = {}

var _cfg: EconomyConfig
var _perf: Node
var _timer: Timer
var _ticks: int = 0
var _net_at_last_tick: int = 0


func _ready() -> void:
	_cfg = ContentRegistry.get_economy_config()
	_perf = PerformanceMonitor
	_timer = Timer.new()
	_timer.name = "TickTimer"
	_timer.wait_time = _cfg.tick_sec
	_timer.one_shot = false
	_timer.autostart = true
	_timer.timeout.connect(tick)
	add_child(_timer)


# ─── Wallets (§4.5) ──────────────────────────────────────────────────────────

static func account_of(peer_id: int) -> String:
	return "player:%d" % peer_id


func balance(key: String) -> int:
	return int(wallets.get(key, 0))


## A new wallet with the starting credits (reason `start`). A wallet that exists is left alone.
func open_wallet(key: String) -> void:
	if wallets.has(key):
		return
	wallets[key] = 0
	credit(key, _cfg.starting_credits, &"start")


func close_wallet(key: String) -> void:
	wallets.erase(key)


func credit(key: String, amount: int, reason: StringName) -> void:
	if amount <= 0 or not wallets.has(key):
		return
	wallets[key] = balance(key) + amount
	ledger[reason] = int(ledger.get(reason, 0)) + amount
	_send_wallet(key)


## False and no change when the balance is too low.
func debit(key: String, amount: int, reason: StringName) -> bool:
	if amount <= 0 or not wallets.has(key) or balance(key) < amount:
		return false
	wallets[key] = balance(key) - amount
	ledger[reason] = int(ledger.get(reason, 0)) - amount
	_send_wallet(key)
	return true


# ─── Markets (§4.6) ──────────────────────────────────────────────────────────

static func role_economy(role: StringName) -> Array:
	if role == &"black_market":
		return ContentRegistry.get_economy_config().black_market_economy
	var r: StationRoleDefinition = ContentRegistry.station_roles.get(String(role))
	return r.economy if r != null else []


## Role targets {good id: int} of a role, goods that exist only.
static func role_targets(role: StringName) -> Dictionary:
	var out: Dictionary = {}
	for e: Dictionary in role_economy(role):
		if ContentRegistry.goods.has(String(e.get("good", ""))):
			out[String(e["good"])] = int(e.get("target", 0))
	return out


## Reference stock and capacity of a good in a market: {"ref": int, "cap": int}.
static func limits(market: Dictionary, good: String, cfg: EconomyConfig) -> Dictionary:
	var f: Dictionary = Pricing.flows(market["lines"]).get(good, {"demand": 0, "supply": 0})
	var ref := Pricing.reference_stock(int((market["targets"] as Dictionary).get(good, 0)), int(f["demand"]), cfg)
	return {"ref": ref, "cap": Pricing.capacity(ref, cfg)}


## Seeded first stock for the listed goods that have none yet (same key, same stock).
static func seed_stock(market: Dictionary, key: String, cfg: EconomyConfig) -> void:
	for g: String in Pricing.market_goods(market["targets"], market["lines"]):
		if (market["stock"] as Dictionary).has(g):
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key + g)
		var lim := limits(market, g, cfg)
		var s := roundi(int(lim["ref"]) * float((market.get("rest", {}) as Dictionary).get(g, 1.0)) * lerpf(cfg.initial_stock_min, cfg.initial_stock_max, rng.randf()))
		market["stock"][g] = clampi(s, 0, int(lim["cap"]))


static func make_market(key: String, role: StringName, lines: Array, cfg: EconomyConfig) -> Dictionary:
	var m := {"role": role, "targets": role_targets(role), "lines": lines.duplicate(true), "stock": {},
		"rest": TradeLife.rests(role, key, cfg)}
	seed_stock(m, key, cfg)
	return m


## The station reports its lines (spawn, module state change): create the market or update its lines.
func set_station(key: String, role: StringName, lines: Array) -> void:
	if key == "":
		return
	if not markets.has(key):
		markets[key] = make_market(key, role, lines, _cfg)
		TradeLife.shortage(markets[key], key, _ticks, _cfg)
		return
	var m: Dictionary = markets[key]
	m["role"] = role
	m["targets"] = role_targets(role)
	m["rest"] = TradeLife.rests(role, key, _cfg)
	m["lines"] = lines.duplicate(true)
	seed_stock(m, key, _cfg)


## Connect to a server instance bus; stations already in the instance are read at once (the bus can
## enter the tree after the spawner ran).
func add_bus(bus: LocationEventBus) -> void:
	bus.station_economy_changed.connect(set_station)
	var root := bus.get_parent()
	if root != null:
		for c in root.get_children():
			if c is Station and (c as Station).station_key != "":
				var st := c as Station
				set_station(st.station_key, st.market_role(), st.economy_lines())


# ─── Tick (§7) ───────────────────────────────────────────────────────────────

func tick() -> void:
	if Session.mode == Session.Mode.CLIENT:
		return
	_perf.begin("Economy.tick")
	var keys: Array = markets.keys()
	keys.sort()
	_ticks += 1
	for key: String in keys:
		tick_market(markets[key], _cfg)
		TradeLife.shortage(markets[key], key, _ticks, _cfg)
	_perf.end("Economy.tick")
	var net := 0
	for r in ledger:
		net += int(ledger[r])
	print("[Economy] ledger %s net %d (since last tick %d)" % [ledger, net, net - _net_at_last_tick])
	_net_at_last_tick = net


## One tick of one market: lines in order, then background trade, then clamp. Deterministic. The new
## stock replaces the old as a whole.
@warning_ignore("integer_division")
static func tick_market(market: Dictionary, cfg: EconomyConfig) -> void:
	var stock: Dictionary = (market["stock"] as Dictionary).duplicate()
	var cap: Dictionary = {}
	for g: String in Pricing.market_goods(market["targets"], market["lines"]):
		cap[g] = int(limits(market, g, cfg)["cap"])
	for line: Dictionary in market["lines"]:
		var n := int(line.get("cycles", 0))
		var inputs: Dictionary = line.get("inputs", {})
		var outputs: Dictionary = line.get("outputs", {})
		for g in inputs:
			n = mini(n, int(stock.get(String(g), 0)) / maxi(int(inputs[g]), 1))
		for g in outputs:
			n = mini(n, (int(cap.get(String(g), 0)) - int(stock.get(String(g), 0))) / maxi(int(outputs[g]), 1))
		if n <= 0:
			continue
		for g in inputs:
			stock[String(g)] = int(stock.get(String(g), 0)) - n * int(inputs[g])
		for g in outputs:
			stock[String(g)] = int(stock.get(String(g), 0)) + n * int(outputs[g])
	for g in market["targets"]:
		var s := int(stock.get(String(g), 0))
		var rest := float((market.get("rest", {}) as Dictionary).get(g, 1.0))
		stock[String(g)] = s + roundi((int(market["targets"][g]) * rest - s) * cfg.background_trade_fraction)
	for g in stock:
		stock[g] = clampi(int(stock[g]), 0, int(cap.get(String(g), int(stock[g]))))
	market["stock"] = stock


# ─── Trade and repair (§6, §8) ───────────────────────────────────────────────

## Runs Trade.execute on the market and wallet and applies an ok result (stock, wallet, ledger).
## The caller writes the new cargo (res["cargo"]) into the ship record. All or nothing.
func execute_trade(key: String, account: String, cargo: Dictionary, hold_capacity: float,
		good_id: String, side: StringName, n: int) -> Dictionary:
	var good := ContentRegistry.get_good(StringName(good_id))
	if not markets.has(key) or good == null:
		return {"ok": false, "reason": "no_market", "total": 0, "units": 0}
	_perf.begin("Economy.trade")
	var m: Dictionary = markets[key]
	var res := Trade.execute(m, balance(account), cargo, hold_capacity, good, side, n, ContentRegistry.goods, _cfg)
	_perf.end("Economy.trade")
	if res["ok"]:
		m["stock"][good_id] = int(res["stock"])
		if side == &"buy":
			debit(account, int(res["total"]), &"trade_buy")
		else:
			var short: Dictionary = m.get("short", {})
			if short.get("good", "") == good_id:   # a shortage pays more for the units still wanted
				var covered := mini(n, int(short["units"]))
				res["total"] = int(res["total"]) + roundi(int(res["total"]) * (_cfg.shortage_factor - 1.0) * covered / n)
				short["units"] = int(short["units"]) - covered
				if int(short["units"]) <= 0:
					m.erase("short")
			credit(account, int(res["total"]), &"trade_sell")
	return res


## Market rows for the owner (§9.2): {good, stock, capacity, supply, demand, buy_price, sell_price}.
func rows(key: String) -> Array:
	var out: Array = []
	var m: Dictionary = markets.get(key, {})
	if m.is_empty():
		return out
	var flows := Pricing.flows(m["lines"])
	for g: String in Pricing.market_goods(m["targets"], m["lines"]):
		var good := ContentRegistry.get_good(StringName(g))
		if good == null:
			continue
		var lim := limits(m, g, _cfg)
		var stock := int(m["stock"].get(g, 0))
		var f: Dictionary = flows.get(g, {"demand": 0, "supply": 0})
		out.append({"good": g, "stock": stock, "capacity": int(lim["cap"]), "supply": int(f["supply"]),
			"demand": int(f["demand"]), "buy_price": Pricing.unit_price(good, stock, int(lim["ref"]), &"buy", _cfg),
			"sell_price": Pricing.unit_price(good, stock, int(lim["ref"]), &"sell", _cfg)})
		var short: Dictionary = m.get("short", {})
		if short.get("good", "") == g:
			out[-1]["short"] = int(short["units"])
			out[-1]["sell_price"] = roundi(int(out[-1]["sell_price"]) * _cfg.shortage_factor)
	return out


# ─── Trade board: price memory and contracts (system-trade.md) ──────────────

## Offers of a station for this player, without the ones already accepted.
func contracts(prec: PlayerRecord, key: String) -> Array:
	if not markets.has(key):
		return []
	var period := int(Time.get_ticks_msec() / (_cfg.contract_minutes * 60000.0))
	var taken: Array = prec.contracts.map(func(c: Dictionary) -> String: return c["id"])
	return TradeLife.offers(markets[key], key, period, TradeLife.destinations(key), _cfg).filter(
		func(c: Dictionary) -> bool: return not c["id"] in taken and not c["id"] in prec.done_contracts)


## Remembers the prices seen here and sends the board: offers, accepted contracts, price memory.
func send_board(prec: PlayerRecord, key: String) -> void:
	var def := LocationDirectory.get_definition(StringName(key.get_slice("#", 0)))
	prec.price_memory[key] = {"name": def.display_name if def != null else key, "at": Time.get_ticks_msec(), "rows": rows(key)}
	var now := Time.get_ticks_msec()
	var seen: Array = []
	for k: String in prec.price_memory:
		var m: Dictionary = prec.price_memory[k]
		seen.append({"key": k, "name": m["name"], "age_s": (now - int(m["at"])) / 1000, "rows": m["rows"]})
	var mine: Array = prec.contracts.map(func(c: Dictionary) -> Dictionary:
		var d := c.duplicate()
		d["seconds_left"] = maxi(0, (int(c["deadline"]) - now) / 1000)
		return d)
	_to_owner(prec.peer_id, &"trade_board", [key, contracts(prec, key), mine, seen], 256 + 400 * seen.size())


# ─── Owner events (§9.2) ─────────────────────────────────────────────────────

func _to_owner(peer_id: int, sig: StringName, args: Array, size: int) -> void:
	Session.to_peer(peer_id, Session.client_emit, [sig, args], true, size)


func _send_wallet(key: String) -> void:
	if key.begins_with("player:"):
		send_wallet(int(key.substr(7)))


func send_wallet(peer_id: int) -> void:
	_to_owner(peer_id, &"wallet_changed", [balance(account_of(peer_id))], 8)


func send_market(peer_id: int, key: String) -> void:
	var r := rows(key)
	_to_owner(peer_id, &"market_snapshot", [key, r, _timer.time_left if _timer != null else 0.0], 32 + 40 * r.size())


func send_repair_quote(peer_id: int, key: String, ships: Array) -> void:
	_to_owner(peer_id, &"repair_quote", [key, ships], 32 + 48 * ships.size())


func send_cargo(peer_id: int, ship_id: int, cargo: Dictionary, capacity: float) -> void:
	_to_owner(peer_id, &"cargo_changed", [ship_id, cargo.duplicate(), Cargo.volume(cargo, ContentRegistry.goods), capacity],
			24 + 8 * cargo.size())


func send_result(peer_id: int, kind: StringName, ok: bool, reason: String, info: Dictionary = {}) -> void:
	_to_owner(peer_id, &"economy_result", [kind, ok, reason, info], 48)


# ─── Save game hooks (later) ─────────────────────────────────────────────────

func to_dict() -> Dictionary:
	return {"wallets": wallets.duplicate(), "markets": markets.duplicate(true), "ledger": ledger.duplicate()}


func from_dict(d: Dictionary) -> void:
	wallets = (d.get("wallets", {}) as Dictionary).duplicate()
	markets = (d.get("markets", {}) as Dictionary).duplicate(true)
	ledger = (d.get("ledger", {}) as Dictionary).duplicate()
