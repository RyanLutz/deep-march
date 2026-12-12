# Economy (first iteration: credits, cargo, markets, repair)
*Tier 3 — Implementation Spec. Status: written 2026-12-11, not built. Source: user decisions 2026-12-11 (`docs/ideas/economy.md`). Parent: `system-stations/system-docking.md §12.3` (the station screen tabs `MARKET` and `REPAIR` get their content here).*

Related: `system-stations/system-stations.md` (roles, `functions`), `system-stations/system-docking.md` (stored-ship record, owner events), `system-physics/system-physics_and_movement.md §2.1` (physics-only rule), `system-netcode/system-netcode.md` (server authority), `system-game_event_bus/SIGNAL_CATALOG.md`, `core_spec.md §5.1, §7`.

---

## 1. Overview and goals

A player has credits and a cargo hold. At a station with a working `market` module the player buys and sells goods. Prices follow the station's stock: a purchase lowers the stock and raises the price, a sale does the reverse. A server job moves every market's stock back toward a target for the station role. At a station with a working `repair` module the player pays credits to repair hull.

Goals:

- Credits and cargo that scale: wallets and the ledger are not tied to one player ship (§4.5).
- Stock-driven prices from the first version. No fixed price loop that makes credits from nothing (§5, research in `docs/ideas/economy.md`).
- Percentage fees and sinks, so they keep working as players get rich (§5.4, §8).
- Server authority. Clients send requests and show results (§9).
- Market state lives on the server outside any location instance (§4.6).
- Everything tunable is data (`data/economy_config.tres`, `content/goods/`, role files).

Out of scope (later specs): the economy job that makes new goods and moves them between stations, AI trade across systems, quests and their rewards (a quest spec will add the main credit faucet), ship purchase, loadout and module stats, fuel and warp fuel, station-owned credits, factions and standing, taxes, contraband, save game, player-to-player trade.

---

## 2. Vocabulary

| Term | Meaning |
|---|---|
| Credit | The one currency. A whole number (`int`). |
| Good | A tradeable item type with a volume, a mass and a base price. 8 at the start (§4.1). |
| Unit | One piece of a good. Cargo and stock are whole units. |
| Hold | A ship's cargo space, measured in volume units (vu). |
| Stock | Units of a good that a station holds. |
| Target | The stock a station of a role moves toward. |
| Market | The stock of one station, kept by `EconomyService`. |
| Wallet | A balance of credits kept by `EconomyService`. |
| Faucet / sink | A way credits enter / leave the game (§6.3). |
| Tick | The server job that updates every market (§7). |

---

## 3. Decisions

User (2026-12-11):

| # | Decision |
|---|---|
| 1 | One currency, credits. Build so it can scale. |
| 2 | Ships have a hold. Volume is the limit. Mass slows the ship. |
| 3 | 8 goods, one specific item each. |
| 4 | Base price per good. Buy and sell have a spread. A server job updates the economy about every 10 minutes. |
| 5 | Repair now. No fuel. |
| 6 | Start with 2,000 credits (check when prices exist). |

Agent decisions (confirm or change; each is flagged in `decisions_log.md`):

| # | Decision | Why |
|---|---|---|
| A1 | The role price modifier of the idea file is replaced by a per-role **target stock**. A producer has a high target (cheap), a consumer a low one (dear). | One mechanism, no extra number, and prices react to stock. |
| A2 | Cargo is **per ship**. Only the controlled, docked ship trades in this iteration. | A fleet trade UI is a later step. Escorts start with empty holds. |
| A3 | Stations have **infinite credits** and infinite appetite up to their stock capacity. | Station wallets are a later economy step. |
| A4 | A wallet belongs to the `PlayerRecord`. It is lost when the peer's grace ends. | There is no account or save yet. |
| A5 | Cargo is lost when its ship is destroyed. | Salvage drops come with the quest and loot work. |

---

## 4. Data

### 4.1 `GoodDefinition` — `content/goods/<id>/good.tres` (new)

