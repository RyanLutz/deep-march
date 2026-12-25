extends Resource
class_name EconomyConfig

## Global economy tunables (system-economy.md §4.3): data/economy_config.tres.

## Wallet of a new PlayerRecord.
@export var starting_credits: int = 2000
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
