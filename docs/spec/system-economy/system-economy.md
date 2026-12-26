# Economy (first iteration: credits, cargo, markets, repair)
*Tier 3 — Implementation Spec. Status: written 2026-12-11, supply and demand model added 2026-12-12 (user confirmed), not built. Source: user decisions 2026-12-11 (`docs/ideas/economy.md`). Parent: `system-stations/system-docking.md §12.3` (the station screen tabs `MARKET` and `REPAIR` get their content here).*

Related: `system-stations/system-stations.md` (roles, `functions`), `system-stations/system-docking.md` (stored-ship record, owner events), `system-physics/system-physics_and_movement.md §2.1` (physics-only rule), `system-netcode/system-netcode.md` (server authority), `system-game_event_bus/SIGNAL_CATALOG.md`, `core_spec.md §5.1, §7`.

---

## 1. Overview and goals

A player has credits and a cargo hold. At a station with a working `market` module the player buys and sells goods. Prices follow the station's stock: a purchase lowers the stock and raises the price, a sale does the reverse. Stations make goods from inputs and use goods, through their working modules (supply and demand). A server job runs this every tick. At a station with a working `repair` module the player pays credits to repair hull.

Goals:

- Credits and cargo that scale: wallets and the ledger are not tied to one player ship (§4.5).
- Stock-driven prices from the first version. No fixed price loop that makes credits from nothing (§5, research in `docs/ideas/economy.md`).
- Real supply and demand: production needs inputs, rates come from the station's working modules, price follows how long the stock lasts (§4.2, §5, §7).
- Percentage fees and sinks, so they keep working as players get rich (§5.4, §8).
- Server authority. Clients send requests and show results (§9).
- Market state lives on the server outside any location instance (§4.6).
- Everything tunable is data (`data/economy_config.tres`, `content/goods/`, role files).

Out of scope (later specs): AI traders and mining ships that move goods between stations and systems (until then a background trade term stands in, §7), quests and their rewards (a quest spec will add the main credit faucet), ship purchase, loadout and module stats, fuel and warp fuel, station-owned credits, factions and standing, taxes, contraband, save game, player-to-player trade.

---

## 2. Vocabulary

| Term | Meaning |
|---|---|
| Credit | The one currency. A whole number (`int`). |
| Good | A tradeable item type with a volume, a mass and a base price. 8 at the start (§4.1). |
| Unit | One piece of a good. Cargo and stock are whole units. |
| Hold | A ship's cargo space, measured in volume units (vu). |
| Stock | Units of a good that a station holds. |
| Target | The stock a market's background trade moves toward (a role table entry). |
| Line | One production rule of a module: inputs, outputs, cycles per tick (§4.2). |
| Demand / supply | Units of a good that the working lines use / make per tick (§5.1). |
| Reference stock | The stock at which the price factor is 1.0 (§5.1). |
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
| A1 | The role price modifier of the idea file is dropped. Price follows stock against a reference stock that comes from demand (§5.1). Production and demand come from the working modules and recipes (§4.2), not from role tables. | Real supply and demand; a damaged module changes the price. **User confirmed 2026-12-12.** |
| A2 | Cargo is **per ship** (confirmed 2026-12-12). Only the controlled, docked ship trades in this iteration. **Changed 2026-12-24 (user), built:** the Sell list combines the inventories (goods and items) of all the player's ships docked at the station, and station item storage; `system-loadout.md` decision 1. | A fleet trade UI is a later step. Escorts start with empty holds. |
| A3 | Stations have **infinite credits** and infinite appetite up to their stock capacity. | Station wallets are a later economy step. Confirmed 2026-12-12 for now. |
| A4 | A wallet belongs to the `PlayerRecord`. It is lost when the peer's grace ends. | There is no account or save yet. Confirmed 2026-12-12. |
| A5 | Cargo is lost when its ship is destroyed. Cargo pods that drop and can be picked up come later, with wreck salvage and the player death and insurance work (one pickup entity for all three). | Confirmed 2026-12-12. |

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
| `base_price` | `int` | Credits per unit when stock = reference stock (§5.1). |
| `elasticity` | `float` | Multiplies `price_slope` for this good. Below 1: steady price (essentials). Above 1: swings more. |
| `icon` | `Texture2D` | Optional. The user supplies images. |

