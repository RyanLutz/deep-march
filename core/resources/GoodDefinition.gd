extends Resource
class_name GoodDefinition

## A tradeable good (system-economy.md §4.1): content/goods/<id>/good.tres.

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
## raw, processed, made, consumer, other. UI grouping only.
@export var category: StringName = &"other"
## Volume units (vu) of one unit.
@export var volume: float = 1.0
## Mass of one unit, in the unit of `base_stats.mass`.
@export var mass: float = 1.0
## Credits per unit when stock = reference stock.
@export var base_price: int = 1
## Multiplies EconomyConfig.price_slope for this good. Below 1 = steady price.
@export var elasticity: float = 1.0
@export var icon: Texture2D
## Sold only at black markets; a patrol scan takes it (system-trade.md §7).
@export var illegal: bool = false
