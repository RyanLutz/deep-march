extends Resource
class_name GameplayBalance

## Global gameplay balance tunables. Content designers can edit the exported
## values in default_balance.tres without recompiling.

# ─── Weapon Defaults ─────────────────────────────────────────────────────────
@export_group("Weapon Defaults")
@export var pulse_beam_duration: float = 0.08
## Projectiles that spawn projectiles stop at this depth (system-projectile_data.md §5 rule 2).
@export var spawn_depth_max: int = 3
## A projectile spawned by an impact starts this far from the surface (m).
@export var spawn_surface_gap_m: float = 0.5
@export var explosion_max_objects: int = 64

# ─── Missiles (system-guided_missiles.md §10) ────────────────────────────────
@export_group("Missiles")
## Radius of gyration (m). Larger: slower to turn.
@export var missile_gyration_m: float = 0.5
@export var missile_angular_drag: float = 3.0
## Drift correction (s). Higher: harder to dodge.
@export var missile_correction_sec: float = 5.0
@export_range(0.0, 1.0) var missile_steering_brake: float = 0.8
## `lost_target` reacquire: seconds between two searches.
@export var missile_reacquire_sec: float = 0.5
## Live missiles per location.
@export var missile_max_live: int = 128

# ─── Hardpoint Defaults ──────────────────────────────────────────────────────
@export_group("Hardpoint Defaults")
@export var default_heat_capacity: float = 100.0
@export var default_passive_cooling: float = 15.0
@export var default_overheat_cooldown: float = 2.0
@export var default_hardpoint_hp: float = 50.0
@export var default_fire_arc_degrees: float = 5.0
## Drawn shots from a muzzle off the play plane fall to Y = 0 at this pitch (weapons spec §5, Muzzle Height).
@export var muzzle_converge_pitch_degrees: float = 2.0

# ─── Damage State Multipliers ────────────────────────────────────────────────
@export_group("Damage State Multipliers")
@export var damaged_heat_multiplier: float = 1.3
@export var critical_heat_multiplier: float = 1.8
@export var damaged_fire_rate_multiplier: float = 0.7
@export var critical_fire_rate_multiplier: float = 0.4
@export var critical_misfire_chance: float = 0.15

# ─── AI Defaults ─────────────────────────────────────────────────────────────
@export_group("AI Defaults")
@export var default_ai_arrival_distance: float = 25.0
@export var default_ai_brake_safety_margin: float = 1.25
@export var default_ai_wander_arrival_distance: float = 40.0
@export var default_ai_wander_radius: float = 600.0
@export var default_ai_wander_pause_min: float = 1.0
@export var default_ai_wander_pause_max: float = 3.0
@export var default_ai_leash_range: float = 1500.0
@export var default_ai_engage_distance: float = 500.0
@export var default_ai_pursue_thrust_fraction: float = 0.85
@export var default_ai_preferred_engage_distance: float = 350.0
@export var default_ai_engage_thrust_fraction: float = 0.7
@export var default_ai_engagement_ratio_close: float = 0.7
@export var default_ai_engagement_ratio_far: float = 1.3
@export var default_ai_retreat_distance: float = 200.0
@export var default_ai_strafe_thrust_fraction: float = 0.3
## Reverse / side thrust of a ship with no own value, as a share of thruster_force (physics spec).
@export var default_side_thrust_fraction: float = 0.25
## After the capacitor ran empty, weapons and modules return when it is this full again (system-loadout.md §5).
@export var power_restart_fraction: float = 0.1
@export var default_ai_fire_angle_threshold: float = 15.0
@export var default_ai_aim_accuracy: float = 0.7
@export var default_ai_emergency_stop_speed: float = 1.0

# ─── Fleet / Formation ───────────────────────────────────────────────────────
@export_group("Fleet / Formation")
## Warp form-up (before and after a warp) pushes the escort slots this often (s). Pilot-mode formation has no timer.
@export var warp_formup_interval_s: float = 0.25
## Escort formation engages after the pilot thrust or strafe input lasts this long (s).
@export var formation_engage_delay_s: float = 0.1
## Escort formation disengages when the thrust input is 0 and the ship speed is under this (m/s).
@export var formation_rest_speed_mps: float = 2.0
## Formation heading follows the player ship's yaw while it moves at least this fast (m/s); slower, it stays (system-fleet_command.md).
@export var formation_turn_speed_mps: float = 5.0
## Tactical: a left press becomes a drag-select past this many pixels (UI units; R1b B-32).
@export var tactical_drag_threshold_px: float = 8.0

