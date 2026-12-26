extends Resource
class_name Tactic

@export var id: StringName = &""
## The eligible tactic with the highest weight runs.
@export var weight: float = 1.0
## All must be true to start.
@export var start: Array[CommanderCondition] = []
@export var phases: Array[TacticPhase] = []
