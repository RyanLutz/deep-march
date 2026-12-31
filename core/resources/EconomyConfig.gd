extends Resource
class_name EconomyConfig

## Global economy tunables (system-economy.md §4.3): data/economy_config.tres.

## Wallet of a new PlayerRecord.
@export var starting_credits: int = 2000
## Ship class -> credits, sold at a station with the `construction` function (system-mining.md §8).
@export var ship_prices: Dictionary = {"civic_atlas": 30000}
## Share of the price paid back for a sold module, weapon, core or part (system-loadout.md §8).
@export var outfit_sell_fraction: float = 0.5
## Hold space of one ship part in a hold (modules, weapons and cores carry their own volume).
@export var part_volume: float = 5.0
## Seconds between economy ticks.
@export var tick_sec: float = 600.0
## Price change per unit of stock shortfall, before the good's elasticity.
@export var price_slope: float = 1.0
## The reference stock covers this many ticks of demand.
@export var coverage_ref_ticks: int = 6
@export var price_min_factor: float = 0.5
@export var price_max_factor: float = 2.0
## Total gap between the buy and the sell price.
@export var spread: float = 0.10
## Stock capacity = reference stock x this.
@export var capacity_factor: float = 2.0
## Share of the gap to a role target closed per tick by outside shipping.
@export var background_trade_fraction: float = 0.10
## Start stock = reference stock x a seeded value in this range.
@export var initial_stock_min: float = 0.5
@export var initial_stock_max: float = 1.5
## Repair cost of a ship at 0 hull, as a share of its base_value.
@export var repair_value_fraction: float = 0.25
## Most units in one trade request (bounds the price loop).
@export var max_trade_units: int = 1000
# ─── Trade depth (system-trade.md) ─────────────────────────────────────────────
## Seeded per-system factor on each good's resting stock: 1 - this .. 1 + this.
@export var system_rest_spread: float = 0.3
## Chance per market and tick (and when a market is made) that a shortage starts.
@export var shortage_chance: float = 0.25
@export var shortage_factor: float = 2.0
@export var shortage_ticks: int = 3
@export var shortage_units: int = 30
@export var contract_count: int = 3
@export var contract_units: int = 20
## Profit of a contract as a share of the cargo value, inside a system.
@export var contract_reward_rate: float = 0.35
## Factor on that share for another system.
@export var contract_far_factor: float = 3.0
@export var contract_minutes: float = 30.0
## Pirates: a check every this many seconds, per player ship with valuable cargo.
@export var ambush_check_s: float = 20.0
@export var ambush_chance: float = 0.08
@export var ambush_min_value: int = 1500
@export var ambush_ref_value: float = 5000.0
@export var ambush_value_per_extra: int = 5000
@export var ambush_max_ships: int = 3
@export var ambush_cooldown_s: float = 300.0
## Inside the detection range of the default AI profile (800 m).
@export var ambush_distance: float = 600.0
@export var ambush_ship_class: String = "axum-fighter-1"
## Faction of the ships that ambush a rich cargo.
@export var ambush_faction: String = ""
@export var ambush_variant: String = "axum_fighter_patrol"
## Share of each cargo stack a destroyed player ship drops.
@export var drop_share: float = 0.5
@export var drop_max_bodies: int = 4
@export var pickup_range: float = 50.0
## Cargo jettison (system-cargo_demand.md §3): jettisoned goods appear this far behind the ship.
@export var jettison_offset_m: float = 60.0
## Cargo value of an AI trade ship with a cargo drop and an empty hold.
@export var demand_ai_cargo_value: int = 2000
@export var scan_range: float = 500.0
@export var scan_seconds: float = 4.0
@export var scan_cooldown_s: float = 180.0
@export var smuggle_fine_rate: float = 0.5
## Role targets of a pirate station (the black market); same form as a role's `economy`.
@export var black_market_economy: Array[Dictionary] = [
	{"good": &"combat_stims", "target": 40, "rest": 1.6}, {"good": &"black_arms", "target": 30, "rest": 0.4},
	{"good": &"scrap_metal", "target": 100, "rest": 1.5}, {"good": &"medical_kits", "target": 40, "rest": 0.4}]