The 12 ores (`<type>_ore_<grade>`, `raw`) and 21 refined materials (`processed`, including `iron` and `water`) are listed in `system-mining/system-mining.md` §3. The table below lists the other goods.

First goods and first values (to tune in play):

| id | display_name | category | volume | mass | base_price | elasticity |
|---|---|---|---|---|---|---|
| `steel_ingots` | Steel Ingots | processed | 0.5 | 4.0 | 60 | 1.0 |
| `circuit_boards` | Circuit Boards | made | 0.2 | 0.4 | 150 | 1.2 |
| `medical_kits` | Medical Kits | made | 0.2 | 0.3 | 120 | 0.6 |
| `missile_warheads` | Missile Warheads | made | 0.5 | 2.0 | 200 | 1.2 |
| `ration_packs` | Ration Packs | consumer | 0.3 | 0.3 | 30 | 0.6 |
| `scrap_metal` | Scrap Metal | other | 1.0 | 2.5 | 12 | 1.0 |
| `strange_crystal` | Strange Crystal | raw | 1.0 | 1.5 | 160 | 1.0 |

Two illegal goods for black markets (`combat_stims`, `black_arms`): `system-trade.md` §7. Role targets can set a resting stock (`rest`): `system-trade.md` §2.

Bulky cheap goods (ore, ice, scrap) fill a hold fast. Dense valuable goods (boards, kits) pay more per vu.

### 4.2 Recipes and role targets

**Lines on modules.** `StationModuleDefinition.production: Array[Dictionary]` (new). Each entry is a **line**:

`{"inputs": {good id: units}, "outputs": {good id: units}, "cycles": int}`

- One cycle takes the inputs and makes the outputs. `cycles` is the most cycles the line runs in one tick.
- A line with no inputs makes goods from nothing (extraction; the stand-in until mining ships exist). A line with no outputs only uses goods (demand).
- A module offers its lines only while it works (`Station.module_working`). A damaged module offers none. So damage cuts supply and raises prices, and repair brings them back.

First lines (to tune; units per tick = `cycles` × units):

| Module | Lines |
|---|---|
| `independent_ore_processor` | extract iron 10 (×4), extract water 6 (×4) |
| `independent_refinery` | 4 iron → 2 steel_ingots (×10); 4 scrap_metal → 2 steel_ingots (×5) |
| `independent_industry_block` | 4 iron → 2 steel_ingots (×3); 2 steel_ingots + 1 water → 2 circuit_boards (×2) |
| `independent_factory` | 2 steel_ingots + 1 water → 2 circuit_boards (×6); 2 water + 1 circuit_boards → 3 medical_kits (×4); 3 water + 1 iron → 6 ration_packs (×6); 3 steel_ingots + 1 circuit_boards → 1 missile_warheads (×4) |
| `independent_habitat_drum` | uses 3 ration_packs + 1 medical_kits (×4) |
| `independent_defense_mount` | uses 1 missile_warheads (×1) |
| `independent_repair_bay` | uses 1 steel_ingots (×2) |
| `independent_yard_gantry` | uses 3 steel_ingots + 1 circuit_boards (×2) |
| `independent_slipway` | uses 3 steel_ingots + 1 circuit_boards (×3) |

Scrap metal has no producer yet: the player brings it (salvage, later). Other modules have no lines.

**Role targets.** `StationRoleDefinition.economy: Array[Dictionary]` of `{"good": StringName, "target": int}` (new). A target is the stock that the background trade (§7) moves the market toward. It models outside shipping until AI traders exist. It also decides which goods the market lists: the goods in the role table plus every good that a line of the station makes or uses. Any other good is `no_market`.