@export_group("AI Commander")
## Seconds between the contact scans of a ship in an AI group (system-ai_commander.md §12).
@export var ai_group_scan_sec: float = 0.5

# ─── Fleet / Group Move (F4, system-fleet_command.md §5.10, system-ai_pilot.md §4.1) ─
@export_group("Fleet / Group Move")
## Leader speed = this × the lowest cruise speed in the group (margin for followers to close gaps).
@export var group_speed_fraction: float = 0.9
## Leader paths go around obstacles with at least this radius (m).
@export var group_obstacle_min_radius: float = 5.0
## Leader path clearance added to the obstacle radius (m).
@export var group_path_clearance: float = 40.0
## Follower local avoidance clearance added to the obstacle radius (m).
@export var group_avoid_clearance: float = 25.0
## Detour waypoints are built for a circle this factor larger, so the new segments (tangent to
## it) are not read as blocked by the circle itself (numerical tolerance; A-8).
@export var group_path_tangent_slack: float = 1.02
## Split levels of the path planner (at most 2^depth segments).
@export var group_path_max_depth: int = 4
## The leader passes an intermediate waypoint within this distance (m).
@export var group_waypoint_radius: float = 40.0
## Leader re-checks the segment ahead (s).
@export var group_replan_sec: float = 0.5
## Follower avoidance check interval (s).
@export var group_avoid_check_sec: float = 0.25
## Follower avoidance looks at the slot this far ahead (slot + leader velocity × s).
@export var group_avoid_lookahead_sec: float = 1.5
## Extra formation rows for slots past the formation slot count: row step back (m).
@export var group_extra_row_depth: float = 30.0

# ─── Ship Status ─────────────────────────────────────────────────────────────
@export_group("Ship Steering")
## Assisted steering: near the target heading, target spin = gain × heading error (1/s).
## Removes torque flips at the target; the braking curve rules elsewhere.
@export var steering_settle_gain: float = 8.0

@export_group("Ship Status")
## hull_critical is emitted when hull crosses below this fraction of max.
@export var hull_critical_fraction: float = 0.25

# ─── World / Asteroids ───────────────────────────────────────────────────────
@export_group("World / Asteroids")
## Asteroids spawn with a random yaw spin in ±this (rad/s), for visual variety (A-8).
@export var asteroid_spin_max: float = 0.3

# ─── Explosions ─────────────────────────────────────────────────────────────
@export_group("Explosions")
## Size class of a ship (StationConfig.ship_size_order) -> size of its death composite (system-effects.md §6).
@export var death_size_by_class: Dictionary = {}
## Size of the weapon that fires a projectile (data/hardpoint_sizes.tres) -> size of its default explosion composite.
## "": a projectile that no weapon fires.
@export var explosion_size_by_mount: Dictionary = {}

# ─── Shield Mesh ─────────────────────────────────────────────────────────────
@export_group("Shield Mesh")
## Shield bubble radius (m) = max(shield_radius_min, shield_radius_scale × (mass / shield_radius_mass_ref) ^ shield_radius_exponent).
## Placeholder until ships author their own radius (R2, was hardcoded in ShipFactory).
@export var shield_radius_min: float = 3.0
@export var shield_radius_scale: float = 4.0
@export var shield_radius_mass_ref: float = 1000.0
@export var shield_radius_exponent: float = 0.33

# ─── Ship Visuals ────────────────────────────────────────────────────────────
@export_group("Ship Visuals")
## Emission strength of B-coded engine faces; fixed for every faction (system-ship.md).
@export var engine_glow_strength: float = 4.0
## Diameter (m) of the glow billboard at each engine nozzle.
@export var engine_halo_size: float = 3.0
@export_range(0.0, 1.0) var engine_halo_alpha: float = 0.8
## Engine streamer (system-effects.md §6): seconds a trail point lives.
@export var streamer_lifetime: float = 0.6
## Distance the engine moves before a new trail point is added.
@export var streamer_sample_distance: float = 2.0
@export var streamer_max_points: int = 32
## Ribbon width at the engine; tapers to 0 at the tail.
@export var streamer_width: float = 1.2
## Ribbon alpha at the engine; fades to 0 at the tail.
@export_range(0.0, 1.0) var streamer_alpha: float = 0.8
