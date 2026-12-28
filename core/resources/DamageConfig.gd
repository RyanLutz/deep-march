extends Resource
class_name DamageConfig

## Collision and part damage tunables (phase-damage_resolution.md §Collision, part and ram damage).
## Data: data/damage_config.tres.

## Closing speed (m/s) below which a contact does no damage (docking, formation, light bumps).
@export var collision_min_speed_mps: float = 25.0
## Raw damage per kg·m/s of impact (reduced mass × closing speed above the minimum).
@export var collision_damage_per_impulse: float = 0.0015
## Contacts reported per ship body each physics step.
@export var collision_contacts_max: int = 8
## Part HP when its part_stats entry has no "hp".
@export var part_hp_default: float = 50.0
## Armor (0..1, share of hull damage the part stops) when no prefix in part_armor matches.
@export_range(0.0, 1.0) var part_armor_default: float = 0.0
## Part category prefix -> armor. The longest matching prefix wins; part_stats "armor" overrides.
@export var part_armor: Dictionary = {}
## Part stat key -> system a part carries when its part_stats add that stat.
@export var stat_systems: Dictionary = {}
## Module slot category -> system a part carries when it has such a slot.
@export var module_systems: Dictionary = {}
## A whole part with at least this armor is a ram.
@export_range(0.0, 1.0) var ram_armor_min: float = 0.6