First role targets (to tune):

| Role | Targets |
|---|---|
| `mining` | iron 200, water 200, scrap_metal 100, ration_packs 60, medical_kits 30 |
| `manufacturing` | iron 100, steel_ingots 100, water 80, circuit_boards 80, ration_packs 60 |
| `outpost` | ration_packs 40, medical_kits 20, iron 60, water 60 |
| `garrison` | missile_warheads 60, ration_packs 80, medical_kits 40, steel_ingots 80 |
| `shipyard` | steel_ingots 150, circuit_boards 80, scrap_metal 100, ration_packs 50 |
| `trade_hub` | all goods 100 (missile_warheads 50, strange_crystal 10) |

### 4.3 `EconomyConfig` — `data/economy_config.tres` (new)

`core/resources/EconomyConfig.gd`, loaded by `ContentRegistry.get_economy_config()`.

| Field | Default | Meaning |
|---|---|---|
| `starting_credits` | 2000 | Wallet of a new `PlayerRecord`. |
| `tick_sec` | 600 | Seconds between ticks (§7). |
| `price_slope` | 1.0 | Price change per unit of stock shortfall, before the good's `elasticity` (§5.1). |
| `coverage_ref_ticks` | 6 | Reference stock covers this many ticks of demand (§5.1). |
| `price_min_factor` | 0.5 | Lowest price factor. |
| `price_max_factor` | 2.0 | Highest price factor. |
| `spread` | 0.10 | Total gap between the buy and sell price (§5.2). |
| `capacity_factor` | 2.0 | Stock capacity = reference stock × this. |
| `background_trade_fraction` | 0.10 | Share of the gap to the target closed per tick by outside shipping (§7). |
| `initial_stock_min` / `_max` | 0.5 / 1.5 | Start stock = reference stock × a seeded random value in this range. |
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
- `reason` is one of `start`, `trade_sell`, `trade_buy`, `repair`, `gate_toll` (later: `quest`, and more). `credit` adds to `ledger[reason]`; `debit` subtracts. The ledger is for balance monitoring (§6.3), not for gameplay.

### 4.6 `StationMarket` (server)

```
markets: Dictionary   # station key (String) -> { "role": StringName, "lines": Array, "stock": { good id -> int } }
```

- `lines` is the list of lines of the station's working modules, with their module index. The instance side keeps it current (§9.3). The market keeps the last known list when the instance sleeps or is freed, so the economy keeps running.
- Created on the first `station_economy_changed` or request for a station key. Initial stock of a good = `reference stock × lerp(initial_stock_min, initial_stock_max, r)` rounded, where `r` comes from an RNG seeded by `hash(station key + good id)`. The same key gives the same first stock.
- Stock stays within `0 … capacity` (§5.1).
- Lives in `EconomyService`, a node of `Session` on the server. It is **not** in a `LocationInstance`: an instance sleeps and is freed. `to_dict()` / `from_dict()` exist so a later save game can store `wallets`, `markets` and `ledger`.

### 4.7 Cargo mass

`Ship.set_cargo(c)` sets `mass = stats mass + Σ units × good.mass` and recomputes `inertia` as in `initialize_stats`. Thruster force is unchanged, so acceleration, turn rate and top speed fall through the existing physics. This writes no position, rotation or velocity, so the physics-only rule is not touched. Add one row to the rule table (physics spec §2.1): `Ship.set_cargo` — mass only.

Hold used = `Σ units × good.volume`. A change must keep used ≤ `cargo_volume`.

---

## 5. Pricing (pure, `gameplay/economy/Pricing.gd`)

All functions are `static`, no node, no RNG. Rounding is chosen so the station never loses a credit to rounding.

### 5.1 Demand, supply, reference stock, price factor

Per market and good, from the working lines:

