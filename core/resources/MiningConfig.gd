extends Resource
class_name MiningConfig

## Mining and refining tunables (system-mining.md §10): data/mining_config.tres.

## Asteroid richness from which the grade is medium, then high (§4.2). Below: low.
@export var grade_medium_min: float = 0.45
@export var grade_high_min: float = 0.75
## `look.asteroid_type` -> {ore type: weight} (§4.1). A body type that is not here gives no ore.
@export var body_ore_types: Dictionary = {}
## `look.asteroid_type` -> hardness: the lowest `mine_tier` that gets ore. Missing: 1.
@export var hardness: Dictionary[String, int] = {}
## grade -> {rarity: weight} of one refined unit (§7).
@export var rarity_chances: Dictionary = {}
## ore type -> {rarity: [material good ids]} (§3.2). Equal chance inside a rarity.
@export var materials: Dictionary = {}
## Credits per refined ore unit.
@export var refine_fee: int = 5
## After its target is gone, a miner takes the next body of the same type within this range (§6).
@export var mine_retarget_range_m: float = 1000.0
## A hauler takes ore from the followed ship within this range.
@export var transport_take_range_m: float = 200.0
## Hold point of a mining ship, from the rock surface.
@export var mine_standoff_m: float = 100.0
## Hold point of a hauler, from the followed ship.
@export var follow_distance_m: float = 120.0
## A hauler unloads this far outside the station circle (`Station.nav_radius`), without docking.
@export var unload_range_m: float = 200.0
## Free space around a hold point.
@export var work_clearance_m: float = 40.0
## Ore units per second between two holds, or into station storage.
@export var transfer_units_per_sec: float = 10.0
