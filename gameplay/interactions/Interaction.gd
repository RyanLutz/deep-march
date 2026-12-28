extends Resource
class_name Interaction

## One kind of ship-to-ship message with choices, a time limit and results (system-ship_interactions.md §2).
## Data only: content/interactions/<id>/interaction.tres.

@export var title: String = "%s"                     ## %s = sender faction name
@export var timeout_sec: float = 20.0
@export var terms: InteractionTerms
@export var choices: Array[InteractionChoice] = []
@export var ai_rule: InteractionAIRule
@export var remember_result: StringName = &""        ## a player with this result is not asked again here


func choice(id: StringName) -> InteractionChoice:
	for c in choices:
		if c.id == id:
			return c
	return null
