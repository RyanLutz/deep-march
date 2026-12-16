extends Resource
class_name GatesConfig

## Gate settings (system-sites_gate.md §3): data/gates_config.tres, referenced from SitesConfig.gates.

@export_group("Common jump gates")
## Pairs the galaxy pass makes (user: about 2 000 gates, so about 1 000 pairs).
@export var jump_gate_pairs: int = 1000
## Partner distance window in galaxy units. min > GalaxyDataConfig.base_jump_range, so a gate
## always jumps further than a normal jump (user).
@export var pair_distance_min: float = 1700.0
@export var pair_distance_max: float = 4000.0
## Candidate pool: systems whose populated roll / populated chance is below this (§3 step 1).
## 1 = only the naturally populated systems; higher lets nearly populated systems carry a gate.
@export var pool_ratio_max: float = 4.0
## Charge of a common gate jump (s): faster than a normal jump (jump_charge_min_sec..max_sec).
@export var jump_gate_charge_sec: float = 2.0

@export_group("Ancient gates")
## Ancient gates in the galaxy (user: about 100).
@export var ancient_gates: int = 100
## Smallest galaxy distance between two ancient gates.
@export var ancient_min_separation: float = 12000.0
## Seeded draws before the pass stops short of the target.
@export var ancient_tries: int = 20000
## Charge of an ancient gate jump (s).
@export var ancient_gate_charge_sec: float = 3.0

@export_group("Use")
## A ship uses a gate within this distance (m) of the gate site.
@export var use_radius_m: float = 4000.0