- `demand` = Σ over lines of `input units × cycles` (units per tick).
- `supply` = Σ over lines of `output units × cycles`.
- `reference stock` = `max(role target, ceil(demand × coverage_ref_ticks))`. At least 1.
- `capacity` = `reference stock × capacity_factor`.
- `ratio = stock / reference stock` (the stock covers `ratio × coverage_ref_ticks` ticks of demand).
- `factor = clamp(1 + price_slope × elasticity × (1 − ratio), price_min_factor, price_max_factor)`.
- `mid = base_price × factor`.

With the defaults and elasticity 1: stock 0 → ×2.0, stock = reference → ×1.0, stock ≥ 1.5 × reference → ×0.5. With elasticity 0.6 the swing is smaller (0 → ×1.6, a surplus → ×0.7).

So a station with heavy demand needs more stock before its price falls, a damaged consumer module (less demand) lowers its reference stock, and a damaged producer (less supply) lets stock run down and the price climb.

### 5.2 Buy and sell price of one unit

- Player buys (station sells): `ceil(mid × (1 + spread / 2))`.
- Player sells (station buys): `floor(mid × (1 − spread / 2))`.

### 5.3 Price of n units

Units are priced one at a time, and the stock moves after each unit:

- Buy n: `Σ i = 0 … n−1` of the buy price at `stock − i`. Needs `n ≤ stock`.
- Sell n: `Σ i = 0 … n−1` of the sell price at `stock + i`. Needs `stock + n ≤ capacity`.

`Pricing.quote(good, stock, reference, side, n, cfg) -> { "total": int, "units": int }`. `units` is how many units fit; the caller checks it against `n`. `Pricing.market_goods(targets, lines) -> Array[String]`, `Pricing.flows(lines) -> { good id: { "demand": int, "supply": int } }` and `Pricing.reference_stock(role_target, demand, cfg) -> int` are pure too.

### 5.4 Why this holds

- A buy then a sell of the same units at one station always loses at least the spread.
- A trade loop between two stations earns less per unit as the trader moves stock. The tick restores stock only through production and slow background trade (§7), so the profit per hour is bounded.
- A shortage spreads up a chain: no ore, no ingots, no boards, no kits, no rations. Each step shows as a rising price, so the player sees where goods are needed.
- The spread and the repair cost are percentages, so they keep their effect as wallets grow (§6.3).

---

## 6. Trade, credits

### 6.1 Trade (pure, `gameplay/economy/Trade.gd`)

`Trade.execute(market, balance, cargo, hold_capacity, good, side, n, goods, cfg) -> Dictionary` works on plain data (`market` = `{stock, targets, lines}`) and changes nothing in place. It returns `{ ok, reason, total, units, stock (new stock of the good), cargo (new), balance (new), ledger (&"trade_buy" / &"trade_sell") }`; the caller applies the new values. So it is all or nothing. Checks in this order:

1. `n` in `1 … max_trade_units`. Else `bad_amount`.
2. The good is on the market's list (§4.2). Else `no_market`.
3. Buy: `n ≤ stock` (else `no_stock`); the hold has room: `used + n × volume ≤ capacity` (else `hold_full`); the wallet holds `total` (else `no_credits`).
4. Sell: the cargo holds `n` (else `no_cargo`); `stock + n ≤ capacity` (else `station_full`).
5. Result: new stock, cargo and balance, and the ledger reason. `EconomyService` applies them and books the ledger.

### 6.2 Where it runs

`DockingService` (per instance) stores the docked ship's record, so it owns the cargo. On `trade_requested` it checks that the player's controlled ship is stored at that station, that the station has a working `market` (`Station.services`), and that the ship is not `undocking`. It then calls `Trade.execute` with the market and wallet from `EconomyService` and writes the new `cargo` into the stored record. Instance services may call `Session` services (as `DockingService` already calls `Session.record_of_ship`). Only the ship that the peer controls trades (A2).

