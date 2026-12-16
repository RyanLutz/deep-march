extends Resource
class_name SiteModifier

## Multiplies a SiteWeight result (system-sites.md §4.2). Modifiers multiply.

@export_enum("star_type", "belt_density", "nebula_strength", "owner", "has_site") var stat: String = "star_type"
## star_type, owner: the name. has_site: a site id.
@export var value: String = ""
## True: numeric stats match when min_value <= stat <= max_value.
@export var use_range: bool = false
@export var min_value: float = 0.0
@export var max_value: float = 0.0
## Multiplies the curve result when the modifier matches.
@export var scale: float = 1.0