`core/resources/GoodDefinition.gd`, found by `ContentRegistry` (`goods`, same scan as `station_roles`).

| Field | Type | Meaning |
|---|---|---|
| `id` | `StringName` | Unique, equals the folder name. |
| `display_name` | `String` | Shown in the market. |
| `description` | `String` | One line. |
| `category` | `StringName` | `raw`, `processed`, `made`, `consumer`, `other`. Used for UI grouping only. |
| `volume` | `float` | Volume units (vu) of one unit. |
| `mass` | `float` | Mass of one unit, in the same unit as `base_stats.mass`. |
| `base_price` | `int` | Credits per unit at stock = target. |
| `icon` | `Texture2D` | Optional. The user supplies images. |

First goods and first values (to tune in play):

| id | display_name | category | volume | mass | base_price |
|---|---|---|---|---|---|
| `iron_ore` | Iron Ore | raw | 1.0 | 3.0 | 20 |
| `water_ice` | Water Ice | raw | 1.0 | 1.5 | 15 |
| `steel_ingots` | Steel Ingots | processed | 0.5 | 4.0 | 60 |
| `circuit_boards` | Circuit Boards | made | 0.2 | 0.4 | 150 |
| `medical_kits` | Medical Kits | made | 0.2 | 0.3 | 120 |
| `missile_warheads` | Missile Warheads | made | 0.5 | 2.0 | 200 |
| `ration_packs` | Ration Packs | consumer | 0.3 | 0.3 | 30 |
| `scrap_metal` | Scrap Metal | other | 1.0 | 2.5 | 12 |

Bulky cheap goods (ore, ice, scrap) fill a hold fast. Dense valuable goods (boards, kits) pay more per vu.

### 4.2 `StationRoleDefinition.economy` (new field)

`@export var economy: Array[Dictionary]` of `{"good": StringName, "kind": StringName, "target": int, "rate": int}`:

- `kind`: `produces` (stock rises by `rate` per tick), `consumes` (stock falls by `rate` per tick), `trades` (no rate).
- `target`: stock the market moves toward. Must be > 0.
- A market lists only the goods in its role's `economy`. Any other good is `no_market` for that station.

First role tables (first values, to tune; `target` / `rate`):

| Role | Entries |
|---|---|
| `mining` | iron_ore produces 400/40, water_ice produces 400/40, scrap_metal trades 100, ration_packs consumes 60/6, medical_kits consumes 30/3 |
| `manufacturing` | iron_ore consumes 100/20, steel_ingots produces 200/20, circuit_boards produces 120/10, water_ice consumes 80/8, ration_packs consumes 60/6 |
| `outpost` | ration_packs consumes 40/4, medical_kits consumes 20/2, iron_ore trades 60, water_ice trades 60 |
| `garrison` | missile_warheads consumes 60/6, ration_packs consumes 80/8, medical_kits consumes 40/4, steel_ingots trades 80 |
| `shipyard` | steel_ingots consumes 150/15, circuit_boards consumes 80/8, scrap_metal trades 100, ration_packs consumes 50/5 |
| `trade_hub` | all 8 goods `trades`, target 100 each (50 for missile_warheads) |

### 4.3 `EconomyConfig` — `data/economy_config.tres` (new)

`core/resources/EconomyConfig.gd`, loaded by `ContentRegistry.get_economy_config()`.

| Field | Default | Meaning |
|---|---|---|
| `starting_credits` | 2000 | Wallet of a new `PlayerRecord`. |
| `tick_sec` | 600 | Seconds between ticks (§7). |
| `price_slope` | 1.0 | Price change per unit of stock shortfall (§5.1). |
| `price_min_factor` | 0.5 | Lowest price factor. |
| `price_max_factor` | 2.0 | Highest price factor. |
| `spread` | 0.10 | Total gap between the buy and sell price (§5.2). |
| `capacity_factor` | 2.0 | Stock capacity = `target` × this. |
| `restore_fraction` | 0.25 | Share of the gap to the target closed per tick (§7). |
| `initial_stock_min` / `_max` | 0.5 / 1.5 | Start stock = target × a seeded random value in this range. |
| `repair_value_fraction` | 0.25 | Repair cost of a ship at 0 hull, as a share of its `base_value` (§8). |
| `max_trade_units` | 1000 | Most units in one request (bounds the price loop). |