### 6.3 Faucets and sinks

| Reason | Kind | Note |
|---|---|---|
| `start` | faucet | Starting credits. |
| `trade_sell` | faucet | A sale to a station adds credits that no player lost. |
| `trade_buy` | sink | A purchase removes credits. |
| `repair` | sink | §8. |
| `gate_toll` | sink | Common jump gate toll (`system-sites_gate.md` §3, §6): one toll per gate jump, taken when the jump is accepted, given back (same reason) if the charge ends without a jump. |
| `quest` | faucet | Later (quest spec). The main faucet; it needs a cap. |

At every tick `EconomyService` prints `[Economy] ledger` with the totals and the net (faucets − sinks) since the last tick. This is how balance is watched while tuning.

---

## 7. Economy tick

`EconomyService` runs a `Timer` (`tick_sec`, server only, not in a physics frame). For each existing market, in this order:

1. **Lines.** Take the lines in order (module index, then line index). For a line, `n = cycles`. Each input limits `n` to `floor(stock / units)`. Each output limits `n` to `floor((capacity − stock) / units)`. Then take `n × units` of each input and add `n × units` of each output. An earlier line can use up an input that a later line needs; the fixed order keeps the tick deterministic.
2. **Background trade.** For each good with a role target: `stock += round((target − stock) × background_trade_fraction)`. It stands in for outside shipping: it feeds a consumer and drains a producer's surplus. AI traders and mining ships replace it later.
3. **Clamp** each stock to `0 … capacity`.

The tick is deterministic (no RNG) and cheap: markets × lines. Each market's change is applied as a whole, so no client sees a half-updated market. The tick does not move goods between stations.

A market with a station that is not loaded still ticks with its last known lines.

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
| `request_repair_quote(station_key)` | `String` | Same shape check (one `String`) and dock check as `request_market`. Emits `repair_quote_requested(peer, station_key)` on every server bus. Replies with `repair_quote` (E4: the client does not know the hull of its stored ships). |

Instance signals (server): `market_requested(peer, station_key)`, `trade_requested`, `repair_requested`, `repair_quote_requested(peer, station_key)`, `station_economy_changed` `[I]`. `market_requested` (added in E2) is the same path as `trade_requested`: the router checks the dock, and the `DockingService` that stores the ship checks the service and answers with `wallet_changed`, `cargo_changed` and `market_snapshot` (or `economy_result` with the reason). A request from a peer whose ship is not docked here gets `economy_result` `not_docked` from the router.

### 9.2 Owner events (server → owning client)

Sent as `docked` is: `Session.to_peer(owner, Session.client_emit, [name, args], true, size)`, reliable.

| Signal | Arguments |
|---|---|
| `wallet_changed` `[G owner]` | `balance: int`. Sent on join, when the controlled ship docks, and on every change. |
| `market_snapshot` `[G owner]` | `station_key: String, rows: Array, tick_in_sec: float`. A row: `{ good, stock, capacity, supply, demand, buy_price, sell_price }` (`supply` and `demand` in units per tick; the prices are for **one** unit now). |
| `cargo_changed` `[G owner]` | `ship_id: int, cargo: Dictionary, used: float, capacity: float`. |
| `repair_quote` `[G owner]` | `station_key: String, ships: Array`. An entry: `{ id: int (net_id), name: String, hull: float, hull_max: float, cost: int }`, one per ship of the peer stored at that key in this instance with `hull < hull_max`, the controlled ship first, then by id. `name` is `ShipDefinition.display_name` (the class name; the variant name is not used). `cost` is `Repair.cost`. An empty list means nothing to repair. |
| `economy_result` `[G owner]` | `kind: StringName` (`trade`, `repair`, `market`), `ok: bool`, `reason: String`, `info: Dictionary` (`total`, `good`, `units`, `side`). |

