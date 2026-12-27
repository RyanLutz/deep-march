extends Resource
class_name TetherConfig

## Shared grapple and tractor tunables (system-tethers_and_disruption.md §5-§7, §10). Data:
## data/tether_config.tres. Per item numbers are in the weapon's stats.

## A laser that passes this near a cable damages it.
@export var cut_radius_m: float = 3.0
## Laser hits this near a cable end do not count (a shot that starts at or lands on an end ship).
@export var cut_end_margin_m: float = 8.0
## The cable is never shorter than this.
@export var reel_min_m: float = 25.0
## The tractor lock takes the body nearest the aim point within this distance (plus the body radius).
@export var pick_radius_m: float = 30.0
## Tractor: closing speed wanted per metre of error near the hold point (1/s), and the response time (s).
@export var tractor_settle_gain: float = 0.8
@export var tractor_settle_sec: float = 0.5
## Tension reports to the owner per second.
@export var tension_report_hz: float = 10.0
# ── Visuals. Width = the larger of width_m and camera distance x width_per_dist. ──
@export var cable_color: Color = Color(0.85, 0.8, 0.65)
@export var cable_tense_color: Color = Color(1.0, 0.35, 0.2)
@export var electric_color: Color = Color(0.55, 0.8, 1.0)
@export var beam_color: Color = Color(0.3, 1.0, 0.8, 0.45)
@export var cable_width_m: float = 0.6
@export var cable_width_per_dist: float = 0.003
@export var beam_width_m: float = 3.0
@export var beam_width_per_dist: float = 0.014
@export var electric_jitter_m: float = 1.5
