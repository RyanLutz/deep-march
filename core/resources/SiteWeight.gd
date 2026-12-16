extends Resource
class_name SiteWeight

## One entry of LocationKind.site_table (system-sites.md §4.2).

@export var site_id: StringName = &""
## Local population (0-1) to the average count of this site. Used when the site is population_driven.
@export var curve: Curve
## Average count when the site is not population_driven.
@export var base_count: float = 0.0
## 0 = no limit.
@export var max_per_location: int = 0
@export var modifiers: Array[SiteModifier] = []
## Empty = no condition. The weight applies when at least one condition is true.
@export var any_of: Array[SiteCondition] = []
## S9: roll and place this weight on its own stream (seed + location id + "/sites/" + site id),
## after the other sites, so adding it to a kind keeps every existing site.
@export var own_stream: bool = false
