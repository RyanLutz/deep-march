extends Resource
class_name EffectsLabConfig

## Settings of test/EffectsLab.tscn (system-effects_lab.md §4): data/effects_lab.tres.

## Height (m) of the view of a moving shot, and the smallest and largest view height.
@export_range(5.0, 500.0, 1.0) var shot_view_m: float = 50.0
@export_range(1.0, 100.0, 1.0) var view_min_m: float = 10.0
@export_range(100.0, 5000.0, 10.0) var view_max_m: float = 1000.0
## View height of a still composite, as a multiple of its size.
@export_range(1.0, 5.0, 0.1) var view_margin: float = 1.6
## Change of the view height per wheel step.
@export_range(1.01, 2.0, 0.01) var zoom_step: float = 1.15
@export_range(1.0, 100.0, 1.0) var grid_step_m: float = 10.0
## Speed of a moving shot (m/s). Slow, so that it can be seen.
@export_range(5.0, 500.0, 5.0) var shot_speed_mps: float = 60.0
## Time that a beam stays on (s).
@export_range(0.1, 5.0, 0.1) var beam_s: float = 1.0
## Pause between two plays of a loop (s).
@export_range(0.0, 5.0, 0.1) var gap_s: float = 0.6