Reasons: `bad_request` (wrong argument shape or an empty repair list; the router checks it before anything else), `not_docked`, `not_owner`, `no_market`, `bad_amount`, `no_stock`, `hold_full`, `no_credits`, `no_cargo`, `station_full`, `no_service` (no working `market` / `repair`), `busy` (ship undocking), `not_stored` (a repair request names an own ship that is not stored at this station while another ship of the peer is; all or nothing).

`request_repair_quote` is answered by the `DockingService` that stores ships of the peer at that key (no reply from an instance that stores none). It checks `busy` and `no_service` (`repair`) as a repair does; a refusal is `economy_result(&"repair", false, reason)`. After a successful `request_repair` the server sends `economy_result`, `wallet_changed` (the debit sends it) and a fresh `repair_quote` (empty when all are repaired). A `request_repair` where the instance stores no ship of the peer at that key gets no reply from that instance; the dock check of the router means some instance stores one, so the peer is answered by it (`not_stored` or the result).

After a successful trade the server sends `economy_result`, `wallet_changed`, `cargo_changed` and a fresh `market_snapshot` for that station. The client never computes a price it acts on; the quote in the UI comes from the rows and is shown as an estimate for n units. The server price is final.

### 9.3 Lines from the station

`Station.economy_lines() -> Array[Dictionary]` (pure from the working modules, with the module index) is called when the station spawns and when a module's working state changes. The station emits `station_economy_changed(station_key, role, lines)` `[I]` on its instance bus. `EconomyService` connects to every server bus (as the router does) and stores the result in the market.

### 9.4 Cargo on the ship in the world

The owner sees `cargo_changed` while the ship is in the world too (after undock or on join), so the hold shows in the HUD later. The snapshot protocol does not carry cargo. Replica ships do not need it (mass only matters where physics runs).

---

## 10. UI (station screen tabs, `system-docking.md §12.3`)

Rules: `UITokens`, `style_button`, `panel_style`; no own colours or font sizes (`test/UIStyleCheck.tscn`).

- **Header (all tabs):** `CREDITS <n>` on the right of the title. `HOLD <used> / <capacity> VU` and the mass added.
- **MARKET tab:** a table. Columns: GOOD, STOCK, SUPPLY and DEMAND (units per tick, `+n` / `−n`), BUY, SELL, HELD. One row per good of the role. The player selects a row and an amount (1, 10, MAX buttons and a field) and presses BUY or SELL. The line below shows the estimated total and the reason a button is disabled (`HOLD FULL`, `NO CREDITS`, `NO STOCK`). `MAX` = the largest amount that fits: buy `min(stock, hold room / volume, credits / one-unit buy price)`, sell `min(held, station room)`. In `MAX` mode the field is empty and each button uses its own maximum. The line below shows `BUY <n × buy price> CR · SELL <n × sell price> CR (ESTIMATE)` (units × the one-unit price of the row, not a full `Pricing.quote`), and for a disabled side `BUY: <reason>` / `SELL: <reason>` (`NO STOCK`, `HOLD FULL`, `NO CREDITS`, `NOTHING TO SELL`, `STATION FULL`, `ONLY n HELD`, `ONLY n IN STOCK`). Rows refresh from `market_snapshot` of the current station only. A trade result (`BOUGHT 10 IRON ORE · 215 CR`, or the reason text) shows in a status label under the estimate, not a toast. Both buttons stay disabled while a request is pending (until `economy_result` of kind `trade`) and while `waiting`. The screen sends `request_market` once when it opens docked and again when MARKET is selected. Texts: `UITokens.ECON_*`, `ECONOMY_REASON_TEXT`.
- **MARKET layout (2026-12-24, user: "spruce up that ui"):** the table fills the left side. The right side is a detail panel of the selected good: picture, name, description, BUY and SELL price with the difference from the base price in percent, a stock bar, the best remembered sell price at another station, then the amount row and BUY / SELL. The first good is selected when none is. A price that is good for the player is `STATUS_SUCCESS`, a bad one `STATUS_WARNING` (more than `ECON_PRICE_NEAR` from the base price); a good in shortage has a `STATUS_WARNING` name. ITEMS and CONTRACTS use one card per entry (picture, text, stats, button); a deposit or a volume that the player cannot meet is `STATUS_DANGER` and disables ACCEPT. PRICES lists the best remembered routes (buy at A, sell at B, profit per unit) and then one card per remembered station.
- **REPAIR tab:** one row per own ship stored here with missing hull: name, HULL % (whole percent of `hull / hull_max`), COST (`<n> CR`). Rows come from `repair_quote` of the current station only (a quote for another key is ignored; the state is cleared on a station change). Footer: `TOTAL <sum> CR` and `REPAIR ALL` (sends `request_repair(station_key, all listed ids)`). `REPAIR ALL` is disabled with a reason line for: empty list (`NOTHING TO REPAIR`, shown in place of the table), not enough credits (`NO CREDITS`, from the last `wallet_changed`), request pending (until `economy_result` of kind `repair`), and `waiting`. Result line: `REPAIRED <n> SHIP(S) · <total> CR` or the reason text. The screen sends `request_repair_quote` when it opens docked with the `repair` service and when REPAIR is selected. A persistent node of the screen (as MARKET), so it hears events on any tab. Texts: `UITokens.ECON_*`.
- The `UNDOCK` button stays in the footer. Trade and repair requests are blocked while `waiting`.
- Goods icons: optional per good (`GoodDefinition.icon`); a text row works without them. The MARKET row shows the icon left of the name, `ECON_ICON_PX` square; the row is `ECON_ROW_HEIGHT` high. The 8 starting goods have `content/goods/<id>/icon.png` (512 px, mipmaps), made with the `item-art` skill.

