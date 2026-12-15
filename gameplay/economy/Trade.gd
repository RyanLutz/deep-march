class_name Trade

## Pure trade rule (system-economy.md §6.1). Nothing is changed in place: the result holds the new
## values and the caller applies them. All or nothing.
##
## market: {"stock": {good: int}, "targets": {good: int}, "lines": Array}
## Returns {"ok": bool, "reason": String, "total": int, "units": int, "stock": int (new stock of
## the good), "cargo": Dictionary (new), "balance": int (new), "ledger": StringName}.
## Reasons: bad_amount, no_market, no_stock, hold_full, no_credits, no_cargo, station_full.

static func execute(market: Dictionary, balance: int, cargo: Dictionary, hold_capacity: float,
		good: GoodDefinition, side: StringName, n: int, goods: Dictionary, cfg: EconomyConfig) -> Dictionary:
	var id := String(good.id)
	var res := {"ok": false, "reason": "", "total": 0, "units": 0, "stock": 0, "cargo": cargo, "balance": balance, "ledger": &""}
	if n < 1 or n > cfg.max_trade_units or (side != &"buy" and side != &"sell"):
		res["reason"] = "bad_amount"
		return res
	var targets: Dictionary = market.get("targets", {})
	var lines: Array = market.get("lines", [])
	if not Pricing.market_goods(targets, lines).has(id):
		res["reason"] = "no_market"
		return res
	var f: Dictionary = Pricing.flows(lines).get(id, {"demand": 0, "supply": 0})
	var ref := Pricing.reference_stock(int(targets.get(id, 0)), int(f["demand"]), cfg)
	var stock := int((market.get("stock", {}) as Dictionary).get(id, 0))
	res["stock"] = stock
	var q := Pricing.quote(good, stock, ref, side, n, cfg)
	var total := int(q["total"])
	var new_cargo := cargo.duplicate()
	if side == &"buy":
		if n > stock:
			res["reason"] = "no_stock"
			return res
		if Cargo.volume(cargo, goods) + n * good.volume > hold_capacity + Pricing.EPS:
			res["reason"] = "hold_full"
			return res
		if total > balance:
			res["reason"] = "no_credits"
			return res
		new_cargo[id] = int(cargo.get(id, 0)) + n
		res["stock"] = stock - n
		res["balance"] = balance - total
		res["ledger"] = &"trade_buy"
	else:
		if int(cargo.get(id, 0)) < n:
			res["reason"] = "no_cargo"
			return res
		if int(q["units"]) < n:
			res["reason"] = "station_full"
			return res
		var left := int(cargo[id]) - n
		if left > 0:
			new_cargo[id] = left
		else:
			new_cargo.erase(id)
		res["stock"] = stock + n
		res["balance"] = balance + total
		res["ledger"] = &"trade_sell"
	res["ok"] = true
	res["total"] = total
	res["units"] = n
	res["cargo"] = new_cargo
	return res
