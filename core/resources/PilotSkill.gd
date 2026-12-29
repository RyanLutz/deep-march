extends Resource
class_name PilotSkill

## How well a pilot does it (system-ai/system-pilots.md §5): content/pilot_skills/<id>/pilot_skill.tres.
## The folder name is the id. Changes AI input only, never ship or weapon numbers.

@export var display_name: String = ""
@export var rank: int = 0
## CR at a habitat; 0 = cannot be hired.
@export var hire_price: int = 0
## Delay before the pilot acts on a new target, attack order or threat.
@export var reaction_s: float = 0.0
## Largest wander of the aim point, and the time it takes to move to a new value.
@export var aim_error_deg: float = 0.0
@export var aim_drift_s: float = 1.0
## Part of the true lead the pilot uses.
@export var lead_factor: float = 0.7
## Fire control: fires when the nose is inside this angle, after this time on target.
@export var fire_angle_deg: float = 15.0
@export var fire_hold_s: float = 0.0
## 0 to 1: strafe jink under fire.
@export_range(0.0, 1.0) var evasion: float = 0.0
## Extra delay to use a tool (EMP, grapple, tractor, jammer).
@export var tool_delay_s: float = 0.0