---

## 11. Edge cases

- Peer leaves while docked: ships and the wallet go at the end of the grace period (A4).
- Server restart: markets restart from the seeded initial stock; wallets restart at `starting_credits` (no save).
- Two players trade at one station in the same frame: the server handles requests one after the other; the second sees the new stock.
- A producer module is damaged: its lines stop, stock runs down, the price rises. A consumer module is damaged: demand falls, the reference stock falls, the price falls.
- A station loses its `market` module (damaged) while a player has the tab open: the next request answers `no_service`.
- A ship with cargo is destroyed: the cargo is lost (A5).
- A ship with cargo warps: the `cargo` key of the transfer record keeps it.
- A good id missing from `content/goods` in a role file or a line: `ContentRegistry` warns at load; the entry is ignored.

---

## 12. Files

New: `core/resources/GoodDefinition.gd`, `core/resources/EconomyConfig.gd`, `data/economy_config.tres`, `content/goods/<id>/good.tres` (8), `gameplay/economy/Pricing.gd`, `Cargo.gd` (pure volume and mass of a hold), `Trade.gd`, `Repair.gd`, `EconomyService.gd`, `ui/station/MarketTab.gd`, `ui/station/RepairTab.gd`.

Changed: `StationRoleDefinition.gd` + 6 role files (`economy` targets), `StationModuleDefinition.gd` + the module files in §4.2 (`production`), `Station.gd` (`economy_lines`), `ShipDefinition.gd` (`base_value`) + ship files, `ContentRegistry.gd` (`goods`, config), `Ship.gd` (`cargo`, `set_cargo`), `ShipFactory.gd` and the transfer record (`cargo`), `PlayerRecord.gd` (wallet key), `Session.gd` (owns `EconomyService`), `RequestRouter.gd`, `DockingService.gd`, `GameEventBus.gd`, `LocationEventBus.gd`, `ui/station/StationScreen.gd`, `ui/UITokens.gd`, `SIGNAL_CATALOG.md`, `core_spec.md §7`, physics spec §2.1, `docs/SYSTEMS.md`.

---

