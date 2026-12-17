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
## A ship uses a gate within this distance (m) of the gate site; the near prompt shows inside it.
@export var use_radius_m: float = 4000.0
## Auto fly-through (dock key, system-sites_gate.md §6): the autopilot first flies to a point this far
## (m) in front of the ring on its axis, then through the hole to a point exit_m past it.
@export var pass_approach_m: float = 2500.0
## Past the ring (m): end of the auto fly-through, and where a gate jump arrives past the partner ring.
@export var pass_exit_m: float = 1000.0
## Speed cap (m/s) of the auto fly-through (lower than the ship's top speed so it threads the hole).
@export var pass_speed_mps: float = 120.0

@export_group("Toll")
## Share of common gates with a credit toll (per gate, seeded; user 2026-12-17: some, not all).
@export_range(0.0, 1.0) var toll_share: float = 0.5
## Toll = toll_base_cr + toll_per_unit_cr × galaxy distance of the pair (rises with distance).
@export var toll_base_cr: int = 50
@export var toll_per_unit_cr: float = 0.05
## Auto-pay setting of a new player (PlayerRecord.gate_auto_pay).
@export var auto_pay_default: bool = false