### 4.4 Ship data (new fields)

- `ShipDefinition.base_value: int` — credits. Used for repair cost (§8). First values: fighter 1,500; larger classes scale up.
- `base_stats["cargo_volume"]: float` — hold size in vu. Part deltas may add to it, as for other stats. First values: fighter 20.
- `Ship.cargo: Dictionary` (good id → units, whole numbers). `Ship.set_cargo(c)` sets it and applies mass (§4.7).
- `ShipTransferRecord` gets a key `cargo` (Dictionary). Warp transfer and docking store and restore it. A record without the key means an empty hold.

### 4.5 Wallet and ledger (server, `EconomyService`)

```
wallets: Dictionary          # account key (String) -> balance (int, never < 0)
ledger:  Dictionary          # reason (StringName) -> total credits moved since server start
```

- `account key` for a player is `"player:" + str(peer_id)` for now (A4). Other kinds (`"org:…"`, `"faction:…"`) are allowed later with no change to the API.
- API (server only): `balance(key) -> int`, `credit(key, amount, reason)`, `debit(key, amount, reason) -> bool` (false and no change when the balance is too low). `amount` > 0.
- `reason` is one of `start`, `trade_sell`, `trade_buy`, `repair` (later: `quest`, and more). `credit` adds to `ledger[reason]`; `debit` subtracts. The ledger is for balance monitoring (§6.3), not for gameplay.

### 4.6 `StationMarket` (server)

```
markets: Dictionary          # station key (String) -> { "role": StringName, "stock": { good id -> int } }
```

- Created lazily on the first request for a station key. The role comes from the station node the request names (instance side, §9.2). Initial stock = `target × lerp(initial_stock_min, initial_stock_max, r)` rounded, where `r` is a value from an RNG seeded by `hash(station key + good id)`. The same key always gives the same first stock.
- Stock stays within `0 … target × capacity_factor`.
- Lives in `EconomyService`, a node of `Session` on the server. It is **not** in a `LocationInstance`: an instance sleeps and is freed (instance isolation). `to_dict()` / `from_dict()` exist so a later save game can store `wallets`, `markets` and `ledger`.

### 4.7 Cargo mass

`Ship.set_cargo(c)` sets `mass = stats mass + Σ units × good.mass` and recomputes `inertia` as in `initialize_stats`. Thruster force is unchanged, so acceleration, turn rate and top speed fall through the existing physics. This writes no position, rotation or velocity, so the physics-only rule is not touched. Add one row to the rule table (physics spec §2.1): `Ship.set_cargo` — mass only.

Hold used = `Σ units × good.volume`. A change must keep used ≤ `cargo_volume`.

---

## 5. Pricing (pure, `gameplay/economy/Pricing.gd`)

All functions are `static`, no node, no RNG. Rounding is chosen so the station never loses a credit to rounding.

### 5.1 Price factor

`ratio = stock / target`; `factor = clamp(1 + price_slope × (1 − ratio), price_min_factor, price_max_factor)`; `mid = base_price × factor`.

With the defaults: stock 0 → ×2.0, stock = target → ×1.0, stock ≥ 1.5 × target → ×0.5.

### 5.2 Buy and sell price of one unit

- Player buys (station sells): `ceil(mid × (1 + spread / 2))`.
- Player sells (station buys): `floor(mid × (1 − spread / 2))`.

### 5.3 Price of n units

Units are priced one at a time, and the stock moves after each unit:

- Buy n: `Σ i = 0 … n−1` of the buy price at `stock − i`. Needs `n ≤ stock`.
- Sell n: `Σ i = 0 … n−1` of the sell price at `stock + i`. Needs `stock + n ≤ capacity`.

`Pricing.quote(good, stock, target, side, n, cfg) -> { "total": int, "units": int }`. `units` is how many units fit; the caller checks it against `n`.

