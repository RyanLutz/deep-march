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

@export_group("Ancient code glyphs")
## The code is the gate position in this alphabet (system-sites_ancient_gate.md §4). Placeholder letters:
## the UI fonts render no symbols.
@export var glyphs: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
## Glyphs per axis: cells per axis = glyphs.length() ^ glyphs_per_axis.
@export var glyphs_per_axis: int = 2
## Quantisation step (galaxy units). Must stay below ancient_min_separation / sqrt(3) so codes are unique.
@export var glyph_step: float = 1000.0
## Galaxy position of cell 0 on each axis (below the catalog minimum).
@export var glyph_origin: Vector3 = Vector3(-105000.0, -105000.0, -105000.0)
## Between the x, y and z groups of a written code.
@export var glyph_group_sep: String = "-"

@export_group("Ancient mysteries")
## One per ancient gate, picked by weight from the seed (system-sites_ancient_gate.md §5.1).
## Entry: {kind: "vault" | "artifact" | "lead", weight, xp}.
@export var mysteries: Array[Dictionary] = []
## Lore ids an artifact can give (placeholder keys).
@export var lore: Array[String] = []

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

@export_group("Ancient gate orb")
## An ancient gate uses everything (prompt, wake, jump, fly-through, choice reset) within this distance (m).
## system-sites_ancient_gate.md §6.2
@export var ancient_radius_m: float = 2000.0
## Seconds the sphere heats up (dark, red, yellow, white, blue) before it bursts.
@export var heat_sec: float = 8.0
## Seconds of the burst: shock rings leave and, at half, the sphere becomes the toroid.
@export var burst_sec: float = 1.6
## Seconds the toroid cools back to a mirror finish after the burst.
@export var cool_sec: float = 10.0
## Closing runs the clock back this many times faster than opening runs forward.
@export var collapse_rate: float = 4.0
## Heat colour ramp, evenly spaced from cold (index 0) to hottest (last).
@export var heat_colors: PackedColorArray = PackedColorArray([Color(0.25, 0.02, 0.0), Color(1.0, 0.1, 0.02),
		Color(1.0, 0.75, 0.1), Color(1.0, 1.0, 0.95), Color(0.25, 0.5, 1.0)])
## Emission strength at heat 1 (heat² scales it).
@export var heat_emission_max: float = 10.0
## Shock rings in the burst, how long each lives (s) and how large it grows (m, from the gate radius).
@export var pulse_count: int = 3
@export var pulse_life_sec: float = 2.5
@export var pulse_radius_m: float = 1800.0
## Seconds the portal in the hole fades in after the toroid forms.
@export var portal_fade_sec: float = 2.0
## The toroid turns toward the ship at most this fast (degrees per second) and holds still
## while the ship is closer than face_lock_m (m) to the gate centre.
@export var face_turn_dps: float = 30.0
## The picture (only) tilts the toroid up by this many degrees toward the camera so the hole shows from above.
@export_range(0.0, 90.0) var view_tilt_deg: float = 50.0
@export var face_lock_m: float = 700.0

@export_group("Toll")
## Share of common gates with a credit toll (per gate, seeded; user 2026-12-17: some, not all).
@export_range(0.0, 1.0) var toll_share: float = 0.5
## Toll = toll_base_cr + toll_per_unit_cr × galaxy distance of the pair (rises with distance).
@export var toll_base_cr: int = 50
@export var toll_per_unit_cr: float = 0.05
