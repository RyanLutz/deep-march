extends Resource
class_name DamageTypeData

## Damage type (system-projectile_data.md §9): one multiplier per surface.

@export var vs_shields: float = 1.0
@export var vs_hull: float = 1.0
@export var vs_rock: float = 1.0
## Disruption of all ship systems per point of damage. Only with no shield up.
@export var vs_systems: float = 0.0
## Heat added to each weapon hardpoint of a ship per point of damage. Only with no shield up.
@export var weapon_heat: float = 0.0
## Look of the explosions of this type (system-effects.md §6): a ship that it kills (death_<family>...) and a blast of
## it (explosion_<family>...). Empty: the ship's own explosion, and explosion_<size>.
@export var explosion_family: String = ""