### 5.4 Why this holds

- A buy then a sell of the same units at one station always loses at least the spread.
- A trade loop between two stations earns less per unit as the trader moves stock (each unit moves the price). The tick restores stock slowly (§7), so the profit per hour is bounded.
- The spread and the repair cost are percentages, so they keep their effect as wallets grow (§6.3).

---

## 6. Trade, credits

### 6.1 Trade (pure, `gameplay/economy/Trade.gd`)

`Trade.execute(market, wallet, cargo, hold_capacity, good, side, n, cfg) -> Dictionary` works on plain data and returns `{ "ok": bool, "reason": String, "total": int, ... }` plus the changed values. It either changes everything or nothing. Checks in this order:

1. `n` in `1 … max_trade_units`. Else `bad_amount`.
2. The good is in the role's `economy`. Else `no_market`.
3. Buy: `n ≤ stock` (else `no_stock`); the hold has room: `used + n × volume ≤ capacity` (else `hold_full`); the wallet holds `total` (else `no_credits`).
4. Sell: the cargo holds `n` (else `no_cargo`); `stock + n ≤ capacity` (else `station_full`).
5. Apply: stock, cargo, wallet (`debit` with reason `trade_buy`, or `credit` with `trade_sell`).

### 6.2 Where it runs

`DockingService` (per instance) stores the docked ship's record, so it owns the cargo. On `trade_requested` it checks that the player's controlled ship is stored at that station, that the station has a working `market` (`Station.services`), and that the ship is not `undocking`. It then calls `Trade.execute` with the market and wallet from `EconomyService` and writes the new `cargo` into the stored record. Instance services may call `Session` services (as `DockingService` already calls `Session.record_of_ship`). Only the ship that the peer controls trades (A2).

### 6.3 Faucets and sinks

| Reason | Kind | Note |
|---|---|---|
| `start` | faucet | Starting credits. |
| `trade_sell` | faucet | A sale to a station adds credits that no player lost. |
| `trade_buy` | sink | A purchase removes credits. |
| `repair` | sink | §8. |
| `quest` | faucet | Later (quest spec). The main faucet; it needs a cap. |

At every tick `EconomyService` prints `[Economy] ledger` with the totals and the net (faucets − sinks) since the last tick. This is how balance is watched while tuning.

---

## 7. Economy tick

`EconomyService` runs a `Timer` (`tick_sec`, server only, not in a physics frame). For each existing market, for each good of its role:

1. Production / consumption: `produces` → `stock += rate`; `consumes` → `stock −= rate`.
2. Restore: `stock += round((target − stock) × restore_fraction)`.
3. Clamp to `0 … capacity`.

The tick is deterministic (no RNG) and cheap: markets × goods, only markets that exist. It does not move goods between stations. That is the later economy job and AI trade (idea file). Each market's change is applied together, so no client sees a half-updated market.

PerformanceMonitor: `Economy.tick` (whole tick) and `Economy.trade` (one `Trade.execute`). Add to `core_spec.md §7` when built.

---

## 8. Repair

The `repair` function of a working module of the station enables repair.

- Cost of a ship: `ceil(missing_hull / hull_max × repair_value_fraction × base_value)`. `missing_hull = hull_max − hull`, both from the stored record and the ship's resolved stats. Shield is free (it regenerates).
- A request names a list of the player's own ships stored at this station. The cost is the sum. It is all or nothing: one `debit` with reason `repair`, then every record gets `hull = hull_max`.
- A ship with no missing hull costs 0 and is not listed.
- Pure helper `Repair.cost(hull, hull_max, base_value, cfg) -> int`.

---

## 9. Requests, signals and network

Scope tags as in `core_spec.md §5.1`: `[G→I]` client to server request, `[G owner]` server to the owning client.

### 9.1 Requests (client → server)

