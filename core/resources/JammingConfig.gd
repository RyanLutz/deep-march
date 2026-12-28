extends Resource
class_name JammingConfig

## Jamming tunables (system-jamming.md §7). Data: data/jamming_config.tres. Per item numbers are module stats.

## Seconds between two jam level updates (server).
@export var tick_sec: float = 0.25
## Unknown decoy pips per running jammer, on a jammed player's HUD.
@export var decoy_count: int = 5
## Decoys move to new random points this often.
@export var decoy_shift_sec: float = 2.0
## A running jammer shows as a bearing within this many times its radius.
@export var source_factor: float = 2.0
