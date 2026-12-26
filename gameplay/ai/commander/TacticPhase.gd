extends Resource
class_name TacticPhase

@export var id: StringName = &""
## Role (StringName) → CommanderOrder.
@export var orders: Dictionary = {}
## Checked in order; the first true one names the next phase.
@export var ends: Array[PhaseEnd] = []