| Signal | Arguments | Router action |
|---|---|---|
| `request_market(station_key)` | `String` | Needs `rec.docked_at == station_key`. Else `economy_result` with `not_docked`. Replies with `market_snapshot`. |
| `request_trade(station_key, good, units, side)` | `String, StringName, int, StringName` (`&"buy"` or `&"sell"`) | Same dock check. Emits `trade_requested(peer, station_key, good, units, side)` on every server bus; the service that stores the ship handles it (as `undock_requested`). |
| `request_repair(station_key, ship_ids)` | `String, Array` | Same dock check, and `rec.owns` for every id. Emits `repair_requested(peer, station_key, ids)` the same way. |

Instance signals (server): `trade_requested`, `repair_requested` `[I]`.

### 9.2 Owner events (server → owning client)

Sent as `docked` is: `Session.to_peer(owner, Session.client_emit, [name, args], true, size)`, reliable.

| Signal | Arguments |
|---|---|
| `wallet_changed` `[G owner]` | `balance: int`. Sent on join and on every change. |
| `market_snapshot` `[G owner]` | `station_key: String, rows: Array, tick_in_sec: float`. A row: `{ good, stock, capacity, buy_price, sell_price }` (the price of **one** unit now). |
| `cargo_changed` `[G owner]` | `ship_id: int, cargo: Dictionary, used: float, capacity: float`. |
| `economy_result` `[G owner]` | `kind: StringName` (`trade`, `repair`, `market`), `ok: bool`, `reason: String`, `info: Dictionary` (`total`, `good`, `units`, `side`). |

Reasons: `not_docked`, `not_owner`, `no_market`, `bad_amount`, `no_stock`, `hold_full`, `no_credits`, `no_cargo`, `station_full`, `no_service` (no working `market` / `repair`), `busy` (ship undocking).

After a successful trade the server sends `economy_result`, `wallet_changed`, `cargo_changed` and a fresh `market_snapshot` for that station. The client never computes a price it acts on; the quote in the UI comes from the rows and is shown as an estimate for n units. The server price is final.

### 9.3 Cargo on the ship in the world

The owner sees `cargo_changed` while the ship is in the world too (after undock or on join), so the hold shows in the HUD later. The snapshot protocol does not carry cargo. Replica ships do not need it (mass only matters where physics runs).

---

## 10. UI (station screen tabs, `system-docking.md §12.3`)

Rules: `UITokens`, `style_button`, `panel_style`; no own colours or font sizes (`test/UIStyleCheck.tscn`).

- **Header (all tabs):** `CREDITS <n>` on the right of the title. `HOLD <used> / <capacity> VU` and the mass added.
- **MARKET tab:** a table. Columns: GOOD, STOCK, BUY, SELL, HELD. One row per good of the role. The player selects a row and an amount (1, 10, MAX buttons and a field) and presses BUY or SELL. The line below shows the estimated total and the reason a button is disabled (`HOLD FULL`, `NO CREDITS`, `NO STOCK`). Rows refresh from `market_snapshot` after each result.
- **REPAIR tab:** one row per own ship stored here with missing hull: name, HULL %, COST. `REPAIR ALL` pays the sum. Empty list: `NOTHING TO REPAIR`.
- The `UNDOCK` button stays in the footer. Trade and repair requests are blocked while `waiting`.
- Goods icons: optional per good (`GoodDefinition.icon`); a text row works without them.

---

## 11. Edge cases

- Peer leaves while docked: ships and the wallet go at the end of the grace period (A4).
- Server restart: markets restart from the seeded initial stock; wallets restart at `starting_credits` (no save).
- Two players trade at one station in the same frame: the server handles requests one after the other; the second sees the new stock.
- A station loses its `market` module (damaged) while a player has the tab open: the next request answers `no_service`.
- A ship with cargo is destroyed: the cargo is lost (A5).
- A ship with cargo warps: the `cargo` key of the transfer record keeps it.
- A good id missing from `content/goods` in a role file: `ContentRegistry` warns at load; the entry is ignored.

---

## 12. Files

