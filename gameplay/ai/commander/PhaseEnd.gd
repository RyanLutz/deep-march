extends Resource
class_name PhaseEnd

@export var condition: CommanderCondition
## Phase id; empty = the tactic ends.
@export var next: StringName = &""