## 13. Tests

| Check | What it proves |
|---|---|
| `test/EconomyDataCheck.tscn` (E1) | 8 goods, config, role targets, module lines load and name known goods; every good has a producer (scrap: salvage later) and a user. |
| `test/EconomyPricingCheck.tscn` (headless) | Factor at ratio 0 / 1 / 1.5; clamps; buy ceil, sell floor; n-unit quote moves price each unit; buy-then-sell at one station loses at least the spread. |
| `test/EconomyTradeCheck.tscn` | Each reason (`no_stock`, `hold_full`, `no_credits`, `no_cargo`, `station_full`, `bad_amount`, `no_market`) changes nothing; a good trade changes stock, cargo and wallet together; a round trip loses credits. |
| `test/EconomyTickCheck.tscn` | A line runs only while its inputs and room allow; a missing input stops the output and the shortage reaches the next step of the chain; line order is fixed; background trade closes the gap; clamp; determinism; initial stock the same for the same key; a damaged module changes supply and demand and so the price. |
| `test/EconomyArbitrageCheck.tscn` | Simulates a trader between a producer and a consumer for 24 ticks with a fixed hold: profit per tick falls as stock moves and stays below a bound. Also prints the ledger net. |
| `test/CargoMassCheck.tscn` | `set_cargo` changes mass and inertia; acceleration with a full hold is lower; no position / velocity write (`PhysicsOnlyCheck` still passes). |
| `test/EconomyRepairCheck.tscn` | Cost formula, all-or-nothing, shield free. |
| `test/EconomyLiveTest.tscn` (movie mode, like `DockingLiveTest`) | Dock at the `sol_start/planet_2` hub (a trade hub with repair, system-stations.md §13.7), open the market, buy and sell, repair, undock with the cargo; credits and hold match on the client. |
| `StationScreenCheck`, `DockingUICheck`, `UIStyleCheck` | Still pass. |
| `HostedSessionTest` (extend) | A client bot trades; the host sees no change to its own wallet; both see the same market after the other trades. |

---

## 14. Phase plan

| Phase | Scope | Acceptance |
|---|---|---|
| E1 (built 2026-12-12) | Data and pure core: `GoodDefinition`, 8 goods, `EconomyConfig`, role `economy` targets, module `production` lines, `Pricing` (flows, reference, quote), `Trade`, `Repair`, ContentRegistry | Data, Pricing, Trade, Repair checks PASS |
| E2 (built 2026-12-12) | Server: `EconomyService` (wallets, markets, tick with lines and background trade, ledger), `Station.economy_lines` and `station_economy_changed`, `Ship.cargo` + mass, transfer record key, router and `DockingService` wiring, owner events | Tick, Arbitrage, CargoMass checks PASS; LocationWarpTest, DockingCheck PASS |
| E3 (built 2026-12-12) | Station screen: header credits and hold, MARKET tab | UI checks PASS; live trade |
| E4 (built 2026-12-12) | REPAIR tab, `request_repair_quote` / `repair_quote`, `not_stored` | RepairTabCheck, EconomyServiceCheck PASS; screenshot checked |
| E5 | Tuning pass on the first values (prices, targets, hold sizes, 2,000 starting credits) with the ledger | User judges in play |

After E5: the quest spec (kill contract, haul goods; main faucet), the save game, AI traders and mining ships (design interview first), cargo pods with salvage and player death.

---

## 15. Open items

1. Station credits and a finite appetite (A3).
2. Fleet trade: holds for escorts, a hold for each docked ship in the UI (A2).
3. Wallet identity and save game (A4).
4. AI traders and mining ships that move goods across stations and systems (replace background trade and the input-free extraction lines).
5. Cargo pods on destruction; salvage (one pickup entity, with player death and insurance).
6. Contraband, taxes and standing by faction.
7. Check the first values (prices, targets, hold sizes) in play; the 2,000 starting credits depend on them.