New: `core/resources/GoodDefinition.gd`, `core/resources/EconomyConfig.gd`, `data/economy_config.tres`, `content/goods/<id>/good.tres` (8), `gameplay/economy/Pricing.gd`, `Trade.gd`, `Repair.gd`, `EconomyService.gd`, `ui/station/MarketTab.gd`, `ui/station/RepairTab.gd`.

Changed: `StationRoleDefinition.gd` + 6 role files (`economy`), `ShipDefinition.gd` (`base_value`) + ship files, `ContentRegistry.gd` (`goods`, config), `Ship.gd` (`cargo`, `set_cargo`), `ShipFactory.gd` and the transfer record (`cargo`), `PlayerRecord.gd` (wallet key), `Session.gd` (owns `EconomyService`), `RequestRouter.gd`, `DockingService.gd`, `GameEventBus.gd`, `LocationEventBus.gd`, `ui/station/StationScreen.gd`, `ui/UITokens.gd`, `SIGNAL_CATALOG.md`, `core_spec.md §7`, physics spec §2.1, `docs/SYSTEMS.md`.

---

## 13. Tests

| Check | What it proves |
|---|---|
| `test/EconomyPricingCheck.tscn` (headless) | Factor at ratio 0 / 1 / 1.5; clamps; buy ceil, sell floor; n-unit quote moves price each unit; buy-then-sell at one station loses at least the spread. |
| `test/EconomyTradeCheck.tscn` | Each reason (`no_stock`, `hold_full`, `no_credits`, `no_cargo`, `station_full`, `bad_amount`, `no_market`) changes nothing; a good trade changes stock, cargo and wallet together; a round trip loses credits. |
| `test/EconomyTickCheck.tscn` | Producer rises, consumer falls, restore closes the gap, clamp, determinism; initial stock the same for the same key. |
| `test/EconomyArbitrageCheck.tscn` | Simulates a trader between a producer and a consumer for 24 ticks with a fixed hold: profit per tick falls as stock moves and stays below a bound. Also prints the ledger net. |
| `test/CargoMassCheck.tscn` | `set_cargo` changes mass and inertia; acceleration with a full hold is lower; no position / velocity write (`PhysicsOnlyCheck` still passes). |
| `test/EconomyRepairCheck.tscn` | Cost formula, all-or-nothing, shield free. |
| `test/EconomyLiveTest.tscn` (movie mode, like `DockingLiveTest`) | Dock at `sol_start/station_1`, open the market, buy and sell, repair, undock with the cargo; credits and hold match on the client. |
| `StationScreenCheck`, `DockingUICheck`, `UIStyleCheck` | Still pass. |
| `HostedSessionTest` (extend) | A client bot trades; the host sees no change to its own wallet; both see the same market after the other trades. |

---

## 14. Phase plan

| Phase | Scope | Acceptance |
|---|---|---|
| E1 | Data and pure core: `GoodDefinition`, 8 goods, `EconomyConfig`, role `economy`, `Pricing`, `Trade`, `Repair`, ContentRegistry | Pricing, Trade, Repair checks PASS |
| E2 | Server: `EconomyService` (wallets, markets, tick, ledger), `Ship.cargo` + mass, transfer record key, router and `DockingService` wiring, owner events | Tick, Arbitrage, CargoMass checks PASS; LocationWarpTest, DockingCheck PASS |
| E3 | Station screen: header credits and hold, MARKET tab | UI checks PASS; live trade |
| E4 | REPAIR tab | Repair live; checks PASS |
| E5 | Tuning pass on the first values (prices, targets, hold sizes, 2,000 starting credits) with the ledger | User judges in play |

After E5: the quest spec (kill contract, haul goods; main faucet), the save game, the economy job and AI trade (design interview first).

---

## 15. Open items

1. Station credits and a finite appetite (A3).
2. Fleet trade: holds for escorts, a hold for each docked ship in the UI (A2).
3. Wallet identity and save game (A4).
4. The economy job that makes and moves goods across stations and systems; AI traders.
5. Cargo drops on destruction; salvage.
6. Contraband, taxes and standing by faction.
7. Check the first values (prices, targets, hold sizes) in play; the 2,000 starting credits depend on them.
