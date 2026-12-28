extends Resource
class_name InteractionChoice

## One answer to an Interaction (system-ship_interactions.md §2).

@export var id: StringName
@export var label: String = ""
@export var result: StringName                 ## result when chosen (and the outcome, if any, is done)
@export var outcome: InteractionOutcome        ## may be empty
@export var fail_result: StringName = &"refused"   ## result when the outcome cannot be done
